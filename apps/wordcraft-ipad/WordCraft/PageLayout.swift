import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct PDFCopy: FileDocument, Sendable {
    static var readableContentTypes: [UTType] { [.pdf] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct PageLayout: Equatable, Sendable, Codable {
    enum Paper: String, CaseIterable, Sendable, Codable {
        case a4 = "A4", a5 = "A5", letter = "US Letter"

        var points: CGSize {
            switch self {
            case .a4: return CGSize(width: 595.28, height: 841.89)
            case .a5: return CGSize(width: 419.53, height: 595.28)
            case .letter: return CGSize(width: 612, height: 792)
            }
        }
    }

    var paper: Paper = .a4
    var landscape = false
    var marginMM = 20
    var numbered = true
    var showTotal: Bool?

    var totalEnabled: Bool {
        get { showTotal == true }
        set { showTotal = newValue ? true : nil }
    }
    var lineNumbers: Bool?
    var uniqueCover: Bool?
    var coverHeader: String?
    var coverFooter: String?
    var numberFrom: Int?
    var numberStart: Int?
    var header = ""
    var footer = ""

    func bands(page: Int, total: Int) -> [(NSAttributedString, CGRect)] {
        let cover = page == 1 && uniqueCover == true
        let header = cover ? (coverHeader ?? "") : self.header
        let footer = cover ? (coverFooter ?? "") : self.footer
        let first = min(1000, max(1, numberFrom ?? 1))
        let base = min(9999, max(1, numberStart ?? 1))
        let pageNumber = page - first + base
        let y = margin / 2 - 7
        let bottom = bounds.height - margin / 2 - 7
        let reserved: CGFloat = totalEnabled ? 126 : 36
        let available = bodySize.width - (numbered ? reserved : 0)
        var result: [(NSAttributedString, CGRect)] = []
        func add(_ text: String, _ rect: CGRect, _ alignment: NSTextAlignment) {
            guard !text.isEmpty else { return }
            let style = NSMutableParagraphStyle()
            style.alignment = alignment
            style.lineBreakMode = .byTruncatingTail
            let string = NSAttributedString(string: text, attributes: [
                .font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.darkGray, .paragraphStyle: style
            ])
            result.append((string, rect))
        }
        add(header, CGRect(x: margin, y: y, width: bodySize.width, height: 15), .left)
        add(footer, CGRect(x: margin, y: bottom, width: available, height: 15), .left)
        if numbered && page >= first && !cover {
            let width = footer.isEmpty ? bodySize.width : reserved - 2
            let label = totalEnabled
                ? String(localized: "Page") + " " + String(pageNumber) + " " + String(localized: "of") + " " + String(total - first + base)
                : String(pageNumber)
            add(label, CGRect(x: bounds.width - margin - width, y: bottom, width: width, height: 15),
                footer.isEmpty ? .center : .right)
        }
        return result
    }

    var bounds: CGRect {
        let size = paper.points
        return CGRect(origin: .zero, size: landscape ? CGSize(width: size.height, height: size.width) : size)
    }

    enum RenderError: Error { case noProgress, attachment, tooLong, notes }

    // Always use the light appearance of the editor's paper, including in system dark mode.
    func render(_ document: RichDocument) throws -> PDFCopy {
        let text = document.text
        let range = NSRange(location: 0, length: text.length)
        var hasAttachment = false
        text.enumerateAttribute(.attachment, in: range) { value, _, stop in
            if value != nil && !(value is BlockAttachment) { hasAttachment = true; stop.pointee = true }
        }
        guard !hasAttachment else { throw RenderError.attachment }
        try Task.checkCancellation()
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        var failure: Error?
        var data = Data()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            // This TextKit stack belongs only to the export task. Use the same printable
            // width and line placement as the editor, independent of screen zoom.
            let storage = NSTextStorage(attributedString: text)
            let manager = PaperLayoutManager()
            manager.allowsNonContiguousLayout = false
            let container = PaperContainer(size: bodySize)
            container.configure(paper: self, width: bodySize.width)
            storage.addLayoutManager(manager)
            manager.addTextContainer(container)
            defer { storage.removeLayoutManager(manager) }
            container.prepareAnnotations()
            container.positionPictures()
            manager.ensureLayout(for: container)
            let annotations = container.marginalia()
            if container.noteOverflow { failure = RenderError.notes; return }
            let glyphs = manager.glyphRange(for: container)
            var starts = [0]
            manager.enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, glyphRange, stop in
                let index = pageIndex(at: line.minY)
                if Task.isCancelled { failure = CancellationError() }
                if index >= 1000 { failure = RenderError.tooLong }
                if line.height > bodySize.height { failure = RenderError.noProgress }
                if failure != nil { stop.pointee = true; return }
                while starts.count <= index { starts.append(glyphRange.location) }
            }
            guard failure == nil else { return }
            if manager.extraLineFragmentTextContainer != nil {
                let last = pageIndex(at: manager.extraLineFragmentRect.minY)
                guard last < 1000 else { failure = RenderError.tooLong; return }
                while starts.count <= last { starts.append(NSMaxRange(glyphs)) }
            }
            starts.append(NSMaxRange(glyphs))
            data = renderer.pdfData { context in
                for page in 1..<starts.count {
                    if Task.isCancelled { failure = CancellationError(); return }
                    context.beginPage()
                    let lines = NSRange(location: starts[page - 1], length: starts[page] - starts[page - 1])
                    let origin = CGPoint(x: margin, y: margin - CGFloat(page - 1) * pitch)
                    let pictures = container.pictures.filter { $0.sheet == page - 1 }
                    for picture in pictures where picture.block.model.flow == .behind { picture.draw(origin: origin) }
                    if lines.length > 0 {
                        manager.drawBackground(forGlyphRange: lines, at: origin)
                        manager.drawGlyphs(forGlyphRange: lines, at: origin)
                    }
                    for picture in pictures where picture.block.model.flow != .behind { picture.draw(origin: origin) }
                    for (string, frame) in bands(page: page, total: starts.count - 1) + (annotations[page - 1] ?? []) {
                        string.draw(in: frame)
                    }
                }
            }
        }
        if let failure { throw failure }
        return PDFCopy(data: data)
    }
}
