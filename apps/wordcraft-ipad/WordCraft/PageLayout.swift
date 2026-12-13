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

struct PageLayout: Equatable, Sendable {
    enum Paper: String, CaseIterable, Sendable {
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

    var bounds: CGRect {
        let size = paper.points
        return CGRect(origin: .zero, size: landscape ? CGSize(width: size.height, height: size.width) : size)
    }

    enum RenderError: Error { case noProgress, attachment, tooLong }

    // Always use the light appearance of the editor's paper, including in system dark mode.
    func render(_ document: RichDocument) throws -> PDFCopy {
        let text = document.text
        let range = NSRange(location: 0, length: text.length)
        var hasAttachment = false
        text.enumerateAttribute(.attachment, in: range) { value, _, stop in
            if value != nil { hasAttachment = true; stop.pointee = true }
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
            let manager = NSLayoutManager()
            manager.allowsNonContiguousLayout = false
            let container = PaperContainer(size: bodySize)
            container.configure(paper: self, width: bodySize.width)
            storage.addLayoutManager(manager)
            manager.addTextContainer(container)
            defer { storage.removeLayoutManager(manager) }
            manager.ensureLayout(for: container)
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
                    if lines.length > 0 {
                        let origin = CGPoint(x: margin, y: margin - CGFloat(page - 1) * pitch)
                        manager.drawBackground(forGlyphRange: lines, at: origin)
                        manager.drawGlyphs(forGlyphRange: lines, at: origin)
                    }
                    if numbered {
                        let number = NSAttributedString(string: String(page), attributes: [
                            .font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.darkGray
                        ])
                        let size = number.size()
                        number.draw(at: CGPoint(x: bounds.midX - size.width / 2,
                                                y: bounds.height - (margin + size.height) / 2))
                    }
                }
            }
        }
        if let failure { throw failure }
        return PDFCopy(data: data)
    }
}
