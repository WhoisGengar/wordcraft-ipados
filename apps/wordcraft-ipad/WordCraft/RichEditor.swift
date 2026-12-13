import SwiftUI
import UIKit

@MainActor
final class EditingControls: ObservableObject {
    weak var view: UITextView?
    @Published private(set) var isBold = false
    @Published private(set) var isItalic = false
    @Published private(set) var isUnderlined = false

    func refresh() {
        guard let view else { return }
        let attributes = view.typingAttributes
        let font = (attributes[.font] as? UIFont) ?? view.font
        let traits = font?.fontDescriptor.symbolicTraits ?? []
        let bold = traits.contains(.traitBold)
        let italic = traits.contains(.traitItalic)
        let underlined = ((attributes[.underlineStyle] as? NSNumber)?.intValue ?? 0) != 0
        if isBold != bold { isBold = bold }
        if isItalic != italic { isItalic = italic }
        if isUnderlined != underlined { isUnderlined = underlined }
    }

    func bold() { perform(#selector(UIResponderStandardEditActions.toggleBoldface(_:))) }
    func italic() { perform(#selector(UIResponderStandardEditActions.toggleItalics(_:))) }
    func underline() { perform(#selector(UIResponderStandardEditActions.toggleUnderline(_:))) }

    func find() {
        view?.findInteraction?.presentFindNavigator(showingReplace: false)
    }

    private func perform(_ action: Selector) {
        guard let view, view.isEditable else { return }
        view.becomeFirstResponder()
        UIApplication.shared.sendAction(action, to: view, from: nil, for: nil)
        refresh()
    }
}

struct RichEditor: UIViewRepresentable {
    @Binding var document: RichDocument
    let controls: EditingControls

    func makeCoordinator() -> Coordinator {
        Coordinator(document: $document, controls: controls)
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.accessibilityLabel = String(localized: "Document text")
        view.allowsEditingTextAttributes = true
        view.isFindInteractionEnabled = true
        view.keyboardDismissMode = .interactive
        view.overrideUserInterfaceStyle = .light
        view.backgroundColor = .white
        view.adjustsFontForContentSizeCategory = true
        view.attributedText = document.text
        if document.text.length == 0 {
            view.font = .preferredFont(forTextStyle: .body)
        }
        view.delegate = context.coordinator
        controls.view = view
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let inset: CGFloat = context.environment.horizontalSizeClass == .regular ? 56 : 16
        if view.textContainerInset.left != inset {
            view.textContainerInset = UIEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        }
        view.isEditable = context.environment.isEnabled
        context.coordinator.document = $document
        // Replacing the storage on every keystroke disrupts composition and undo.
        guard view.markedTextRange == nil, !view.attributedText.isEqual(to: document.text) else { return }
        view.attributedText = document.text
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var document: Binding<RichDocument>
        let controls: EditingControls

        init(document: Binding<RichDocument>, controls: EditingControls) {
            self.document = document
            self.controls = controls
        }

        func textViewDidChange(_ textView: UITextView) {
            document.wrappedValue = RichDocument(text: textView.attributedText)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            controls.refresh()
        }
    }
}
