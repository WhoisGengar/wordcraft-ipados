import UIKit

// The text view owns all scrolling. Zoom changes the viewport measured in paper
// points, never the text attributes, the paper container or its line breaks.
final class EditorSurface: UIView, UIGestureRecognizerDelegate {
    let editor: PaperTextView
    let controls: EditingControls
    private var paper: PageLayout? = PageLayout()
    private var zoom: CGFloat = 1
    private var scale: CGFloat = 0
    private var startZoom: CGFloat = 1
    private var pinchPaperPoint: CGPoint?
    private var pinchLocation: CGPoint?
    private let objects = ObjectInteraction()
    private let across = PaperRuler(vertical: false)
    private let down = PaperRuler(vertical: true)
    private let indicator = SheetIndicator()
    private var pull = SheetPull()
    private var trackingPull = false
    private var wheelActive = false
    private var wheelStart: CGFloat = 1
    private var wheelOrigin: CGFloat = 0
    private var hideIndicator: Task<Void, Never>?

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
        pinch.allowedTouchTypes = [UITouch.TouchType.direct, .indirect, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        addGestureRecognizer(pinch)
        editor.panGestureRecognizer.maximumNumberOfTouches = 1
        editor.panGestureRecognizer.addTarget(self, action: #selector(pullAtEnd(_:)))
        addSubview(indicator)
        for ruler in [across, down] {
            ruler.surface = self
            ruler.isHidden = true
            ruler.layer.zPosition = 12
            addSubview(ruler)
        }
        // Only indirect scrolling. Touch pans and pinches stay with the
        // text view and its existing two-finger recognizer.
        let wheel = UIPanGestureRecognizer(target: self, action: #selector(scrollZoom(_:)))
        wheel.allowedTouchTypes = []
        wheel.allowedScrollTypesMask = .all
        wheel.delegate = self
        addGestureRecognizer(wheel)
        editor.panGestureRecognizer.require(toFail: wheel)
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
        if self.paper != paper { cancelPull() }
        self.paper = paper
        self.zoom = zoom
        if changed { setNeedsLayout() }
        updateObjects()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
        event.type == .scroll && MouseMagnification.accepts(enabled: false, modifiers: event.modifierFlags)
    }

    private func zoomAroundAnchor(_ target: CGFloat, at location: CGPoint) {
        pinchLocation = location
        controls.setZoom(target)
        zoom = controls.zoom
        setNeedsLayout()
        layoutIfNeeded()
    }

    private func clearAnchor() {
        pinchLocation = nil
        pinchPaperPoint = nil
    }

    @objc private func scrollZoom(_ wheel: UIPanGestureRecognizer) {
        let y = wheel.translation(in: self).y
        switch wheel.state {
        case .began:
            cancelPull()
            wheelActive = true
            wheelStart = zoom
            wheelOrigin = y
            let pointer = wheel.location(in: self)
            let anchor = bounds.contains(pointer) && pointer != .zero ? pointer : CGPoint(x: bounds.midX, y: bounds.midY)
            pinchPaperPoint = convert(anchor, to: editor)
            pinchLocation = anchor
            // A discrete wheel tick may have no changed phase.
            if y != 0 {
                wheelOrigin = 0
                zoomAroundAnchor(MouseMagnification.factor(from: wheelStart, translation: y), at: anchor)
            }
        case .changed, .ended:
            if let point = pinchLocation, wheelActive {
                zoomAroundAnchor(MouseMagnification.factor(from: wheelStart, translation: y - wheelOrigin), at: point)
            }
            if wheel.state == .ended { wheelActive = false; clearAnchor() }
        default:
            wheelActive = false
            clearAnchor()
        }
    }

    @objc private func magnify(_ pinch: UIPinchGestureRecognizer) {
        switch pinch.state {
        case .began:
            cancelPull()
            startZoom = zoom
            pinchPaperPoint = pinch.location(in: editor)
        case .changed:
            zoomAroundAnchor(startZoom * pinch.scale, at: pinch.location(in: self))
        case .ended:
            // Once a finger lifts the centroid can jump to the remaining
            // finger. Use the last two-finger position for the final update.
            if let location = pinchLocation { zoomAroundAnchor(startZoom * pinch.scale, at: location) }
            clearAnchor()
        default:
            clearAnchor()
        }
    }

    private func cancelPull() {
        trackingPull = false
        pull = SheetPull()
        hideIndicator?.cancel()
        indicator.display(0)
    }

    @objc private func pullAtEnd(_ pan: UIPanGestureRecognizer) {
        let bottom = max(0, editor.contentSize.height + editor.adjustedContentInset.bottom - editor.bounds.height)
        let atBottom = editor.contentOffset.y >= bottom - 1
        handlePull(state: pan.state, translation: pan.translation(in: self).y, atBottom: atBottom)
    }

    func handlePull(state: UIGestureRecognizer.State, translation: CGFloat, atBottom: Bool) {
        guard paper != nil, controls.paged, editor.isEditable, editor.markedTextRange == nil,
              pinchPaperPoint == nil, !wheelActive else { cancelPull(); return }
        if state == .began {
            cancelPull()
            trackingPull = true
            pull.begin(translation: translation, atBottom: atBottom)
            return
        }
        guard trackingPull else { return }
        guard state == .changed || state == .ended else { cancelPull(); return }
        let crossed = pull.update(translation: translation, atBottom: atBottom)
        if !pull.completed || crossed { indicator.display(pull.progress) }
        if crossed {
            guard controls.appendSheet() else { cancelPull(); return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            hideIndicator = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                self?.indicator.display(0)
            }
        }
        if state == .ended {
            trackingPull = false
            if pull.completed {
                controls.go(to: editor.sheetCount)
            } else {
                indicator.display(0)
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        indicator.center = CGPoint(x: bounds.midX, y: max(34, bounds.maxY - 58))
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

    func updateObjects() {
        objects.layout()
        let visible = controls.rulers && paper != nil
        for ruler in [across, down] {
            ruler.isHidden = !visible
            if visible {
                ruler.accessibilityValue = String(controls.layout.marginMM) + " mm"
                ruler.setNeedsDisplay()
            }
        }
        if visible {
            across.frame = CGRect(x: 22, y: 0, width: max(0, bounds.width - 22), height: 22)
            down.frame = CGRect(x: 0, y: 22, width: 22, height: max(0, bounds.height - 22))
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { objects.cancelDrag(); cancelPull(); clearAnchor() }
    }
}
