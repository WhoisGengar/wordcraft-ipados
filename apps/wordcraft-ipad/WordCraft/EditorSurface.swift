import UIKit

// The text view owns all scrolling. Zoom changes the viewport measured in paper
// points, never the text attributes, the paper container or its line breaks.
final class EditorSurface: UIView {
    let editor: PaperTextView
    let controls: EditingControls
    private var paper: PageLayout? = PageLayout()
    private var zoom: CGFloat = 1
    private var scale: CGFloat = 0
    private var startZoom: CGFloat = 1
    private var pinchPaperPoint: CGPoint?
    private var pinchLocation: CGPoint?
    private let objects = ObjectInteraction()

    init(editor: PaperTextView, controls: EditingControls) {
        self.editor = editor
        self.controls = controls
        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = UIColor(white: 0.925, alpha: 1)
        addSubview(editor)
        editor.surface = self
        objects.surface = self
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(magnify(_:)))
        addGestureRecognizer(pinch)
        editor.panGestureRecognizer.maximumNumberOfTouches = 1
        let tap = UITapGestureRecognizer(target: self, action: #selector(clearSelection))
        tap.cancelsTouchesInView = false
        editor.addGestureRecognizer(tap)
        tap.delegate = objects
    }

    required init?(coder: NSCoder) { return nil }

    @objc private func clearSelection() {
        if controls.selectedObject != nil { controls.selectedObject = nil }
    }

    func configure(paper: PageLayout?, zoom: CGFloat) {
        let changed = self.paper != paper || self.zoom != zoom
        self.paper = paper
        self.zoom = zoom
        if changed { setNeedsLayout() }
        objects.updateSelection()
    }

    @objc private func magnify(_ pinch: UIPinchGestureRecognizer) {
        switch pinch.state {
        case .began:
            startZoom = zoom
            pinchPaperPoint = pinch.location(in: editor)
        case .changed, .ended:
            pinchLocation = pinch.location(in: self)
            controls.setZoom(startZoom * pinch.scale)
            zoom = controls.zoom
            setNeedsLayout()
            layoutIfNeeded()
            if pinch.state == .ended { pinchPaperPoint = nil; pinchLocation = nil }
        default:
            pinchPaperPoint = nil
            pinchLocation = nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        let width = paper.map { $0.bounds.width + 2 * PaperTextView.edge } ?? bounds.width
        let baseline = paper == nil ? 1 : min(1.15, bounds.width / width)
        let factor = max(0.05, baseline * zoom)
        let size = CGSize(width: min(width, bounds.width / factor), height: bounds.height / factor)
        let old = editor.bounds
        let changed = abs(factor - scale) > 0.0001
        let hadLayout = scale > 0
        scale = factor
        if changed { editor.transform = CGAffineTransform(scaleX: factor, y: factor) }
        if editor.bounds.size != size { editor.bounds.size = size }
        editor.center = CGPoint(x: bounds.midX, y: bounds.midY)
        editor.configure(paper)
        editor.layoutIfNeeded()
        if let location = pinchLocation, let anchor = pinchPaperPoint {
            let origin = CGPoint(x: anchor.x - (location.x - editor.frame.minX) / factor,
                                 y: anchor.y - (location.y - editor.frame.minY) / factor)
            editor.contentOffset = editor.bounded(origin)
        } else if changed && hadLayout {
            // Keep the visible caret stable, or the center if browsing elsewhere.
            var anchor = CGPoint(x: old.midX, y: old.midY)
            if editor.isFirstResponder, let selection = editor.selectedTextRange {
                let caret = editor.caretRect(for: selection.end)
                if old.intersects(caret) { anchor = CGPoint(x: caret.midX, y: caret.midY) }
            }
            let target = CGPoint(x: anchor.x - (anchor.x - old.minX) * size.width / max(1, old.width),
                                 y: anchor.y - (anchor.y - old.minY) * size.height / max(1, old.height))
            editor.contentOffset = editor.bounded(target)
        } else if old.height > size.height, editor.isFirstResponder, let selection = editor.selectedTextRange {
            editor.reveal(editor.caretRect(for: selection.end), from: old.origin)
        }
        updateObjects()
    }

    func updateObjects() { objects.layout() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { objects.cancelDrag() }
    }
}
