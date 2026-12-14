//! WordCraft's private RTF destination stores the page settings and editable objects
//! not supported by UIKit's RTF writer. Never put this data in the exported DOCX:
//! rebuild actual WordprocessingML tables, pictures and running stories instead.
use base64::{Engine as _, engine::general_purpose::STANDARD};
use craft_wordmodel::{Block, Cell, Document, InlineObject, Paragraph, Part, PartKind, Table, para_block};
use craft_wordmodel::{
    CharProps, Rgb, TextColor,
    props::{Border, BorderStyle, Borders},
};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::sync::Arc;

const TAG: &[u8] = br"{\*\wordcraftmeta ";
const INVALID: &str = "The embedded object could not be converted.";
const LIMIT: usize = 48 * 1024 * 1024;

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Layout {
    paper: String,
    landscape: bool,
    #[serde(rename = "marginMM")]
    margin_mm: i32,
    numbered: bool,
    #[serde(default)]
    show_total: bool,
    header: String,
    footer: String,
}

#[derive(Serialize, Deserialize, Default)]
struct Item {
    widths: Option<Vec<i32>>,
    heights: Option<Vec<i32>>,
    joins: Option<Vec<String>>,
    fills: Option<BTreeMap<String, String>>,
    stroke: Option<String>,
    thickness: Option<u8>,
    edges: Option<u8>,
    dash: Option<u8>,
    token: String,
    cells: Option<Vec<Vec<String>>>,
    head: bool,
    picture: Option<String>,
    percent: i32,
    alt: String,
    aspect: Option<f32>,
}

#[derive(Serialize, Deserialize)]
pub(super) struct Archive {
    layout: Layout,
    items: Vec<Item>,
    #[serde(default)]
    notes: Vec<crate::review::Note>,
    #[serde(default, rename = "pageToken")]
    page_token: Option<String>,
}

pub(super) fn separate(input: &[u8]) -> Result<(Vec<u8>, Option<Archive>), String> {
    let Some(offset) = input.windows(TAG.len()).rposition(|w| w == TAG) else {
        return Ok((input.to_vec(), None));
    };
    let tail = &input[offset + TAG.len()..];
    let end = tail.iter().position(|&x| x == b'}').ok_or(INVALID)?;
    if end > LIMIT {
        return Err(INVALID.into());
    }
    let bytes = STANDARD.decode(&tail[..end]).map_err(|_| INVALID)?;
    let extra = serde_json::from_slice(&bytes).map_err(|_| INVALID)?;
    Ok(([&input[..offset], &tail[end + 1..]].concat(), Some(extra)))
}

fn story(doc: &mut Document, kind: PartKind, text: &str, number: bool, total: bool) -> Option<u32> {
    if text.is_empty() && !number {
        return None;
    }
    let mut para = Paragraph::with_text(text, Default::default());
    if number {
        if !text.is_empty() {
            para.push_text("   ", &Default::default());
        }
        for instr in ["PAGE", "NUMPAGES"].into_iter().take(if total { 2 } else { 1 }) {
            if instr == "NUMPAGES" {
                para.push_text(" / ", &Default::default());
            }
            para.push_object(
                InlineObject::Field { instr: instr.into(), result: "1".into(), locked: false, dirty: true, code: false, form: String::new() },
                &Default::default(),
            );
        }
    }
    let id = doc.parts.keys().next_back().copied().unwrap_or(0).checked_add(1)?;
    doc.parts.insert(id, Part { kind, blocks: vec![para_block(para)], ..Default::default() });
    Some(id)
}

// The iPad preview uses the same relative luminance threshold on sRGB cells.
fn cell_ink(Rgb(r, g, b): Rgb) -> TextColor {
    fn linear(channel: u8) -> f64 {
        let c = f64::from(channel) / 255.;
        if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) }
    }
    let light = linear(r) * 0.2126 + linear(g) * 0.7152 + linear(b) * 0.0722;
    TextColor::Rgb(if light > 0.179 { Rgb(0, 0, 0) } else { Rgb(255, 255, 255) })
}

impl Item {
    fn block(&self, doc: &mut Document) -> Result<Arc<Block>, String> {
        let s = &doc.last_section;
        let width = s.page_w - 2. * s.margin_left;
        if let Some(rows) = &self.cells {
            let cols = rows.first().map_or(0, Vec::len);
            if !(1..=10).contains(&rows.len()) || !(1..=6).contains(&cols) || rows.iter().any(|r| r.len() != cols) {
                return Err(INVALID.into());
            }
            let mut table = Table::new(rows.len(), cols, width);
            if let Some(weights) = &self.widths {
                if weights.len() != cols || weights.iter().any(|w| !(90..=320).contains(w)) {
                    return Err(INVALID.into());
                }
                let total = weights.iter().sum::<i32>() as f32;
                table.grid = weights.iter().map(|w| width * *w as f32 / total).collect();
            }
            if self.stroke.is_some() || self.thickness.is_some() || self.edges.is_some() {
                let mut border = Border::single(f32::from(self.thickness.unwrap_or(1).min(6)) / 2.);
                if border.width == 0. {
                    border.style = BorderStyle::None;
                }
                border.color = self.stroke.as_deref().and_then(Rgb::parse);
                if border.width > 0. {
                    border.style = match self.dash {
                        Some(1) => BorderStyle::Dashed,
                        Some(2) => BorderStyle::Dotted,
                        Some(3) => BorderStyle::Double,
                        _ => BorderStyle::Single,
                    };
                }
                let side = |bit: u8| Some(if self.edges.unwrap_or(63) & bit != 0 { border } else { Border { style: BorderStyle::None, ..border } });
                table.props.borders =
                    Some(Borders { top: side(1), bottom: side(2), left: side(4), right: side(8), between: side(16), inside_v: side(32) });
            }
            for (i, (row, values)) in table.rows.iter_mut().zip(rows).enumerate() {
                row.props.header = i == 0 && self.head;
                row.props.height = self.heights.as_ref().and_then(|v| v.get(i)).map(|&v| (v.clamp(44, 140) - 12) as f32);
                row.cells.clear();
                let mut c = 0;
                while c < cols {
                    let key = format!("{i}:{c}");
                    let mut cell = Cell::empty();
                    let merged = self.joins.as_ref().is_some_and(|j| j.contains(&key));
                    if merged && (c + 1 >= cols || !values[c + 1].is_empty()) {
                        return Err(INVALID.into());
                    }
                    let span = if merged { 2 } else { 1 };
                    cell.props.span = span as u32;
                    cell.props.width = Some(table.grid[c..c + span].iter().sum());
                    cell.props.shading = self.fills.as_ref().and_then(|f| f.get(&key)).and_then(|hex| Rgb::parse(hex));
                    let props = CharProps { color: cell.props.shading.map(cell_ink), bold: row.props.header.then_some(true), ..Default::default() };
                    cell.blocks = vec![para_block(Paragraph::with_text(&values[c], props))];
                    row.cells.push(cell);
                    c += span;
                }
            }
            return Ok(Arc::new(Block::Table(table)));
        }
        let bytes = STANDARD.decode(self.picture.as_deref().ok_or(INVALID)?).map_err(|_| INVALID)?;
        let ext = if bytes.starts_with(b"\x89PNG") {
            "png"
        } else if bytes.starts_with(&[255, 216]) {
            "jpg"
        } else {
            return Err(INVALID.into());
        };
        let w = width * self.percent.clamp(10, 100) as f32 / 100.;
        let h = w * self.ratio().unwrap_or(1.);
        let scale = ((s.page_h - s.margin_top * 2. - 30.) / h).min(1.);
        let media = doc.add_media(bytes, ext);
        let mut p = Paragraph::new();
        p.push_object(
            InlineObject::Image {
                media,
                w: w * scale,
                h: h * scale,
                alt: self.alt.clone(),
                float: Default::default(),
                crop: [0.; 4],
                fx: Default::default(),
                ole: None,
            },
            &Default::default(),
        );
        Ok(para_block(p))
    }

    fn ratio(&self) -> Option<f32> {
        self.aspect.filter(|r| r.is_finite() && *r > 0. && *r < 1000.)
    }
}

// UIKit can normalize paragraph separators while writing RTF. Bridge
// explicit breaks using a document-specific marker and real DOCX page runs.
fn replace_breaks(doc: &mut Document, from: &str, to: &str) -> Result<(), String> {
    let mut budget = 1000usize;
    for block in &mut doc.body {
        let Block::Para(p) = Arc::make_mut(block) else { continue };
        let matches: Vec<_> = p.text.match_indices(from).take(budget + 1).map(|(at, _)| at).collect();
        budget = budget.checked_sub(matches.len()).ok_or(INVALID)?;
        for at in matches.into_iter().rev() {
            p.delete(at, at + from.len()).map_err(|_| INVALID)?;
            p.insert_text(at, to, &Default::default()).map_err(|_| INVALID)?;
        }
    }
    Ok(())
}

fn page_marker(doc: &mut Document) -> Result<Option<String>, String> {
    let contains = |s: &str| doc.body.iter().filter_map(|b| b.as_para()).any(|p| p.text.contains(s));
    if !contains("\u{000c}") {
        return Ok(None);
    }
    let mut marker = String::from("WCPageBreakEnd");
    while contains(&marker) {
        if marker.len() >= 72 {
            return Err(INVALID.into());
        }
        marker.push('x');
    }
    replace_breaks(doc, "\u{000c}", &marker)?;
    Ok(Some(marker))
}

impl Archive {
    pub(super) fn apply(self, doc: &mut Document) -> Result<(), String> {
        let l = self.layout;
        let (w, h) = match l.paper.as_str() {
            "A5" => (419.53, 595.28),
            "US Letter" => (612., 792.),
            _ => (595.28, 841.89),
        };
        let header = story(doc, PartKind::Header, &l.header, false, false);
        let footer = story(doc, PartKind::Footer, &l.footer, l.numbered, l.show_total);
        let s = &mut doc.last_section;
        (s.page_w, s.page_h) = if l.landscape { (h, w) } else { (w, h) };
        let margin = l.margin_mm.clamp(10, 30) as f32 * 72. / 25.4;
        s.margin_top = margin;
        s.margin_bottom = margin;
        s.margin_left = margin;
        s.margin_right = margin;
        s.header = margin / 2.;
        s.footer = margin / 2.;
        s.headers.default = header;
        s.footers.default = footer;
        if let Some(marker) = self.page_token {
            if !marker.starts_with("WCPage") || marker.len() > 80 || !marker.is_ascii() {
                return Err(INVALID.into());
            }
            replace_breaks(doc, &marker, "\u{000c}")?;
        }
        crate::review::restore(doc, self.notes)?;
        if self.items.is_empty() {
            return Ok(());
        }
        if self.items.len() > 128 {
            return Err(INVALID.into());
        }
        let mut items = self.items.into_iter().peekable();
        for block in std::mem::take(&mut doc.body) {
            let Some(mut p) = block.as_para().cloned() else {
                doc.body.push(block);
                continue;
            };
            let mut keep_empty = true;
            while let Some(item) = items.peek() {
                if item.token.is_empty() {
                    return Err(INVALID.into());
                }
                let Some(at) = p.text.find(&item.token) else { break };
                let after = p.split_off(at + item.token.len()).map_err(|_| INVALID)?;
                p.delete(at, p.text.len()).map_err(|_| INVALID)?;
                if !p.text.is_empty() {
                    doc.body.push(para_block(p));
                }
                let replacement = item.block(doc)?;
                doc.body.push(replacement);
                p = after;
                keep_empty = false;
                items.next();
            }
            if keep_empty || !p.text.is_empty() {
                doc.body.push(para_block(p));
            }
        }
        if items.next().is_some() {
            return Err(INVALID.into());
        }
        Ok(())
    }
}

fn running(doc: &Document, id: Option<u32>) -> (String, bool) {
    let mut numbered = false;
    let mut lines = Vec::new();
    if let Some(part) = id.and_then(|id| doc.parts.get(&id)) {
        for p in part.blocks.iter().filter_map(|b| b.as_para()) {
            numbered |= p.objects.iter().any(
                |o| matches!(o, InlineObject::Field{instr,..} if instr.split_whitespace().next().is_some_and(|s|s.eq_ignore_ascii_case("PAGE"))),
            );
            lines.push(p.text.replace('\u{fffc}', ""));
        }
    }
    (lines.join(" ").trim().to_owned(), numbered)
}

pub(super) fn editable(mut doc: Document) -> Result<Vec<u8>, String> {
    let s = &doc.last_section;
    let (mut footer, numbered) = running(&doc, s.footers.default);
    // Recognize the compact PAGE / NUMPAGES footer emitted by this app.
    // Other custom footer text must not lose a literal slash.
    let show_total = numbered && s.footers.default.and_then(|id| doc.parts.get(&id))
        .is_some_and(|part| part.blocks.iter().filter_map(|b| b.as_para()).any(|p| {
            p.text.trim_end().ends_with("\u{fffc} / \u{fffc}") && p.objects.iter().any(|o|
                matches!(o, InlineObject::Field { instr, .. } if instr.split_whitespace().next().is_some_and(|name| name.eq_ignore_ascii_case("NUMPAGES"))))
        }));
    if show_total && let Some(prefix) = footer.strip_suffix('/') {
        footer = prefix.trim_end().to_owned();
    }
    let short = s.page_w.min(s.page_h);
    let paper = if short < 500. {
        "A5"
    } else if short > 605. {
        "US Letter"
    } else {
        "A4"
    };
    let layout = Layout {
        paper: paper.into(),
        landscape: s.page_w > s.page_h,
        margin_mm: ((s.margin_left * 25.4 / 360.).round() as i32).clamp(2, 6) * 5,
        header: running(&doc, s.headers.default).0,
        footer,
        numbered,
        show_total,
    };
    let width = (s.page_w - s.margin_left - s.margin_right).max(1.);
    let mut items = Vec::new();
    let mut budget = 24 * 1024 * 1024usize;
    for (index, block) in doc.body.iter_mut().enumerate() {
        let mut item = Item { token: format!("WCObject{index}End"), cells: None, head: false, picture: None, percent: 100, ..Item::default() };
        match block.as_ref() {
            Block::Table(t) => {
                let cols = t.grid.len();
                if !(1..=10).contains(&t.rows.len())
                    || !(1..=6).contains(&cols)
                    || t.rows.iter().any(|r| {
                        r.cells.len() > cols
                            || r.cells.iter().map(Cell::span).sum::<usize>() != cols
                            || r.cells.iter().any(|c| c.span() > 2 || c.blocks.iter().any(|b| b.as_para().is_none_or(|p| !p.objects.is_empty())))
                    })
                {
                    continue;
                }
                let max = t.grid.iter().copied().fold(0., f32::max);
                if max > 0. {
                    item.widths = Some(t.grid.iter().map(|w| (w * 320. / max).round().clamp(90., 320.) as i32).collect());
                }
                if let Some(borders) = &t.props.borders {
                    let sides = [borders.top, borders.bottom, borders.left, borders.right, borders.between, borders.inside_v];
                    let mut mask = 0u8;
                    for (n, side) in sides.into_iter().enumerate() {
                        if let Some(b) = side.filter(|b| b.is_drawn()) {
                            mask |= 1 << n;
                            item.stroke = b.color.map(|color| color.hex());
                            item.thickness = Some((b.width * 2.).round().clamp(1., 6.) as u8);
                            item.dash = Some(match b.style {
                                BorderStyle::Dashed => 1,
                                BorderStyle::Dotted => 2,
                                BorderStyle::Double => 3,
                                _ => 0,
                            });
                        }
                    }
                    item.edges = Some(mask);
                }
                let mut cells = Vec::new();
                let mut heights = Vec::new();
                for (i, row) in t.rows.iter().enumerate() {
                    let mut line = Vec::new();
                    heights.push(row.props.height.unwrap_or(32.).round().clamp(32., 128.) as i32 + 12);
                    for cell in &row.cells {
                        let key = format!("{i}:{}", line.len());
                        if let Some(fill) = cell.props.shading {
                            item.fills.get_or_insert_with(BTreeMap::new).insert(key.clone(), fill.hex());
                        }
                        line.push(cell.blocks.iter().filter_map(|b| b.as_para()).map(|p| p.text.as_str()).collect::<Vec<_>>().join(" "));
                        if cell.span() == 2 {
                            item.joins.get_or_insert_with(Vec::new).push(key);
                            line.push(String::new());
                        }
                    }
                    cells.push(line);
                }
                item.cells = Some(cells);
                item.heights = Some(heights);
                item.head = t.rows.first().is_some_and(|r| r.props.header);
            }
            Block::Para(p) => {
                let [InlineObject::Image { media, w, h, alt, .. }] = p.objects.as_slice() else { continue };
                let Some(bytes) = doc.media.get(media) else { continue };
                if p.text.trim() != "\u{fffc}" || !(bytes.starts_with(b"\x89PNG") || bytes.starts_with(&[255, 216])) {
                    continue;
                }
                budget = budget.checked_sub(bytes.len()).ok_or(INVALID)?;
                item.picture = Some(STANDARD.encode(bytes.as_slice()));
                item.alt = alt.clone();
                item.percent = ((*w / width * 100.).round() as i32).clamp(10, 100);
                item.aspect = Some(*h / w.max(0.01));
            }
        }
        if items.len() >= 128 {
            return Err(INVALID.into());
        }
        *block = para_block(Paragraph::with_text(&item.token, Default::default()));
        items.push(item);
    }
    let notes = crate::review::extract(&mut doc)?;
    let page_token = page_marker(&mut doc)?;
    let mut rtf = craft_rtf::doc::export(&doc).into_bytes();
    let at = rtf.iter().rposition(|&c| c == b'}').ok_or(INVALID)?;
    let json = serde_json::to_vec(&Archive { layout, items, notes, page_token }).map_err(|_| INVALID)?;
    let encoded = STANDARD.encode(json);
    if encoded.len() > LIMIT {
        return Err(INVALID.into());
    }
    rtf.truncate(at);
    rtf.extend(TAG);
    rtf.extend(encoded.as_bytes());
    rtf.extend(b"}}");
    Ok(rtf)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{docx_to_rtf, rtf_to_docx};

    #[test]
    fn cells_and_running_stories_are_real_docx_parts() {
        let mut doc = Document::from_text("Vorher\nNachher");
        let mut table = Table::new(2, 2, 400.);
        table.rows[0].props.header = true;
        table.rows[0].cells[0] = Cell::with_text("Ziel");
        table.rows[1].cells[0] = Cell::with_text("Köln");
        table.rows[1].cells[1] = Cell::with_text("🚆");
        doc.body.insert(1, Arc::new(Block::Table(table)));
        doc.last_section.headers.default = story(&mut doc, PartKind::Header, "Zugfahrt", false, false);
        doc.last_section.footers.default = story(&mut doc, PartKind::Footer, "Entwurf", true, false);
        let source = craft_docx::write(&doc).unwrap();
        let data = docx_to_rtf(&source).unwrap();
        let exported = rtf_to_docx(&data).unwrap();
        let copy = craft_docx::read(&exported).unwrap();
        let table = copy.body.iter().find_map(|b| b.as_table()).unwrap();
        assert_eq!(table.rows[1].cells[1].blocks[0].as_para().unwrap().text, "🚆");
        assert_eq!(table.rows[1].cells[0].blocks[0].as_para().unwrap().text, "Köln");
        assert_eq!(running(&copy, copy.last_section.headers.default).0, "Zugfahrt");
        assert_eq!(running(&copy, copy.last_section.footers.default), ("Entwurf".to_string(), true));
        assert_eq!(copy.body.first().unwrap().as_para().unwrap().text, "Vorher");
        assert_eq!(copy.body.last().unwrap().as_para().unwrap().text, "Nachher");
    }

    #[test]
    fn page_total_remains_a_live_field_without_duplicating_the_footer() {
        let mut doc = Document::from_text("Absatz");
        doc.last_section.footers.default = story(&mut doc, PartKind::Footer, "Route / Nord", true, true);
        let mut file = craft_docx::write(&doc).unwrap();
        for _ in 0..2 {
            let rtf = docx_to_rtf(&file).unwrap();
            let layout = separate(&rtf).unwrap().1.unwrap().layout;
            assert_eq!(layout.footer, "Route / Nord");
            assert!(layout.numbered && layout.show_total);
            file = rtf_to_docx(&rtf).unwrap();
        }
    }

    #[test]
    fn manual_breaks_keep_empty_sheets_and_never_consume_literal_text() {
        let text = "WCPageBreakEnd 🚲\u{c}\u{c}Küste\u{c}";
        let mut doc = Document::from_text("");
        doc.body = vec![para_block(Paragraph::with_text(text, Default::default()))];
        let mut file = craft_docx::write(&doc).unwrap();
        for _ in 0..2 {
            let rtf = docx_to_rtf(&file).unwrap();
            let marker = separate(&rtf).unwrap().1.unwrap().page_token.unwrap();
            assert_ne!(marker, "WCPageBreakEnd");
            file = rtf_to_docx(&rtf).unwrap();
            let copy = craft_docx::read(&file).unwrap();
            assert_eq!(copy.body[0].as_para().unwrap().text, text);
        }
    }

    #[test]
    fn merged_shaded_table_retains_width_and_text() {
        let mut doc = Document::from_text("Text");
        let mut t = Table::new(2, 2, 400.);
        t.grid = vec![140., 260.];
        t.rows[0].cells.truncate(1);
        let mut cell = Cell::with_text("Kopf");
        cell.props.span = 2;
        cell.props.shading = Some(Rgb(12, 55, 120));
        t.rows[0].cells[0] = cell;
        doc.body.push(Arc::new(Block::Table(t)));
        let file = craft_docx::write(&doc).unwrap();
        let data = docx_to_rtf(&file).unwrap();
        let exported = rtf_to_docx(&data).unwrap();
        let copy = craft_docx::read(&exported).unwrap();
        let table = copy.body.iter().find_map(|b| b.as_table()).unwrap();
        assert_eq!(table.rows[0].cells[0].span(), 2);
        assert_eq!(table.rows[0].cells[0].props.shading, Some(Rgb(12, 55, 120)));
        assert_eq!(table.rows[0].cells[0].blocks[0].as_para().unwrap().text, "Kopf");
        assert!(table.grid[0] < table.grid[1]);
    }

    #[test]
    fn border_edges_and_dash_survive_docx() {
        let item = Item {
            cells: Some(vec![vec!["A".into(), "B".into()]]),
            edges: Some(34),
            dash: Some(1),
            thickness: Some(4),
            stroke: Some("0548A3".into()),
            ..Item::default()
        };
        let mut doc = Document::from_text("");
        doc.body = vec![item.block(&mut doc).unwrap()];
        let bytes = craft_docx::write(&doc).unwrap();
        let data = docx_to_rtf(&bytes).unwrap();
        let archived = separate(&data).unwrap().1.unwrap();
        let table = &archived.items[0];
        assert_eq!(table.edges, Some(34));
        assert_eq!(table.dash, Some(1));
        assert_eq!(table.stroke.as_deref(), Some("0548A3"));
    }

    #[test]
    fn dark_and_light_cells_retain_contrasting_text_in_docx() {
        let item = Item {
            cells: Some(vec![vec!["Grün".into(), "Gelb".into()]]),
            head: true,
            fills: Some(BTreeMap::from([("0:0".into(), "4F7942".into()), ("0:1".into(), "FFF5CC".into())])),
            ..Item::default()
        };
        let mut doc = Document::from_text("");
        doc.body = vec![item.block(&mut doc).unwrap()];
        let bytes = craft_docx::write(&doc).unwrap();
        let copy = craft_docx::read(&bytes).unwrap();
        let cells = &copy.body[0].as_table().unwrap().rows[0].cells;
        for (c, bg, fg) in [(0, Rgb(79, 121, 66), Rgb(255, 255, 255)), (1, Rgb(255, 245, 204), Rgb(0, 0, 0))] {
            assert_eq!(cells[c].props.shading, Some(bg));
            let ink = cells[c].blocks[0].as_para().unwrap().props_of_char(0);
            assert_eq!(ink.color, Some(TextColor::Rgb(fg)));
            assert_eq!(ink.bold, Some(true));
        }
    }

    #[test]
    fn damaged_extension_does_not_export_only_placeholders() {
        assert!(rtf_to_docx(br"{\rtf1 WC1{\*\wordcraftmeta xx}}").is_err());
    }
}
