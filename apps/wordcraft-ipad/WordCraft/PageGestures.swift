import UIKit

// Distances are measured in display points so 100% requires the same motion
// at any zoom. Momentum alone cannot complete a pull.
struct SheetPull {
    static let distance: CGFloat = 256.5
    private var start: CGFloat?
    private(set) var progress: CGFloat = 0
    private(set) var completed = false

    mutating func begin(translation: CGFloat, atBottom: Bool) {
        self = SheetPull()
        if atBottom { start = translation }
    }

    mutating func update(translation: CGFloat, atBottom: Bool) -> Bool {
        guard !completed else { return false }
        guard atBottom else {
            start = nil
            progress = 0
            return false
        }
        let origin = max(start ?? translation, translation)
        start = origin
        progress = min(1, max(0, (origin - translation) / Self.distance))
        completed = progress >= 1
        return completed
    }
}

enum MouseMagnification {
    static func accepts(enabled: Bool, modifiers: UIKeyModifierFlags) -> Bool {
        enabled || modifiers.contains(.command)
    }

    static func factor(from initial: CGFloat, translation: CGFloat) -> CGFloat {
        // Equal movements in opposite directions cancel even at high zoom.
        initial * exp(max(-4, min(4, translation / 360)))
    }
}

final class SheetIndicator: UIView {
    private let track = CAShapeLayer()
    private let arc = CAShapeLayer()
    private let percent = UILabel()
    private let title = UILabel()

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 218, height: 66))
        isUserInteractionEnabled = false
        isHidden = true
        layer.zPosition = 50
        backgroundColor = UIColor(red: 0.06, green: 0.19, blue: 0.36, alpha: 0.98)
        layer.cornerRadius = 33
        layer.shadowOpacity = 0.14
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 2)
        let path = UIBezierPath(arcCenter: CGPoint(x: 35, y: 33), radius: 24,
                                startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true)
        for ring in [track, arc] {
            ring.path = path.cgPath
            ring.lineWidth = 4
            ring.fillColor = UIColor.clear.cgColor
            ring.lineCap = .round
            layer.addSublayer(ring)
        }
        track.strokeColor = UIColor.white.withAlphaComponent(0.23).cgColor
        percent.frame = CGRect(x: 9, y: 12, width: 52, height: 42)
        percent.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        percent.textAlignment = .center
        title.frame = CGRect(x: 72, y: 5, width: 136, height: 56)
        title.numberOfLines = 2
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        for label in [percent, title] {
            label.textColor = .white
            addSubview(label)
        }
        isAccessibilityElement = true
        accessibilityTraits = [.updatesFrequently]
    }

    required init?(coder: NSCoder) { return nil }

    func display(_ value: CGFloat) {
        isHidden = value <= 0
        guard value > 0 else { return }
        let complete = value >= 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arc.strokeEnd = min(1, value)
        arc.strokeColor = (complete ? UIColor.systemMint : UIColor.systemCyan).cgColor
        CATransaction.commit()
        title.text = complete ? String(localized: "Page added") : String(localized: "Pull for a new page")
        percent.text = "\(Int(min(1, value) * 100))%"
        accessibilityLabel = title.text
        accessibilityValue = percent.text
    }
}
