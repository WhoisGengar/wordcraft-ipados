import UIKit

// The marker is editable text. Keep it separate from the attributes of the
// first word, especially comments. A tab distinguishes "1." from ordinary prose.
enum ListKind: Equatable {
    case bullet, number, none

    func prefix(_ number: Int) -> String {
        switch self {
        case .bullet: return "• "
        case .number: return "\(number).\t"
        case .none: return ""
        }
    }

    static func marker(in line: String) -> (kind: ListKind, number: Int, length: Int) {
        if line.hasPrefix("• ") { return (.bullet, 0, 2) }
        let digits = line.prefix(7).prefix { $0.isASCII && $0.isNumber }
        if digits.count <= 6, let index = Int(digits), line.dropFirst(digits.count).hasPrefix(".\t") {
            return (.number, index, digits.count + 2)
        }
        return (.none, 0, 0)
    }
}

extension EditingControls {
    private func markerString(_ string: String, at index: Int, in view: UITextView) -> NSAttributedString {
        let original = index < view.textStorage.length
            ? view.textStorage.attributes(at: index, effectiveRange: nil) : view.typingAttributes
        let attrs: [NSAttributedString.Key: Any] = original.filter { [.font, .foregroundColor, .paragraphStyle].contains($0.key) }
        return NSAttributedString(string: string, attributes: attrs)
    }

    func list(_ kind: ListKind) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        view.becomeFirstResponder()
        let selection = view.selectedRange
        let string = view.textStorage.string as NSString
        guard NSMaxRange(selection) <= string.length else { return }
        let range = string.paragraphRange(for: selection)
        let result = NSMutableAttributedString(attributedString: view.textStorage.attributedSubstring(from: range))
        var changes: [(NSRange, NSAttributedString)] = []
        var cursor = range.location
        var ordinal = 1
        repeat {
            var end = cursor
            var contentEnd = cursor
            string.getParagraphStart(nil, end: &end, contentsEnd: &contentEnd, for: NSRange(location: cursor, length: 0))
            let line = string.substring(with: NSRange(location: cursor, length: contentEnd - cursor))
            if !line.contains("\u{fffc}") && (!line.isEmpty || selection.length == 0) {
                let current = ListKind.marker(in: line)
                let old = NSRange(location: cursor - range.location, length: current.length)
                let replacement = markerString(kind.prefix(ordinal), at: cursor, in: view)
                if old.length > 0 || replacement.length > 0 { changes.append((old, replacement)) }
                ordinal += 1
            }
            guard end > cursor else { break }
            cursor = end
        } while cursor < NSMaxRange(range)
        guard !changes.isEmpty else { return }
        var caret = selection.location - range.location
        for (old, replacement) in changes.reversed() {
            if caret >= old.location { caret = max(caret, NSMaxRange(old)) + replacement.length - old.length }
            result.replaceCharacters(in: old, with: replacement)
        }
        let next = selection.length == 0 ? NSRange(location: range.location + caret, length: 0)
            : NSRange(location: range.location, length: result.length)
        apply(result, at: range, selection: next)
    }

    // Only intercept Return at the end of a marked paragraph. Native text
    // input handles composition, pastes, selections and paragraph splits.
    func continueList(at range: NSRange) -> Bool {
        guard let view, view.isEditable, view.markedTextRange == nil, range.length == 0,
              range.location > 0, range.location <= view.textStorage.length else { return false }
        let string = view.textStorage.string as NSString
        var start = 0
        var end = 0
        string.getParagraphStart(&start, end: nil, contentsEnd: &end, for: range)
        guard end == range.location, start < end else { return false }
        let line = string.substring(with: NSRange(location: start, length: end - start))
        let marker = ListKind.marker(in: line)
        guard marker.kind != .none, marker.number < 999999, !line.contains("\u{fffc}") else { return false }
        if line.utf16.count == marker.length {
            apply(NSAttributedString(string: ""), at: NSRange(location: start, length: marker.length),
                  selection: NSRange(location: start, length: 0))
        } else {
            let value = markerString("\n" + marker.kind.prefix(marker.number + 1), at: start, in: view)
            apply(value, at: range, selection: NSRange(location: range.location + value.length, length: 0))
            view.typingAttributes = value.attributes(at: 0, effectiveRange: nil)
        }
        return true
    }

    func changeCase(upper: Bool) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        let range = view.selectedRange
        guard range.length > 0, NSMaxRange(range) <= view.textStorage.length else { return }
        let original = view.textStorage.attributedSubstring(from: range)
        let converted = NSMutableAttributedString(string: "")
        let locale = Locale(identifier: "de_DE")
        original.enumerateAttributes(in: NSRange(location: 0, length: original.length)) { attributes, run, _ in
            let part = (original.string as NSString).substring(with: run)
            let value = upper ? part.uppercased(with: locale) : part.lowercased(with: locale)
            converted.append(NSAttributedString(string: value, attributes: attributes))
        }
        if !converted.isEqual(to: original) {
            apply(converted, at: range, selection: NSRange(location: range.location, length: converted.length))
        }
    }

    func clearCharacterStyle() {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        let range = view.selectedRange
        func cleared(_ input: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] {
            var result = input
            for key: NSAttributedString.Key in [.backgroundColor, .underlineStyle, .strikethroughStyle,
                                                 .underlineColor, .strikethroughColor, .baselineOffset, .kern] {
                result.removeValue(forKey: key)
            }
            result[.font] = UIFont.systemFont(ofSize: 17)
            result[.foregroundColor] = UIColor.black
            return result
        }
        if range.length == 0 {
            view.typingAttributes = cleared(view.typingAttributes)
            refresh()
            return
        }
        let original = view.textStorage.attributedSubstring(from: range)
        let result = NSMutableAttributedString(attributedString: original)
        original.enumerateAttributes(in: NSRange(location: 0, length: original.length)) { attributes, run, _ in
            if attributes[.attachment] == nil { result.setAttributes(cleared(attributes), range: run) }
        }
        if !result.isEqual(to: original) { apply(result, at: range, selection: range) }
    }
}
