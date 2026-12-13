import SwiftUI
import UniformTypeIdentifiers

extension RichDocument {
    func withoutComments() -> RichDocument {
        let copy = NSMutableAttributedString(attributedString: text)
        copy.removeAttribute(.reviewNote, range: NSRange(location: 0, length: copy.length))
        return RichDocument(text: copy, layout: layout)
    }

    var textForExport: String {
        let copy = NSMutableAttributedString(attributedString: text)
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length), options: .reverse) { item, range, _ in
            guard let block = item as? BlockAttachment else { return }
            let content = block.model.cells?.map { $0.joined(separator: "\t") }.joined(separator: "\n")
                ?? "[" + block.model.description + "]"
            copy.replaceCharacters(in: range, with: content)
        }
        return copy.string.replacingOccurrences(of: PageBreak.separator, with: "\n\n") + PaperNote.appendix(text)
    }
}

enum CopyFormat: String {
    case original, clean, plain

    var suffix: String {
        switch self {
        case .original: return String(localized: "-Copy")
        case .clean: return String(localized: "-Without comments")
        case .plain: return String(localized: "-Text")
        }
    }
}

struct WorkingCopy: FileDocument, Sendable {
    static var readableContentTypes: [UTType] { [.rtf, .plainText] }
    let source: RichDocument
    let format: CopyFormat

    init(source: RichDocument, format: CopyFormat) {
        self.source = source
        self.format = format
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        if configuration.contentType.conforms(to: .plainText) {
            guard let string = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
            source = RichDocument(text: NSAttributedString(string: string))
            format = .plain
        } else {
            source = try RichDocument(rtf: data)
            format = .original
        }
    }

    func bytes() throws -> Data {
        switch format {
        case .original: return try source.rtf()
        case .clean: return try source.withoutComments().rtf()
        case .plain: return Data(source.textForExport.utf8)
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try bytes())
    }
}

struct DocumentInfo: View {
    let source: RichDocument
    let fileURL: URL?
    let controls: EditingControls
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let notes = Annotation.all(in: source.text)
        let objects = controls.objects()
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        Image(systemName: "doc.richtext.fill").font(.largeTitle).foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: fileURL?.lastPathComponent ?? String(localized: "Untitled document"))
                                .font(.headline)
                            Text("RTF working document").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 8)
                    if let fileURL {
                        LabeledContent("Folder", value: fileURL.deletingLastPathComponent().lastPathComponent)
                    }
                    LabeledContent("Paper size", value: source.layout.paper.rawValue)
                    LabeledContent("Margins", value: String(source.layout.marginMM) + " mm")
                    if controls.paged { LabeledContent("Pages", value: String(controls.pageCount)) }
                }
                Section("Contents") {
                    LabeledContent("Words", value: String(document_counts(source.text.string).words))
                    LabeledContent("Tables", value: String(objects.filter { $0.model.cells != nil }.count))
                    LabeledContent("Pictures", value: String(objects.filter { $0.model.picture != nil }.count))
                    LabeledContent("Open comments", value: String(notes.filter { !$0.note.resolved }.count))
                    LabeledContent("Resolved comments", value: String(notes.filter { $0.note.resolved }.count))
                }
                Section("Sharing") {
                    Text("The RTF and DOCX copies include comments. Choose a copy without comments or a PDF to omit them.")
                    Text("Plain text includes cell contents and picture descriptions without formatting.")
                    Text("To rename or move a document, close it and press and hold its name in Files.")
                }
            }
            .navigationTitle("Document details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
    }
}
