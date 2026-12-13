import UIKit

extension PageLayout {
    var margin: CGFloat { CGFloat(marginMM) * 72 / 25.4 }
    var bodySize: CGSize { bounds.insetBy(dx: margin, dy: margin).size }
    var pitch: CGFloat { bounds.height + 18 }

    func pageIndex(at y: CGFloat) -> Int {
        max(0, Int(floor((y + margin) / pitch)))
    }
}

// Reserve the Unicode paragraph separator for explicit page boundaries.
// It acts like a single deletable paragraph end, including in draft mode.
enum PageBreak {
    static let separator = "\u{2029}"

    static func follows(_ position: Int, in storage: NSTextStorage?) -> Bool {
        guard let storage, position > 0, position <= storage.length else { return false }
        return (storage.string as NSString).character(at: position - 1) == 0x2029
    }

    static func nextTop(_ y: CGFloat, pitch: CGFloat) -> CGFloat {
        // TextKit can ask again with an already adjusted proposal.
        max(1, ceil((y - 0.01) / pitch)) * pitch
    }
}

// The insertion point after a trailing separator is an extra line fragment,
// with no glyphs. It must start on the same sheet in the editor and the PDF.
class PaperLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        paintFrames(glyphsToShow, origin: origin)
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }

    override func setExtraLineFragmentRect(_ fragmentRect: CGRect, usedRect: CGRect, textContainer: NSTextContainer) {
        var line = fragmentRect
        var used = usedRect
        if let paper = (textContainer as? PaperContainer)?.paper,
           let storage = textStorage, PageBreak.follows(storage.length, in: storage) {
            let y = PageBreak.nextTop(line.minY, pitch: paper.pitch)
            used.origin.y += y - line.minY
            line.origin.y = y
        }
        super.setExtraLineFragmentRect(line, usedRect: used, textContainer: textContainer)
    }
}

// One text storage and one selection. Only the line positions change at a page boundary.
// The text container's origin is the upper left of the first page's printable area.
final class PaperContainer: NSTextContainer {
    var paper: PageLayout?
    var pictures: [FloatingPicture] = []
    var anchors: [(NSRange, PaperNote)] = []
    var noteArea: CGFloat = 0
    var noteOverflow = false
    override var isSimpleRectangularTextContainer: Bool { false }

    override func lineFragmentRect(forProposedRect proposedRect: CGRect, at characterIndex: Int,
                                   writingDirection baseWritingDirection: NSWritingDirection,
                                   remaining remainingRect: UnsafeMutablePointer<CGRect>?) -> CGRect {
        var rect = proposedRect
        if let paper {
            if PageBreak.follows(characterIndex, in: layoutManager?.textStorage) {
                rect.origin.y = PageBreak.nextTop(rect.minY, pitch: paper.pitch)
            }
            let start = floor(rect.minY / paper.pitch) * paper.pitch
            if rect.minY > start && rect.maxY > start + paper.bodySize.height - noteArea {
                rect.origin.y = start + paper.pitch
            }
        }
        return super.lineFragmentRect(forProposedRect: rect, at: characterIndex,
                                      writingDirection: baseWritingDirection, remaining: remainingRect)
    }

    func configure(paper: PageLayout?, width: CGFloat) {
        let changed = self.paper != paper
        self.paper = paper
        widthTracksTextView = false
        heightTracksTextView = false
        lineFragmentPadding = 0
        let target = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        if size != target { size = target }
        if changed { layoutManager?.textContainerChangedGeometry(self) }
    }
}

final class PaperTextView: UITextView {
    static let edge: CGFloat = 14
    private var sheets: [Int: CALayer] = [:]
    private var pictureLayers: [CALayer] = []
    private var annotations: [Int: [(NSAttributedString, CGRect)]] = [:]
    private var dirty = true

    private func positionPictures() {
        guard let container = textContainer as? PaperContainer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        pictureLayers.forEach { $0.removeFromSuperlayer() }
        pictureLayers.removeAll()
        container.positionPictures()
        for item in container.pictures {
            let image = CALayer()
            image.contents = item.block.image?.cgImage
            image.frame = item.rect.offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
            image.zPosition = item.block.model.flow == .behind ? -0.5 : 1
            layer.addSublayer(image)
            pictureLayers.append(image)
        }
    }
    private(set) var sheetCount = 1
    var didTurnPage: ((Int, Int) -> Void)?
    private var reported = (0, 0)
    private var reporting = false
    weak var surface: EditorSurface?
    private var editOrigin: CGPoint?
    private var followInsertion = false
    private var pageExtent: CGSize = .zero

    // UIKit scrolls the caret inside the content area minus the scroll insets.
    // The unused part of the last sheet is paper, never an occluding inset.
    override var contentSize: CGSize {
        get { super.contentSize }
        set {
            let size = CGSize(width: max(newValue.width, pageExtent.width),
                              height: max(newValue.height, pageExtent.height))
            if super.contentSize != size { super.contentSize = size }
        }
    }

    private func reserveSheets(_ layout: PageLayout?) {
        let extent = layout.map {
            CGSize(width: $0.bounds.width + 2 * Self.edge,
                   height: CGFloat(sheetCount - 1) * $0.pitch + $0.bounds.height + 2 * Self.edge)
        } ?? .zero
        guard pageExtent != extent else { return }
        pageExtent = extent
        if layout != nil { contentSize = extent }
    }

    func rememberViewport() {
        editOrigin = contentOffset
    }

    func bounded(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(0, point.x), max(0, contentSize.width - bounds.width)),
                y: min(max(0, point.y), max(0, contentSize.height - bounds.height)))
    }

    // Only move along axes where the insertion point leaves the visible area.
    func reveal(_ rect: CGRect, from origin: CGPoint) {
        guard rect.minY.isFinite, rect.minX.isFinite, !isDragging, !isDecelerating else { return }
        var point = origin
        if rect.minY < point.y { point.y = rect.minY - 12 }
        else if rect.maxY > point.y + bounds.height { point.y = rect.maxY - bounds.height + 12 }
        if rect.minX < point.x { point.x = rect.minX - 12 }
        else if rect.maxX > point.x + bounds.width { point.x = rect.maxX - bounds.width + 12 }
        let target = bounded(point)
        if abs(target.y - contentOffset.y) > 0.5 || abs(target.x - contentOffset.x) > 0.5 {
            setContentOffset(target, animated: false)
        }
    }
    private var paper: PageLayout? { (textContainer as? PaperContainer)?.paper }

    static func make() -> PaperTextView {
        let storage = NSTextStorage()
        let manager = ReviewLayoutManager()
        manager.allowsNonContiguousLayout = false
        let container = PaperContainer(size: CGSize(width: PageLayout().bodySize.width,
                                                    height: CGFloat.greatestFiniteMagnitude))
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        let view = PaperTextView(frame: .zero, textContainer: container)
        view.contentInsetAdjustmentBehavior = .never
        view.alwaysBounceVertical = true
        view.configure(PageLayout())
        return view
    }

    func configure(_ layout: PageLayout?) {
        guard let container = textContainer as? PaperContainer else { return }
        let edge = layout.map { Self.edge + $0.margin } ?? 16
        let width = layout?.bodySize.width ?? max(1, bounds.width - 2 * edge)
        guard container.paper != layout || abs(container.size.width - width) > 0.01 ||
                textContainerInset.left != edge else { return }
        if layout == nil {
            pictureLayers.forEach { $0.removeFromSuperlayer() }
            pictureLayers.removeAll()
            container.pictures.removeAll()
            if !container.exclusionPaths.isEmpty { container.exclusionPaths = [] }
        }
        reserveSheets(layout)
        container.configure(paper: layout, width: width)
        textContainerInset = UIEdgeInsets(top: edge, left: edge, bottom: edge, right: edge)
        backgroundColor = layout == nil ? .white : UIColor(white: 0.925, alpha: 1)
        sheets.values.forEach { $0.removeFromSuperlayer() }
        sheets.removeAll()
        invalidatePages()
    }

    func invalidatePages(followCaret: Bool = false) {
        followInsertion = followCaret
        if !followCaret { editOrigin = nil }
        dirty = true
        setNeedsLayout()
    }

    override func layoutSubviews() {
        if paper == nil, bounds.width > 32 { configure(nil) }
        super.layoutSubviews()
        defer { surface?.updateObjects() }
        guard bounds.width > 0, bounds.height > 0, let paper else {
            editOrigin = nil
            followInsertion = false
            return
        }
        if dirty {
            dirty = false
            let container = textContainer as? PaperContainer
            container?.prepareAnnotations()
            positionPictures()
            layoutManager.ensureLayout(for: textContainer)
            if !annotations.isEmpty || paper.lineNumbers == true || container?.anchors.isEmpty == false {
                annotations = container?.marginalia() ?? [:]
                sheets.values.forEach { $0.removeFromSuperlayer() }
                sheets.removeAll()
            }
            let used = layoutManager.usedRect(for: textContainer)
            let end = max(used.maxY, layoutManager.extraLineFragmentRect.maxY)
            let count = 1 + paper.pageIndex(at: max(0, end - 0.01))
            if count != sheetCount && paper.numbered && paper.totalEnabled {
                sheets.values.forEach { $0.removeFromSuperlayer() }
                sheets.removeAll()
            }
            sheetCount = count
        }
        reserveSheets(paper)
        let follow = followInsertion
        let origin = editOrigin ?? contentOffset
        followInsertion = false
        if follow { editOrigin = nil }
        let first = min(sheetCount - 1, max(0, Int(floor(bounds.minY / paper.pitch)) - 1))
        let last = min(sheetCount - 1, max(first, Int(ceil(bounds.maxY / paper.pitch))))
        drawSheets(first...last, paper: paper)
        var visible = min(sheetCount - 1, paper.pageIndex(at: bounds.midY - textContainerInset.top))
        if isFirstResponder, let selection = selectedTextRange, selection.isEmpty {
            let caret = caretRect(for: selection.end)
            if follow { reveal(caret, from: origin) }
            if bounds.intersects(caret.insetBy(dx: -1, dy: 0)) {
                visible = min(sheetCount - 1, paper.pageIndex(at: caret.midY - textContainerInset.top))
            }
        }
        report(visible + 1, of: sheetCount)
    }

    private func drawSheets(_ range: ClosedRange<Int>, paper: PageLayout) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for index in Array(sheets.keys) where !range.contains(index) {
            sheets.removeValue(forKey: index)?.removeFromSuperlayer()
        }
        for index in range where sheets[index] == nil {
            let sheet = CALayer()
            sheet.frame = paper.bounds.offsetBy(dx: Self.edge, dy: Self.edge + CGFloat(index) * paper.pitch)
            sheet.backgroundColor = UIColor.white.cgColor
            sheet.borderColor = UIColor(white: 0.83, alpha: 1).cgColor
            sheet.borderWidth = 0.5
            sheet.shadowColor = UIColor.black.cgColor
            sheet.shadowOffset = CGSize(width: 0, height: 1)
            sheet.shadowRadius = 3
            sheet.shadowOpacity = 0.14
            sheet.shadowPath = UIBezierPath(rect: sheet.bounds).cgPath
            sheet.zPosition = -1
            for (string, frame) in paper.bands(page: index + 1, total: sheetCount) + (annotations[index] ?? []) {
                let band = CATextLayer()
                band.string = string
                let style = string.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
                switch style?.alignment {
                case .center: band.alignmentMode = .center
                case .right: band.alignmentMode = .right
                default: band.alignmentMode = .left
                }
                band.contentsScale = traitCollection.displayScale
                band.isWrapped = frame.height > 16
                band.truncationMode = .end
                band.frame = frame
                sheet.addSublayer(band)
            }
            layer.addSublayer(sheet)
            sheets[index] = sheet
        }
    }

    private func report(_ page: Int, of count: Int) {
        guard reported != (page, count) else { return }
        reported = (page, count)
        guard !reporting else { return }
        reporting = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            reporting = false
            didTurnPage?(reported.0, reported.1)
        }
    }
}
