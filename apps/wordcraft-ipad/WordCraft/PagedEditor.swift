import UIKit

extension PageLayout {
    var margin: CGFloat { CGFloat(marginMM) * 72 / 25.4 }
    var bodySize: CGSize { bounds.insetBy(dx: margin, dy: margin).size }
    var pitch: CGFloat { bounds.height + 18 }

    func pageIndex(at y: CGFloat) -> Int {
        max(0, Int(floor((y + margin) / pitch)))
    }
}

// One text storage and one selection. Only the line positions change at a page boundary.
// The text container's origin is the upper left of the first page's printable area.
final class PaperContainer: NSTextContainer {
    var paper: PageLayout?
    override var isSimpleRectangularTextContainer: Bool { false }

    override func lineFragmentRect(forProposedRect proposedRect: CGRect, at characterIndex: Int,
                                   writingDirection baseWritingDirection: NSWritingDirection,
                                   remaining remainingRect: UnsafeMutablePointer<CGRect>?) -> CGRect {
        var rect = proposedRect
        if let paper {
            let start = floor(rect.minY / paper.pitch) * paper.pitch
            if rect.minY > start && rect.maxY > start + paper.bodySize.height {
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
    private var dirty = true
    private(set) var sheetCount = 1
    var didTurnPage: ((Int, Int) -> Void)?
    private var reported = (0, 0)
    private var reporting = false
    private var followInsertion = false
    private var paper: PageLayout? { (textContainer as? PaperContainer)?.paper }

    static func make() -> PaperTextView {
        let storage = NSTextStorage()
        let manager = NSLayoutManager()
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
        container.configure(paper: layout, width: width)
        textContainerInset = UIEdgeInsets(top: edge, left: edge, bottom: edge, right: edge)
        backgroundColor = layout == nil ? .white : UIColor(white: 0.925, alpha: 1)
        sheets.values.forEach { $0.removeFromSuperlayer() }
        sheets.removeAll()
        contentInset = .zero
        invalidatePages()
    }

    func invalidatePages(followCaret: Bool = false) {
        followInsertion = followCaret
        dirty = true
        setNeedsLayout()
    }

    override func layoutSubviews() {
        if paper == nil, bounds.width > 32 { configure(nil) }
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, let paper else { return }
        if dirty {
            dirty = false
            layoutManager.ensureLayout(for: textContainer)
            let used = layoutManager.usedRect(for: textContainer)
            let end = max(used.maxY, layoutManager.extraLineFragmentRect.maxY)
            sheetCount = 1 + paper.pageIndex(at: max(0, end - 0.01))
        }
        // Keep the entire last sheet scrollable even when it contains just one line.
        let total = CGFloat(sheetCount) * paper.pitch + 2 * Self.edge - (paper.pitch - paper.bounds.height)
        let bottom = max(0, total - contentSize.height)
        if abs(contentInset.bottom - bottom) > 0.5 { contentInset.bottom = bottom }
        let first = min(sheetCount - 1, max(0, Int(floor(bounds.minY / paper.pitch)) - 1))
        let last = min(sheetCount - 1, max(first, Int(ceil(bounds.maxY / paper.pitch))))
        drawSheets(first...last, paper: paper)
        var visible = min(sheetCount - 1, paper.pageIndex(at: bounds.midY - textContainerInset.top))
        if isFirstResponder, let selection = selectedTextRange, selection.isEmpty {
            let caret = caretRect(for: selection.end)
            if followInsertion && !bounds.contains(caret) {
                scrollRectToVisible(caret.insetBy(dx: 0, dy: -12), animated: false)
            }
            if bounds.intersects(caret.insetBy(dx: -1, dy: 0)) {
                visible = min(sheetCount - 1, paper.pageIndex(at: caret.midY - textContainerInset.top))
            }
        }
        followInsertion = false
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
            for (string, frame) in paper.bands(page: index + 1) {
                let band = CATextLayer()
                band.string = string
                let style = string.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
                switch style?.alignment {
                case .center: band.alignmentMode = .center
                case .right: band.alignmentMode = .right
                default: band.alignmentMode = .left
                }
                band.contentsScale = traitCollection.displayScale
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
