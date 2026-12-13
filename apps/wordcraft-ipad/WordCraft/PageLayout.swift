import CoreText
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
        let margin = CGFloat(marginMM) * 72 / 25.4
        let body = bounds.insetBy(dx: margin, dy: margin)
        let path = CGPath(rect: body, transform: nil)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        var failure: Error?
        var data = Data()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            let framesetter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
            data = renderer.pdfData { context in
                var offset = 0
                var page = 0
                repeat {
                    if Task.isCancelled { failure = CancellationError(); return }
                    guard page < 1000 else { failure = RenderError.tooLong; return }
                    page += 1
                    context.beginPage()
                    let cg = context.cgContext
                    if text.length > 0 {
                        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, nil)
                        let used = CTFrameGetVisibleStringRange(frame)
                        guard used.location == offset, used.length > 0 else {
                            failure = RenderError.noProgress
                            return
                        }
                        cg.saveGState()
                        cg.textMatrix = .identity
                        cg.translateBy(x: 0, y: bounds.height)
                        cg.scaleBy(x: 1, y: -1)
                        CTFrameDraw(frame, cg)
                        cg.restoreGState()
                        offset += used.length
                    }
                    if numbered {
                        let number = NSAttributedString(string: String(page), attributes: [
                            .font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.darkGray
                        ])
                        let size = number.size()
                        number.draw(at: CGPoint(x: bounds.midX - size.width / 2,
                                                y: bounds.height - (margin + size.height) / 2))
                    }
                } while offset < text.length
            }
        }
        if let failure { throw failure }
        return PDFCopy(data: data)
    }
}
