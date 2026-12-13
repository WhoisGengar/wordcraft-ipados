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
    var cluster: String?
    var placement: PictureFlow?
    var left: CGFloat?
    var top: CGFloat?
    var rotation: Int?
    var cropX: Int?
    var cropY: Int?
    var widths: [Int]?
    var heights: [Int]?
    var fills: [String: String]?
    var joins: [String]?
    var stroke: String?
    var thickness: Int?
    var edges: Int?
    var dash: Int?
    var frameStyle: FrameStyle {
        get { FrameStyle(edges: edges ?? 63, ink: stroke ?? "A6BAD1", weight: thickness ?? 1, dash: dash ?? 0) }
        set {
            edges = newValue.edges
            stroke = newValue.ink
            thickness = newValue.weight
            dash = newValue.dash
        }
    }

    func merged(_ row: Int, _ column: Int) -> Bool {
        joins?.contains("\(row):\(column)") == true
    }

    func columnWidth(_ column: Int) -> Int {
        guard let widths, widths.indices.contains(column) else { return 165 }
        return max(90, min(320, widths[column]))
    }

    func rowHeight(_ row: Int) -> Int {
        guard let heights, heights.indices.contains(row) else { return 44 }
        return max(44, min(140, heights[row]))
    }

    mutating func remap(rows: [Int], columns: [Int]) {
        let w = columns.map { columnWidth($0) }
        let h = rows.map { rowHeight($0) }
        var colors: [String: String] = [:]
        var pairs: [String] = []
        for (r, oldRow) in rows.enumerated() {
            for (c, oldColumn) in columns.enumerated() {
                let key = "\(r):\(c)"
                colors[key] = fills?["\(oldRow):\(oldColumn)"]
                if columns.indices.contains(c + 1), columns[c + 1] == oldColumn + 1, merged(oldRow, oldColumn) {
                    pairs.append(key)
                }
            }
        }
        widths = widths == nil ? nil : w
        heights = heights == nil ? nil : h
        joins = pairs.isEmpty ? nil : pairs
        fills = colors.isEmpty ? nil : colors
    }


    static let newTable = DocumentObject(cells: Array(repeating: ["", "", ""], count: 3))

    var valid: Bool {
        if let cells {
            let count = cells.first?.count ?? 0
            return (joins ?? []).allSatisfy { key in
                let pos = key.split(separator: ":").compactMap { Int($0) }
                guard pos.count == 2, cells.indices.contains(pos[0]), pos[1] >= 0, pos[1] < count - 1,
                      cells[pos[0]].count == count else { return false }
                return cells[pos[0]][pos[1] + 1].isEmpty && !merged(pos[0], pos[1] - 1)
            } && picture == nil && (1...10).contains(cells.count) && (1...6).contains(count)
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
        let weights = (0..<columns).map { CGFloat(columnWidth($0)) }
        let widths = weights.map { width * $0 / weights.reduce(0, +) }
        func span(_ r: Int, _ c: Int) -> CGFloat {
            widths[c] + (merged(r, c) && c + 1 < columns ? widths[c + 1] : 0)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let fontSize: CGFloat = columns > 4 ? 11 : 13
        let rows = cells.enumerated().map { row, values in
            values.enumerated().map { c, value -> NSAttributedString in
                let fill = fills?["\(row):\(c)"].flatMap(Ink.parse)
                let light = fill.map { code -> Bool in
                    var white: CGFloat = 0
                    Ink.ui(code).getWhite(&white, alpha: nil)
                    return white > 0.53
                } ?? !(head && row == 0)
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byCharWrapping
                return NSAttributedString(string: value, attributes: [
                    .foregroundColor: light ? UIColor.black : UIColor.white,
                    .font: head && row == 0 ? UIFont.boldSystemFont(ofSize: fontSize) : UIFont.systemFont(ofSize: fontSize),
                    .paragraphStyle: style
                ])
            }
        }
        let heights = rows.enumerated().map { r, row in
            let maxHeight = row.enumerated().map { c, value in
                ceil(value.boundingRect(with: CGSize(width: span(r, c) - 14, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
            }.max() ?? 0
            return max(CGFloat(rowHeight(r) - 12), maxHeight + 14)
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
                Ink.ui(stroke ?? "A6BAD1").setStroke()
                var x: CGFloat = 0
                for (column, value) in row.enumerated() {
                    defer { x += widths[column] }
                    if merged(r, column - 1) { continue }
                    let rect = CGRect(x: x, y: y, width: span(r, column), height: heights[r])
                    if let fill = fills?["\(r):\(column)"].flatMap(Ink.parse) {
                        Ink.ui(fill).setFill()
                        context.fill(rect)
                    }
                    let line = CGFloat(max(0, min(6, thickness ?? 1))) / 2
                    if line > 0 {
                        let flags = frameStyle.cell(row: r, column: column, lastRow: r == rows.count - 1,
                            lastColumn: column + (merged(r, column) ? 2 : 1) == columns)
                        frameStyle.line(context.cgContext, rect: rect, flags: flags)
                    }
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
        if object.picture != nil {
            rendered = object.renderedPhoto(limit: 1400)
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

    func frame(for size: CGSize) -> CGRect {
        guard let pixels = image?.size, pixels.width > 0, pixels.height > 0 else { return .zero }
        let scale = min(max(1, size.width - 1) * CGFloat(model.percent) / 100 / pixels.width,
                        max(1, size.height - 32) / pixels.height)
        return CGRect(x: 0, y: 0, width: pixels.width * scale, height: pixels.height * scale)
    }

    override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect,
                                   glyphPosition position: CGPoint, characterIndex charIndex: Int) -> CGRect {
        guard let container = textContainer as? PaperContainer else { return bounds }
        if model.flow != .inline && container.paper != nil { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return frame(for: container.paper?.bodySize ?? CGSize(width: container.size.width, height: 900))
    }
}
