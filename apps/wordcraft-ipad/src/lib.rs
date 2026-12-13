//! Both codecs speak craft-wordmodel. Keep documents in memory across the
//! conversion so the Rust side never needs access to a file provider's URL.

mod objects;
mod review;

#[swift_bridge::bridge]
mod ffi {
    #[swift_bridge(swift_repr = "struct")]
    struct DocumentCounts {
        words: usize,
        characters: usize,
        nonspace: usize,
    }

    extern "Rust" {
        fn document_counts(text: &str) -> DocumentCounts;
        fn docx_to_rtf(input: &[u8]) -> Result<Vec<u8>, String>;
        fn rtf_to_docx(input: &[u8]) -> Result<Vec<u8>, String>;
    }
}

fn document_counts(text: &str) -> ffi::DocumentCounts {
    ffi::DocumentCounts {
        words: wordcraft_doc::count_words(text),
        characters: wordcraft_doc::count_chars(text),
        nonspace: wordcraft_doc::count_chars_no_spaces(text),
    }
}

fn docx_to_rtf(input: &[u8]) -> Result<Vec<u8>, String> {
    // Send stable localization keys across the bridge, including for errors
    // whose diagnostic text contains arbitrary strings from the document.
    use craft_docx::DocxError;
    let document = craft_docx::read(input).map_err(|error| match error {
        DocxError::PasswordRequired | DocxError::WrongPassword | DocxError::Encryption(_) => "This DOCX file is encrypted.",
        DocxError::Limit(_) => "This DOCX file exceeds the import limits.",
        _ => "This DOCX file could not be read.",
    })?;
    objects::editable(document)
}

fn rtf_to_docx(input: &[u8]) -> Result<Vec<u8>, String> {
    let (body, extra) = objects::separate(input)?;
    let mut document = craft_rtf::doc::import(&body).map_err(|_| "The rich text could not be converted.")?;
    if let Some(extra) = extra {
        extra.apply(&mut document)?;
    }
    craft_docx::write(&document).map_err(|_| "The DOCX copy could not be created.".to_owned())
}

#[cfg(test)]
mod tests {
    use super::{docx_to_rtf, rtf_to_docx};
    use wordcraft_doc::{Document, StoryRef};

    #[test]
    fn desktop_document_survives_the_ipad_editor_exchange() {
        let text = "Grüße aus Köln\n東京 und 🌍";
        let original = wordcraft_docx::write(&Document::from_text(text)).unwrap();
        let editable = docx_to_rtf(&original).unwrap();
        let copy = rtf_to_docx(&editable).unwrap();
        let reopened = wordcraft_docx::read(&copy).unwrap();
        assert_eq!(reopened.plain_text(StoryRef::Body), text);
    }

    #[test]
    fn formatting_stops_at_the_end_of_the_selection() {
        let package = rtf_to_docx(br"{\rtf1\ansi {\b Bold} plain}").unwrap();
        let doc = wordcraft_docx::read(&package).unwrap();
        let paths = doc.para_paths(StoryRef::Body);
        let paragraph = doc.para(StoryRef::Body, &paths[0]).unwrap();
        assert_eq!(paragraph.text, "Bold plain");
        assert_eq!(paragraph.props_of_char(0).bold, Some(true));
        assert_ne!(paragraph.props_of_char(5).bold, Some(true));
    }

    #[test]
    fn invalid_files_do_not_become_blank_documents() {
        assert!(docx_to_rtf(b"not a package").is_err());
        assert!(rtf_to_docx(b"not rich text").is_err());
    }
}
