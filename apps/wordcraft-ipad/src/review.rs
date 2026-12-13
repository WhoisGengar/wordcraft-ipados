//! UIKit's RTF reader drops review ranges. For DOCX conversion only, delimit
//! simple text ranges in the intermediate stream and rebuild true comment parts.
//! Tokens never belong in the saved work file or in the resulting DOCX.
use craft_wordmodel::{Block, Comment, Document, InlineObject, Paragraph, Part, PartKind, para_block};
use serde::{Deserialize, Serialize};
use std::sync::Arc;

const INVALID: &str = "The comment range could not be converted.";

#[derive(Serialize, Deserialize)]
pub(super) struct Note {
    token: String,
    body: String,
    author: String,
    resolved: bool,
}

pub(super) fn restore(doc: &mut Document, notes: Vec<Note>) -> Result<(), String> {
    if notes.len() > 1024 {
        return Err(INVALID.into());
    }
    let mut index = 0;
    for note in notes {
        if note.token.is_empty() || note.token.len() > 80 {
            return Err(INVALID.into());
        }
        let start = format!("{}S", note.token);
        let end = format!("{}E", note.token);
        let id = doc.comments.keys().next_back().copied().unwrap_or(0).checked_add(1).ok_or(INVALID)?;
        let part = doc.parts.keys().next_back().copied().unwrap_or(0).checked_add(1).ok_or(INVALID)?;
        let paragraph = Paragraph::with_text(&note.body, Default::default());
        doc.parts.insert(part, Part { kind: PartKind::Comment, blocks: vec![para_block(paragraph)], ..Default::default() });
        doc.comments.insert(id, Comment { author: note.author, part, resolved: note.resolved, ..Default::default() });
        let mut opened = false;
        while let Some(block) = doc.body.get_mut(index) {
            let Block::Para(p) = Arc::make_mut(block) else {
                index += 1;
                continue;
            };
            if !opened && let Some(at) = p.text.find(&start) {
                p.delete(at, at + start.len()).map_err(|_| INVALID)?;
                p.insert_object(at, InlineObject::CommentStart { id }, &Default::default()).map_err(|_| INVALID)?;
                opened = true;
            }
            if opened && let Some(at) = p.text.find(&end) {
                p.delete(at, at + end.len()).map_err(|_| INVALID)?;
                p.insert_object(at, InlineObject::CommentEnd { id }, &Default::default()).map_err(|_| INVALID)?;
                break;
            }
            index += 1;
        }
        if index >= doc.body.len() {
            return Err(INVALID.into());
        }
    }
    Ok(())
}

pub(super) fn extract(doc: &mut Document) -> Result<Vec<Note>, String> {
    let mut notes = Vec::new();
    if doc.comments.is_empty() {
        return Ok(notes);
    }
    for (index, block) in doc.body.iter_mut().enumerate() {
        let Block::Para(p) = Arc::make_mut(block) else { continue };
        let mut anchors = Vec::new();
        let mut start = None;
        for (off, obj) in p.objects_with_offsets() {
            match obj {
                InlineObject::CommentStart { id } => start = Some((*id, off)),
                InlineObject::CommentEnd { id } => {
                    let Some((other, begin)) = start.take() else { continue };
                    if other != *id || begin + '\u{fffc}'.len_utf8() >= off || p.text[begin + '\u{fffc}'.len_utf8()..off].contains('\u{fffc}') {
                        continue;
                    }
                    let Some(c) = doc.comments.get(id) else { continue };
                    let Some(part) = doc.parts.get(&c.part) else { continue };
                    if notes.len() >= 1024 {
                        return Err(INVALID.into());
                    }
                    let body = part.blocks.iter().filter_map(|b| b.as_para()).map(|p| p.text.as_str()).collect::<Vec<_>>().join("\n");
                    let mut token = format!("WCNote{index}x{id}x{}", notes.len());
                    while p.text.contains(&token) {
                        if token.len() > 72 {
                            return Err(INVALID.into());
                        }
                        token.push('x');
                    }
                    anchors.push((begin, format!("{token}S")));
                    anchors.push((off, format!("{token}E")));
                    notes.push(Note { token, body, author: c.author.clone(), resolved: c.resolved });
                }
                _ => {}
            }
        }
        for (at, text) in anchors.into_iter().rev() {
            p.delete(at, at + '\u{fffc}'.len_utf8()).map_err(|_| INVALID)?;
            p.insert_text(at, &text, &Default::default()).map_err(|_| INVALID)?;
        }
    }
    Ok(notes)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn comment_keeps_the_second_occurrence_and_its_text() {
        let mut doc = Document::from_text("Zug 🚆 und tagSZugtagE in Köln");
        restore(&mut doc, vec![Note { token: "tag".to_string(), body: "Welches Gleis?".into(), author: "Redaktion".into(), resolved: false }])
            .unwrap();
        let mut opened = craft_docx::read(&craft_docx::write(&doc).unwrap()).unwrap();
        let notes = extract(&mut opened).unwrap();
        assert_eq!(notes.len(), 1);
        assert_eq!(notes[0].body, "Welches Gleis?");
        let token = &notes[0].token;
        assert_eq!(opened.body[0].as_para().unwrap().text, format!("Zug 🚆 und {token}SZug{token}E in Köln"));
        assert!(restore(&mut Document::from_text("ohne Anker"), notes).is_err());
    }
}
