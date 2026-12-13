import SwiftUI
import UIKit

enum PageSwipe {
    static func horizontal(_ v: CGPoint) -> Bool { abs(v.x) > abs(v.y) * 1.25 }
    static func reveal(open: Bool, travel: CGFloat, speed: CGFloat) -> Bool {
        let projected = travel + min(32, max(-32, speed * 0.075))
        return open ? projected < 28 : projected <= -28
    }
}

// One recognizer for touch, dragging with a pressed mouse button and
// horizontal trackpad scrolling. Reject vertical pans before recognition.
private struct RowPan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat, Bool) -> Void

    final class Delegate: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: nil)
            return PageSwipe.horizontal(v == .zero ? pan.translation(in: nil) : v)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Delegate { Delegate() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.allowedScrollTypesMask = .continuous
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let dx = pan.translation(in: nil).x
        switch pan.state {
        case .began, .changed: changed(dx)
        case .ended: ended(dx, pan.velocity(in: nil).x, false)
        default: ended(0, 0, true)
        }
    }
}

struct PageSwipeRow<Content: View>: View {
    let number: Int
    @Binding var revealed: Int?
    let duplicate: () -> Void
    let remove: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.editMode) private var editMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var translation: CGFloat = 0

    private var open: Bool { revealed == number }
    private var width: CGFloat { 164 }
    private var offset: CGFloat { min(0, max(-width, (open ? -width : 0) + translation)) }

    var body: some View {
        if editMode?.wrappedValue.isEditing == true {
            content()
        } else {
            content()
                .frame(maxWidth: .infinity)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .contentShape(Rectangle())
                .offset(x: offset)
                .overlay(alignment: .trailing) {
                    HStack(spacing: 4) {
                        swipeButton("Duplicate", "plus.square.on.square", .blue, duplicate)
                        swipeButton("Delete", "trash", .red, remove)
                    }
                    .frame(width: width)
                    .offset(x: width + offset)
                    .allowsHitTesting(open)
                    .accessibilityHidden(!open)
                }
                .clipped()
                .gesture(RowPan(changed: { travel in
                    if !open && revealed != nil { revealed = nil }
                    translation = travel
                }, ended: { travel, velocity, cancelled in
                    let show = cancelled ? open : PageSwipe.reveal(open: open, travel: travel, speed: velocity)
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.19)) {
                        translation = 0
                        revealed = show ? number : nil
                    }
                }))
                .accessibilityAction(named: Text("Duplicate page"), duplicate)
                .accessibilityAction(named: Text("Delete page"), remove)
        }
    }

    private func swipeButton(_ label: LocalizedStringKey, _ symbol: String, _ tint: Color,
                             _ action: @escaping () -> Void) -> some View {
        Button {
            revealed = nil
            action()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.body.bold())
                Text(label).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.75)
            }.foregroundStyle(.white).frame(width: 80, height: 66)
                .background(tint, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain)
    }
}
