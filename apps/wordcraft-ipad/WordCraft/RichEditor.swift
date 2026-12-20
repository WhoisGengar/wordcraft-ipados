import SwiftUI
import UIKit

@MainActor
final class EditingControls: ObservableObject {
    weak var view: UITextView?
    @Published var fileURL: URL?
    @Published var backupRevision = 0
    @Published var focusMode = false
    @Published var replaceImage: ObjectTarget?
    @Published var panel: EditorPanel?
    @Published var noteCount = 0
    @Published var chooseDesktop = false
    @Published var openDesktop = false
    @Published var copyFormat: CopyFormat?
    var commentSelection = NSRange(location: 0, length: 0)

    func newComment() {
        commentSelection = view?.selectedRange ?? NSRange(location: 0, length: 0)
        panel = .compose
    }

    @Published var paged = true
    @Published var objectDraft: Draft?
    @Published var selectedObject: ObjectTarget?
    @Published var rulers = false
    @Published var zoom: CGFloat = 1

    func setZoom(_ factor: CGFloat) {
        guard factor.isFinite else { return }
        let value = min(5, max(0.2, factor))
        if value != zoom { zoom = value }
    }

    @Published var layout = PageLayout()
    @Published private(set) var currentPage = 1
    @Published private(set) var pageCount = 1

    // A pull always appends at the document end. Never replace a selection
    // left behind on an earlier sheet, even while the keyboard is hidden.
    @discardableResult
    func appendSheet() -> Bool {
        guard paged, let view = view as? PaperTextView, view.isEditable, view.markedTextRange == nil,
              view.sheetCount < 1000 else { return false }
        selectedObject = nil
        let end = NSRange(location: view.textStorage.length, length: 0)
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 17),
                                                         .foregroundColor: UIColor.black]
        let separator = NSAttributedString(string: PageBreak.separator, attributes: attributes)
        apply(separator, at: end, selection: NSRange(location: end.location + 1, length: 0))
        view.typingAttributes = attributes
        view.invalidatePages()
        view.layoutIfNeeded()
        showPage(view.sheetCount, of: view.sheetCount)
        let point = CGPoint(x: 0, y: CGFloat(view.sheetCount - 1) * layout.pitch)
        view.setContentOffset(view.bounded(point), animated: !UIAccessibility.isReduceMotionEnabled && !view.isDragging)
        UIAccessibility.post(notification: .announcement, argument: String(localized: "New page") + " " + String(view.sheetCount))
        return true
    }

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

    func stepSize(_ delta: CGFloat) {
        change(.font) { current in
            let font = current as? UIFont ?? UIFont.preferredFont(forTextStyle: .body)
            return font.withSize(min(96, max(8, font.pointSize + delta)))
        }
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

    func highlight(_ color: UIColor) {
        change(.backgroundColor) { _ in color }
    }

    func style(size: CGFloat, bold: Bool, color: UIColor, spacing: CGFloat) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        view.becomeFirstResponder()
        let selection = view.selectedRange
        let range = (view.textStorage.string as NSString).paragraphRange(for: selection)
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = spacing
        let attributes: [NSAttributedString.Key: Any] = [
            .font: bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size),
            .foregroundColor: color, .paragraphStyle: paragraph
        ]
        if range.length == 0 {
            view.typingAttributes = attributes
            refresh()
            return
        }
        let value = NSMutableAttributedString(attributedString: view.textStorage.attributedSubstring(from: range))
        value.addAttributes(attributes, range: NSRange(location: 0, length: value.length))
        apply(value, at: range, selection: selection)
    }

    func objects() -> [ObjectTarget] {
        guard let storage = view?.textStorage else { return [] }
        var result: [ObjectTarget] = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            if let attachment = value as? BlockAttachment {
                for index in range.location..<NSMaxRange(range) {
                    result.append(ObjectTarget(id: index, model: attachment.model))
                }
            }
        }
        return result
    }

    func put(_ object: DocumentObject?, replacing target: ObjectTarget?) throws {
        guard let view, view.isEditable, view.markedTextRange == nil else { throw ArchiveError.object }
        let storage = view.textStorage
        var range = view.selectedRange
        if let target {
            guard objects().contains(target) else { throw ArchiveError.object }
            range = NSRange(location: target.id, length: 1)
        }
        guard NSMaxRange(range) <= storage.length else { throw ArchiveError.object }
        let result = NSMutableAttributedString(string: "")
        if let object {
            let existing = objects().filter { !NSLocationInRange($0.id, range) }
            let bytes = existing.reduce(object.picture?.count ?? 0) { $0 + ($1.model.picture?.count ?? 0) }
            guard existing.count < 128, bytes <= 24 * 1024 * 1024 else { throw ArchiveError.size }
            let block = try BlockAttachment(object)
            let separator = NSAttributedString(string: "\n", attributes: [.font: UIFont.systemFont(ofSize: 17)])
            let string = storage.string as NSString
            if target == nil && range.location > 0 && ![10, 0x2029].contains(string.character(at: range.location - 1)) {
                result.append(separator)
            }
            result.append(NSAttributedString(attachment: block))
            if target == nil && (NSMaxRange(range) == storage.length || string.character(at: NSMaxRange(range)) != 10) {
                result.append(separator)
            }
        }
        selectedObject = nil
        apply(result, at: range, selection: NSRange(location: range.location + result.length, length: 0))
        view.typingAttributes = [.font: UIFont.systemFont(ofSize: 17), .foregroundColor: UIColor.black]
    }

    func apply(_ value: NSAttributedString, at range: NSRange, selection: NSRange) {
        guard let view, NSMaxRange(range) <= view.textStorage.length else { return }
        let previous = view.textStorage.attributedSubstring(from: range)
        let oldSelection = view.selectedRange
        let replacement = NSRange(location: range.location, length: value.length)
        view.undoManager?.registerUndo(withTarget: self) { controls in
            controls.apply(previous, at: replacement, selection: oldSelection)
        }
        view.textStorage.replaceCharacters(in: range, with: value)
        (view as? PaperTextView)?.invalidatePages()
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
    @ObservedObject var controls: EditingControls
    let paper: PageLayout?

    func makeCoordinator() -> Coordinator {
        Coordinator(document: $document, controls: controls)
    }

    func makeUIView(context: Context) -> EditorSurface {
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
        Task { @MainActor in controls.refresh(); controls.refreshNotes() }
        context.coordinator.displayed = document.text
        return EditorSurface(editor: view, controls: controls)
    }

    func updateUIView(_ surface: EditorSurface, context: Context) {
        let view = surface.editor
        surface.configure(paper: paper, zoom: controls.zoom)
        view.isEditable = context.environment.isEnabled
        context.coordinator.document = $document
        // Replacing the storage on every keystroke disrupts composition and undo.
        guard view.markedTextRange == nil, context.coordinator.displayed !== document.text else { return }
        context.coordinator.displayed = document.text
        guard !view.attributedText.isEqual(to: document.text) else { return }
        view.attributedText = document.text
        view.invalidatePages()
        Task { @MainActor in controls.refresh(); controls.refreshNotes() }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var document: Binding<RichDocument>
        var displayed: NSAttributedString?
        let controls: EditingControls

        init(document: Binding<RichDocument>, controls: EditingControls) {
            self.document = document
            self.controls = controls
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            (textView as? PaperTextView)?.rememberViewport()
            if text == "\n", controls.continueList(at: range) { return false }
            return true
        }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard range.length > 0 else { return nil }
            let options = UIMenu(title: String(localized: "Formatting"), children: [
                UIAction(title: String(localized: "Bold"), image: UIImage(systemName: "bold")) { [weak self] _ in self?.controls.bold() },
                UIAction(title: String(localized: "Italic"), image: UIImage(systemName: "italic")) { [weak self] _ in self?.controls.italic() },
                UIAction(title: String(localized: "Underline"), image: UIImage(systemName: "underline")) { [weak self] _ in self?.controls.underline() },
                UIAction(title: String(localized: "Paragraph")) { [weak self] _ in self?.controls.panel = .paragraph },
                UIAction(title: String(localized: "Borders and shading")) { [weak self] _ in self?.controls.panel = .borders }
            ])
            return UIMenu(children: suggestedActions + [options])
        }

        func textViewDidChange(_ textView: UITextView) {
            if controls.selectedObject != nil { controls.selectedObject = nil }
            (textView as? PaperTextView)?.invalidatePages(followCaret: true)
            let snapshot = RichDocument(text: textView.attributedText, layout: controls.layout)
            displayed = snapshot.text
            document.wrappedValue = snapshot
            if UserDefaults.standard.bool(forKey: "wordcraft.automaticBackups") { controls.backupRevision += 1 }
            controls.refreshNotes()
            controls.refresh()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            textView.setNeedsLayout()
            controls.refresh()
        }
    }
}
