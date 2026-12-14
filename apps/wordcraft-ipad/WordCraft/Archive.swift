import UIKit
import CryptoKit

enum ArchiveError: Error { case object, size, comment }

// RTF 1.9.1 ignorable destination. Other readers show markers, so the editor
// explicitly recommends DOCX for exchange and PDF for a faithful print copy.
struct ObjectArchive: Codable {
    static let marker = Data("{\\*\\wordcraftmeta ".utf8)
    static let limit = 48 * 1024 * 1024
    var layout: PageLayout
    var items: [DocumentObject] = []
    var notes: [ReviewNote]?
    var pageToken: String?
    var formatting: [FormatRun]?

    static func read(_ data: Data, exchange: Bool = false) throws -> RichDocument {
        var body = data
        var archive = ObjectArchive(layout: PageLayout())
        if let tag = body.range(of: marker, options: .backwards) {
            guard let end = body[tag.upperBound...].firstIndex(of: 125),
                  end - tag.upperBound <= limit,
                  let bytes = Data(base64Encoded: body.subdata(in: tag.upperBound..<end)),
                  let stored = try? JSONDecoder().decode(Self.self, from: bytes),
                  stored.items.count <= 128, [10, 15, 20, 25, 30].contains(stored.layout.marginMM) else {
                throw ArchiveError.object
            }
            archive = stored
            body.removeSubrange(tag.lowerBound...end)
        }
        let text = try NSMutableAttributedString(data: body, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                documentAttributes: nil)
        // The DOCX bridge terminates each paragraph with \par. UIKit treats
        // the final terminator as a new empty paragraph. Drop that one mark
        // only on this bridge, keeping user-entered breaks and native RTF.
        if exchange, body.suffix(6) == Data("\\par\n}".utf8), text.string.hasSuffix("\n") {
            text.deleteCharacters(in: NSRange(location: text.length - 1, length: 1))
        }
        var location = 0
        for item in archive.items {
            let string = text.string as NSString
            guard !item.token.isEmpty, item.token.utf8.count <= 96 else { throw ArchiveError.object }
            let search = NSRange(location: location, length: text.length - location)
            let found = string.range(of: item.token, options: .literal, range: search)
            guard found.location != NSNotFound else { throw ArchiveError.object }
            let attachment = try BlockAttachment(item)
            text.replaceCharacters(in: found, with: NSAttributedString(attachment: attachment))
            location = found.location + 1
        }
        if let token = archive.pageToken {
            guard token.hasPrefix("WCPage"), token.utf8.count <= 80 else { throw ArchiveError.object }
            let count = text.mutableString.replaceOccurrences(of: token, with: PageBreak.separator, options: .literal,
                                                               range: NSRange(location: 0, length: text.length))
            guard count > 0 else { throw ArchiveError.object }
        }
        if let runs = archive.formatting {
            guard runs.count <= 50000 else { throw ArchiveError.size }
            for run in runs { run.restore(text) }
        }
        try Annotation.restore(archive.notes ?? [], to: text)
        return RichDocument(text: text, layout: archive.layout)
    }

    static func write(_ source: RichDocument, exchange: Bool = false, snapshot: Bool = false) throws -> Data {
        // The same snapshot must not rotate the recovery history. Use a
        // content-derived namespace for placeholders in local backups only.
        let stem: String? = snapshot ? SHA256.hash(data: Data(source.text.string.utf8))
            .prefix(16).map { String(format: "%02x", $0) }.joined() : nil
        var archive = ObjectArchive(layout: source.layout)
        let text = NSMutableAttributedString(attributedString: source.text)
        var replacements: [(NSRange, String)] = []
        var invalid = false
        let range = NSRange(location: 0, length: text.length)
        source.text.enumerateAttribute(.attachment, in: range) { value, run, stop in
            guard let attachment = value as? NSTextAttachment else { return }
            guard let model = (attachment as? BlockAttachment)?.model else {
                invalid = true
                stop.pointee = true
                return
            }
            for index in run.location..<NSMaxRange(run) {
                var item = model
                if exchange { item.flattenTableColors() }
                if exchange, model.picture != nil,
                   (model.rotation ?? 0) != 0 || (model.cropX ?? 0) != 0 || (model.cropY ?? 0) != 0 {
                    guard let photo = model.renderedPhoto(limit: 1800),
                          let bytes = photo.jpegData(compressionQuality: 0.92) else {
                        invalid = true
                        stop.pointee = true
                        return
                    }
                    item.picture = bytes
                    item.aspect = photo.size.height / photo.size.width
                }
                if let stem {
                    item.token = "WC" + stem + String(format: "%03d", archive.items.count)
                } else {
                    item.token = "WC" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
                }
                archive.items.append(item)
                replacements.append((NSRange(location: index, length: 1), item.token))
            }
        }
        guard !invalid else { throw ArchiveError.object }
        guard archive.items.count <= 128 else { throw ArchiveError.size }
        let raw = text.string as NSString
        var position = 0
        while position < raw.length {
            let next = raw.range(of: PageBreak.separator, options: .literal,
                                 range: NSRange(location: position, length: raw.length - position))
            guard next.location != NSNotFound else { break }
            let token = archive.pageToken ?? "WCPage" + (stem ?? UUID().uuidString.replacingOccurrences(of: "-", with: ""))
            archive.pageToken = token
            replacements.append((next, token))
            position = NSMaxRange(next)
        }
        let annotations = Annotation.all(in: text)
        guard annotations.count <= 1024 else { throw ArchiveError.comment }
        var notes: [ReviewNote] = []
        for annotation in annotations {
            var note = annotation.note
            if exchange {
                guard !annotation.quote.contains(where: { $0.isNewline }), !annotation.quote.contains("\u{fffc}") else {
                    throw ArchiveError.comment
                }
                note.token = "WN" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
                replacements.append((NSRange(location: annotation.range.location, length: 0), note.token + "S"))
                replacements.append((NSRange(location: NSMaxRange(annotation.range), length: 0), note.token + "E"))
            } else {
                note.location = annotation.range.location
                note.quote = annotation.quote
            }
            notes.append(note)
        }
        archive.notes = notes
        let runs = try FormatRun.extract(text)
        if !exchange && !runs.isEmpty { archive.formatting = runs }
        text.removeAttribute(.reviewNote, range: range)
        replacements.sort { a, b in
            a.0.location == b.0.location ? a.0.length < b.0.length : a.0.location < b.0.location
        }
        for (range, token) in replacements.reversed() {
            text.replaceCharacters(in: range, with: NSAttributedString(string: token, attributes: [.font: UIFont.systemFont(ofSize: 13)]))
        }
        if exchange {
            text.append(NSAttributedString(string: PaperNote.appendix(source.text), attributes: [.font: UIFont.systemFont(ofSize: 12)]))
        }
        var body = try text.data(from: NSRange(location: 0, length: text.length),
                                 documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        guard let last = body.lastIndex(of: 125) else { throw CocoaError(.fileWriteUnknown) }
        let encoder = JSONEncoder()
        if snapshot { encoder.outputFormatting = .sortedKeys }
        let encoded = try encoder.encode(archive).base64EncodedData()
        guard encoded.count <= limit else { throw ArchiveError.size }
        // An intentional trailing line feed means the final paragraph is
        // empty. Give that paragraph its own terminator in the DOCX bridge.
        let end = exchange && text.string.hasSuffix("\n") ? Data("\\par\n".utf8) : Data()
        body.replaceSubrange(last..., with: end + marker + encoded + Data("}}".utf8))
        return body
    }
}
