import SwiftUI
import UIKit

@MainActor
final class EditingControls: ObservableObject {
    weak var view: UITextView?
    @Published var paged = true
    @Published var layout = PageLayout()
    @Published private(set) var currentPage = 1
    @Published private(set) var pageCount = 1

    func showPage(_ page: Int, of count: Int) {
        if currentPage != page { currentPage = page }
        if pageCount != count { pageCount = count }
    }

    func go(to page: Int) {
        guard let view, paged, (1...pageCount).contains(page) else { return }
        let y = CGFloat(page - 1) * layout.pitch
        let bottom = max(0, view.contentSize.height + view.contentInset.bottom - view.bounds.height)
        view.setContentOffset(CGPoint(x: 0, y: min(y, bottom)), animated: true)
    }
    @Published private(set) var isBold = false
    @Published private(set) var isItalic = false
    @Published private(set) var isUnderlined = false
    @Published private(set) var isStruck = false
    @Published private(set) var fontFamily = ""
    @Published private(set) var fontSize: CGFloat = 17
    @Published private(set) var alignment: NSTextAlignment = .natural
    @Published private(set) var selectionLength = 0

    func refresh() {
        guard let view else { return }
        let selection = view.selectedRange
        let attributes = selection.length > 0 && selection.location < view.textStorage.length
            ? view.textStorage.attributes(at: selection.location, effectiveRange: nil) : view.typingAttributes
        let font = (attributes[.font] as? UIFont) ?? view.font
        let traits = font?.fontDescriptor.symbolicTraits ?? []
        let bold = traits.contains(.traitBold)
        let italic = traits.contains(.traitItalic)
        let underlined = ((attributes[.underlineStyle] as? NSNumber)?.intValue ?? 0) != 0
        if isBold != bold { isBold = bold }
        if isItalic != italic { isItalic = italic }
        if isUnderlined != underlined { isUnderlined = underlined }
        let struck = ((attributes[.strikethroughStyle] as? NSNumber)?.intValue ?? 0) != 0
        if isStruck != struck { isStruck = struck }
        let family = font?.familyName ?? ""
        if fontFamily != family { fontFamily = family }
        let size = font?.pointSize ?? 17
        if fontSize != size { fontSize = size }
        let align = (attributes[.paragraphStyle] as? NSParagraphStyle)?.alignment ?? .natural
        if alignment != align { alignment = align }
        if selectionLength != selection.length { selectionLength = selection.length }
    }

    func bold() { perform(#selector(UIResponderStandardEditActions.toggleBoldface(_:))) }
    func italic() { perform(#selector(UIResponderStandardEditActions.toggleItalics(_:))) }
    func underline() { perform(#selector(UIResponderStandardEditActions.toggleUnderline(_:))) }

    func find(replace: Bool = false) {
        view?.becomeFirstResponder()
        view?.findInteraction?.presentFindNavigator(showingReplace: replace)
    }

    func insert(_ string: String) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        view.becomeFirstResponder()
        view.insertText(string)
    }

    func undo() { view?.undoManager?.undo(); refresh() }
    func redo() { view?.undoManager?.redo(); refresh() }

    func setSize(_ size: CGFloat) {
        change(.font) { ($0 as? UIFont ?? .preferredFont(forTextStyle: .body)).withSize(size) }
    }

    func setFamily(_ family: String) {
        change(.font) { current in
            let old = current as? UIFont ?? .preferredFont(forTextStyle: .body)
            let descriptor = UIFontDescriptor(fontAttributes: [.family: family])
            let traits = old.fontDescriptor.symbolicTraits.intersection([.traitBold, .traitItalic])
            return UIFont(descriptor: descriptor.withSymbolicTraits(traits) ?? descriptor, size: old.pointSize)
        }
    }

    func strike() {
        let value = isStruck ? 0 : NSUnderlineStyle.single.rawValue
        change(.strikethroughStyle) { _ in value }
    }

    func setColor(_ color: UIColor) { change(.foregroundColor) { _ in color } }

    func paragraph(_ edit: (NSMutableParagraphStyle) -> Void) {
        change(.paragraphStyle) { old in
            let style = (old as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
                ?? NSMutableParagraphStyle()
            edit(style)
            return style.copy()
        }
    }

    func indent(by delta: CGFloat) {
        paragraph { style in
            let newIndent = min(144, max(0, style.headIndent + delta))
            style.firstLineHeadIndent += newIndent - style.headIndent
            style.headIndent = newIndent
        }
    }

    // Work on UTF-16 ranges, preserving all other attributes in mixed selections.
    private func change(_ key: NSAttributedString.Key, transform: (Any?) -> Any) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        view.becomeFirstResponder()
        let selection = view.selectedRange
        guard NSMaxRange(selection) <= view.textStorage.length else { return }
        let range = key == .paragraphStyle
            ? (view.textStorage.string as NSString).paragraphRange(for: selection) : selection
        if range.length == 0 {
            var attributes = view.typingAttributes
            attributes[key] = transform(attributes[key])
            view.typingAttributes = attributes
            refresh()
            return
        }
        let before = view.textStorage.attributedSubstring(from: range)
        let formatted = NSMutableAttributedString(attributedString: before)
        before.enumerateAttribute(key, in: NSRange(location: 0, length: before.length)) { old, run, _ in
            formatted.addAttribute(key, value: transform(old), range: run)
        }
        if !before.isEqual(to: formatted) { apply(formatted, at: range, selection: selection) }
    }

    private func apply(_ value: NSAttributedString, at range: NSRange, selection: NSRange) {
        guard let view, NSMaxRange(range) <= view.textStorage.length else { return }
        let previous = view.textStorage.attributedSubstring(from: range)
        guard previous.string == value.string else { return }
        view.undoManager?.registerUndo(withTarget: self) { controls in
            controls.apply(previous, at: range, selection: selection)
        }
        view.textStorage.replaceCharacters(in: range, with: value)
        view.selectedRange = selection
        view.delegate?.textViewDidChange?(view)
        refresh()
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
    let paper: PageLayout?

    func makeCoordinator() -> Coordinator {
        Coordinator(document: $document, controls: controls)
    }

    func makeUIView(context: Context) -> PaperTextView {
        let view = PaperTextView.make()
        view.didTurnPage = { [weak controls] page, count in controls?.showPage(page, of: count) }
        view.accessibilityLabel = String(localized: "Document text")
        view.allowsEditingTextAttributes = true
        view.isFindInteractionEnabled = true
        view.keyboardDismissMode = .interactive
        view.overrideUserInterfaceStyle = .light
        view.adjustsFontForContentSizeCategory = true
        view.attributedText = document.text
        if document.text.length == 0 {
            view.font = .preferredFont(forTextStyle: .body)
        }
        view.delegate = context.coordinator
        controls.view = view
        Task { @MainActor in controls.refresh() }
        return view
    }

    func updateUIView(_ view: PaperTextView, context: Context) {
        view.configure(paper)
        view.isEditable = context.environment.isEnabled
        context.coordinator.document = $document
        // Replacing the storage on every keystroke disrupts composition and undo.
        guard view.markedTextRange == nil, !view.attributedText.isEqual(to: document.text) else { return }
        view.attributedText = document.text
        view.invalidatePages()
        Task { @MainActor in controls.refresh() }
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
            (textView as? PaperTextView)?.invalidatePages(followCaret: true)
            document.wrappedValue = RichDocument(text: textView.attributedText)
            controls.refresh()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            textView.setNeedsLayout()
            controls.refresh()
        }
    }
}
