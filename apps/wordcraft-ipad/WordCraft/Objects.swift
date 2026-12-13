import UIKit
import ImageIO

// A block occupies one attachment character. Its underlying editable data is immutable.
// A new attachment replaces the old one on edit, so undo and file snapshots stay independent.
struct DocumentObject: Codable, Equatable {
    var token = ""
    var cells: [[String]]?
    var head = true
    var picture: Data?
    var percent = 100
    var alt = ""
    var aspect: CGFloat?

    static let newTable = DocumentObject(cells: Array(repeating: ["", "", ""], count: 3))

    var valid: Bool {
        if let cells {
            let count = cells.first?.count ?? 0
            return picture == nil && (1...10).contains(cells.count) && (1...6).contains(count)
                && cells.allSatisfy { $0.count == count && $0.allSatisfy { $0.utf8.count <= 4096 } }
        }
        return picture != nil && (10...100).contains(percent)
    }

    var description: String {
        if let cells {
            return cells.map { $0.joined(separator: ", ") }.joined(separator: ". ")
        }
        return alt.isEmpty ? String(localized: "Picture") : alt
    }

    static func thumbnail(_ data: Data, limit: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              cg.width > 0, cg.height > 0 else { return nil }
        return UIImage(cgImage: cg)
    }

    static func photo(_ data: Data) throws -> Self {
        guard data.count <= 50 * 1024 * 1024, let image = thumbnail(data, limit: 1800),
              let jpeg = image.jpegData(compressionQuality: 0.88) else { throw ArchiveError.object }
        return Self(picture: jpeg, percent: 60, aspect: image.size.height / image.size.width)
    }

    // Render the complete table as one unbreakable block. Shrink the text for narrow columns.
    func tableImage() -> UIImage? {
        guard valid, let cells, let columns = cells.first?.count else { return nil }
        let width: CGFloat = 480
        let cellWidth = width / CGFloat(columns)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let fontSize: CGFloat = columns > 4 ? 11 : 13
        let rows = cells.enumerated().map { row, values in
            values.map { value -> NSAttributedString in
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byCharWrapping
                return NSAttributedString(string: value, attributes: [
                    .foregroundColor: head && row == 0 ? UIColor.white : UIColor(white: 0.12, alpha: 1),
                    .font: head && row == 0 ? UIFont.boldSystemFont(ofSize: fontSize) : UIFont.systemFont(ofSize: fontSize),
                    .paragraphStyle: style
                ])
            }
        }
        let heights = rows.map { row in
            let maxHeight = row.map {
                ceil($0.boundingRect(with: CGSize(width: cellWidth - 14, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
            }.max() ?? 0
            return max(32, maxHeight + 14)
        }
        let height = heights.reduce(0, +)
        guard height <= 900 else { return nil }
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            var y: CGFloat = 0
            for (r, row) in rows.enumerated() {
                let blue = UIColor(red: 0.09, green: 0.27, blue: 0.51, alpha: 1)
                let stripe = UIColor(red: 0.94, green: 0.96, blue: 0.99, alpha: 1)
                (head && r == 0 ? blue : (r.isMultiple(of: 2) ? stripe : UIColor.white)).setFill()
                context.fill(CGRect(x: 0, y: y, width: width, height: heights[r]))
                UIColor(red: 0.65, green: 0.73, blue: 0.82, alpha: 1).setStroke()
                for (column, value) in row.enumerated() {
                    let rect = CGRect(x: CGFloat(column) * cellWidth, y: y, width: cellWidth, height: heights[r])
                    context.cgContext.stroke(rect.insetBy(dx: 0.25, dy: 0.25), width: 0.5)
                    value.draw(with: rect.insetBy(dx: 7, dy: 6), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                }
                y += heights[r]
            }
        }
    }
}

final class BlockAttachment: NSTextAttachment {
    let model: DocumentObject

    init(_ object: DocumentObject) throws {
        guard object.valid else { throw ArchiveError.object }
        let rendered: UIImage?
        if let data = object.picture {
            rendered = DocumentObject.thumbnail(data, limit: 1400)
        } else {
            rendered = object.tableImage()
        }
        guard let rendered else { throw ArchiveError.object }
        model = object
        super.init(data: nil, ofType: nil)
        image = rendered
        accessibilityLabel = object.description
        bounds = frame(for: PageLayout().bodySize)
    }

    required init?(coder: NSCoder) { return nil }

    private func frame(for size: CGSize) -> CGRect {
        guard let pixels = image?.size, pixels.width > 0, pixels.height > 0 else { return .zero }
        let scale = min(max(1, size.width - 1) * CGFloat(model.percent) / 100 / pixels.width,
                        max(1, size.height - 32) / pixels.height)
        return CGRect(x: 0, y: 0, width: pixels.width * scale, height: pixels.height * scale)
    }

    override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect,
                                   glyphPosition position: CGPoint, characterIndex charIndex: Int) -> CGRect {
        guard let container = textContainer as? PaperContainer else { return bounds }
        return frame(for: container.paper?.bodySize ?? CGSize(width: container.size.width, height: 900))
    }
}
