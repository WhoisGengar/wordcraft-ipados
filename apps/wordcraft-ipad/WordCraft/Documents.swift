import SwiftUI
import UniformTypeIdentifiers

// FileDocument can save a snapshot on a background queue. Only immutable copies
// of the text view's storage cross that boundary.
struct RichDocument: FileDocument, @unchecked Sendable {
    static var readableContentTypes: [UTType] { [.rtf] }
    let text: NSAttributedString
    var layout: PageLayout

    init(text: NSAttributedString = NSAttributedString(string: ""), layout: PageLayout = PageLayout()) {
        self.layout = layout
        self.text = NSAttributedString(attributedString: text)
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try self.init(rtf: data)
    }

    init(rtf: Data) throws {
        self = try ObjectArchive.read(rtf)
    }

    func rtf() throws -> Data { try ObjectArchive.write(self) }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try rtf())
    }
}

extension UTType {
    static let wordCraftDOCX = UTType(filenameExtension: "docx")
        ?? UTType(importedAs: "org.openxmlformats.wordprocessingml.document", conformingTo: .data)
}

// The viewer and exporter deal only in unmodified DOCX bytes. Never bind
// the RTF editor to a DOCX URL, even while saving a converted working copy.
struct DOCXCopy: FileDocument, Sendable {
    let id = UUID()
    static var readableContentTypes: [UTType] { [.wordCraftDOCX] }
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum DocumentExchange {
    static func message(for error: Error) -> String? {
        if let issue = error as? ArchiveError {
            if issue == .comment { return String(localized: "The comment range could not be converted.") }
            return issue == .size ? String(localized: "Too many objects or too much image data.")
                : String(localized: "The embedded object could not be converted.")
        }
        if let bridgeError = error as? RustString {
            return NSLocalizedString(bridgeError.toString(), value: String(localized: "The document could not be converted."),
                                     comment: "Document conversion error")
        }
        if let fileError = error as? CocoaError {
            switch fileError.code {
            case .userCancelled: return nil
            case .fileReadNoPermission, .fileWriteNoPermission:
                return String(localized: "Access to the file was denied.")
            case .fileReadNoSuchFile, .fileNoSuchFile:
                return String(localized: "The file could not be found.")
            case .fileWriteOutOfSpace:
                return String(localized: "There is not enough space to save the file.")
            case .fileReadCorruptFile:
                return String(localized: "The file is empty or damaged.")
            default: break
            }
        }
        return String(localized: "The file could not be opened or saved.")
    }

    static func readBytes(from url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        var result: Result<Data, Error>?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
            result = Result { try Data(contentsOf: file) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }

    static func readCopy(from url: URL) throws -> RichDocument {
        try editableCopy(of: DOCXCopy(data: readBytes(from: url)))
    }

    static func editableCopy(of source: DOCXCopy) throws -> RichDocument {
        try ObjectArchive.read(convert(source.data, using: docx_to_rtf), exchange: true)
    }

    static func export(_ document: RichDocument) throws -> DOCXCopy {
        try DOCXCopy(data: convert(ObjectArchive.write(document, exchange: true), using: rtf_to_docx))
    }

    private static func convert(
        _ data: Data, using codec: (UnsafeBufferPointer<UInt8>) throws -> RustVec<UInt8>
    ) throws -> Data {
        guard !data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let bytes = try data.withUnsafeBytes { try codec($0.bindMemory(to: UInt8.self)) }
        return withExtendedLifetime(bytes) { Data(bytes: bytes.as_ptr(), count: bytes.len()) }
    }
}
