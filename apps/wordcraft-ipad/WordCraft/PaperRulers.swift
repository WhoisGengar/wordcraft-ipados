import UIKit

@MainActor
final class PaperRuler: UIView {
    weak var surface: EditorSurface?
    private let vertical: Bool

    init(vertical: Bool) {
        self.vertical = vertical
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .secondarySystemBackground
        isAccessibilityElement = true
        accessibilityLabel = String(localized: "Margins")
        accessibilityTraits = [.adjustable]
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(adjust(_:))))
    }

    required init?(coder: NSCoder) { return nil }

    override func accessibilityIncrement() { step(5) }
    override func accessibilityDecrement() { step(-5) }

    private func step(_ delta: Int) {
        guard let controls = surface?.controls else { return }
        controls.layout.marginMM = min(30, max(10, controls.layout.marginMM + delta))
    }

    @objc private func adjust(_ pan: UIPanGestureRecognizer) {
        guard let surface, pan.state == .changed || pan.state == .ended else { return }
        let p = pan.location(in: surface.editor)
        let paper = surface.controls.layout
        let position = vertical ? (p.y - PaperTextView.edge).truncatingRemainder(dividingBy: paper.pitch) : p.x - PaperTextView.edge
        let length = vertical ? paper.bounds.height : paper.bounds.width
        let distance = min(position, length - position)
        let mm = 5 * Int((distance * 25.4 / 360).rounded())
        step(mm - paper.marginMM)
    }

    override func draw(_ rect: CGRect) {
        guard let surface, let cg = UIGraphicsGetCurrentContext() else { return }
        let editor = surface.editor
        let paper = surface.controls.layout
        let scale = editor.transform.a
        let first = vertical ? max(0, Int(editor.bounds.minY / paper.pitch) - 1) : 0
        let last = vertical ? min(editor.sheetCount - 1, Int(editor.bounds.maxY / paper.pitch) + 1) : 0
        guard first <= last else { return }
        let length = vertical ? paper.bounds.height : paper.bounds.width
        let mm = 72.0 / 25.4 * scale
        for page in first...last {
            let origin = editor.convert(CGPoint(x: PaperTextView.edge, y: PaperTextView.edge + CGFloat(page) * paper.pitch), to: self)
            let start = vertical ? origin.y : origin.x
            func band(_ offset: CGFloat, _ width: CGFloat, _ depth: CGFloat) -> CGRect {
                vertical ? CGRect(x: bounds.width - depth, y: offset, width: depth, height: width)
                         : CGRect(x: offset, y: bounds.height - depth, width: width, height: depth)
            }
            cg.setFillColor(UIColor.systemBackground.cgColor)
            cg.fill(band(start + paper.margin * scale, (vertical ? paper.bodySize.height : paper.bodySize.width) * scale, 22))
            let stepSize = mm < 1.8 ? 10 : 5
            for n in stride(from: 0, through: Int(length * 25.4 / 72), by: stepSize) {
                let x = start + CGFloat(n) * mm
                cg.setFillColor(UIColor.secondaryLabel.cgColor)
                cg.fill(band(x, 0.8, n % 10 == 0 ? 6 : 3))
                if n > 0 && n % (mm < 1.8 ? 50 : 10) == 0 {
                    let pos = vertical ? CGPoint(x: 1, y: x - 5) : CGPoint(x: x - 5, y: 1)
                    (String(n / 10) as NSString).draw(at: pos, withAttributes: [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.label])
                }
            }
            cg.setFillColor(UIColor.systemBlue.cgColor)
            for x in [paper.margin, length - paper.margin] { cg.fill(band(start + x * scale - 2, 4, 12)) }
        }
    }
}
