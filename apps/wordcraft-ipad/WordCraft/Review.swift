import UIKit

extension NSAttributedString.Key {
    static let reviewNote = NSAttributedString.Key("com.whoisgengar.wordcraft.review")
}

struct ReviewNote: Codable, Equatable {
    var token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    var body: String
    var author = "WordCraft"
    var resolved = false
    var location: Int?
    var quote: String?

    func attribute() throws -> Data {
        var copy = self
        copy.location = nil
        copy.quote = nil
        return try JSONEncoder().encode(copy)
    }
}

struct Annotation: Identifiable {
    let range: NSRange
    let quote: String
    let note: ReviewNote
    var id: Int { range.location }

    static func all(in text: NSAttributedString) -> [Annotation] {
        var result: [Annotation] = []
        let string = text.string as NSString
        text.enumerateAttribute(.reviewNote, in: NSRange(location: 0, length: text.length)) { value, run, _ in
            guard let data = value as? Data,
                  let note = try? JSONDecoder().decode(ReviewNote.self, from: data) else { return }
            result.append(Annotation(range: run, quote: string.substring(with: run), note: note))
        }
        return result
    }

    // Work files use UTF-16 offsets after attachment restoration. Conversion uses
    // transient boundary markers since DOCX can normalize paragraph separators.
    static func restore(_ notes: [ReviewNote], to text: NSMutableAttributedString) throws {
        guard notes.count <= 1024 else { throw ArchiveError.comment }
        var previousEnd = 0
        for note in notes {
            let string = text.string as NSString
            let range: NSRange
            if let location = note.location, let quote = note.quote {
                guard location >= previousEnd, location <= text.length,
                      quote.utf16.count <= text.length - location else { throw ArchiveError.comment }
                range = NSRange(location: location, length: quote.utf16.count)
                guard string.substring(with: range) == quote else { throw ArchiveError.comment }
            } else {
                guard !note.token.isEmpty, note.token.count <= 80 else { throw ArchiveError.comment }
                let start = string.range(of: note.token + "S", options: .literal,
                                         range: NSRange(location: previousEnd, length: text.length - previousEnd))
                guard start.location != NSNotFound else { throw ArchiveError.comment }
                let search = NSRange(location: NSMaxRange(start), length: text.length - NSMaxRange(start))
                let end = string.range(of: note.token + "E", options: .literal, range: search)
                guard end.location != NSNotFound else { throw ArchiveError.comment }
                range = NSRange(location: start.location, length: end.location - NSMaxRange(start))
                text.deleteCharacters(in: end)
                text.deleteCharacters(in: start)
            }
            guard range.length > 0 else { throw ArchiveError.comment }
            text.addAttribute(.reviewNote, value: try note.attribute(), range: range)
            previousEnd = NSMaxRange(range)
        }
    }
}

// Draw only in the editor. Printing and PDF use a separate layout manager,
// and the user's own background colours stay in the document unchanged.
final class ReviewLayoutManager: PaperLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard glyphsToShow.length > 0, let storage = textStorage, let container = textContainers.first,
              let context = UIGraphicsGetCurrentContext() else { return }
        let visible = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        context.saveGState()
        defer { context.restoreGState() }
        context.setFillColor(red: 0.3, green: 0.64, blue: 1, alpha: 0.26)
        storage.enumerateAttribute(.reviewNote, in: visible) { value, run, _ in
            guard let data = value as? Data,
                  let note = try? JSONDecoder().decode(ReviewNote.self, from: data), !note.resolved else { return }
            let glyphs = self.glyphRange(forCharacterRange: run, actualCharacterRange: nil)
            self.enumerateEnclosingRects(forGlyphRange: glyphs,
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { rect, _ in
                context.fill(rect.offsetBy(dx: origin.x, dy: origin.y))
            }
        }
    }
}

enum EditorPanel: String, Identifiable {
    case spelling, comments, compose, info, pencilChecklist, desktopChecklist, openingChecklist, colorsChecklist, checklist, previousChecklist, writingChecklist, tourChecklist, gestureChecklist, studioChecklist, notes, presets, paragraph, borders, bullets, numbers, outline, templates, navigation, pages
    var id: String { rawValue }
}

extension EditingControls {
    func refreshNotes() {
        guard let view else { return }
        let notes = Annotation.all(in: view.textStorage)
        if noteCount > 0 || !notes.isEmpty {
            view.layoutManager.invalidateDisplay(forCharacterRange: NSRange(location: 0, length: view.textStorage.length))
        }
        if noteCount != notes.count { noteCount = notes.count }
    }

    func show(_ range: NSRange) {
        guard let view, NSMaxRange(range) <= view.textStorage.length else { return }
        view.selectedRange = range
        view.scrollRangeToVisible(range)
    }

    @discardableResult
    func annotate(_ range: NSRange, quote: String, note: ReviewNote?) -> Bool {
        guard let view, view.isEditable, view.markedTextRange == nil, range.length > 0,
              range.location >= 0, NSMaxRange(range) <= view.textStorage.length,
              (view.textStorage.string as NSString).substring(with: range) == quote else { return false }
        let part = NSMutableAttributedString(attributedString: view.textStorage.attributedSubstring(from: range))
        let all = Annotation.all(in: view.textStorage)
        let existing = all.first { NSIntersectionRange($0.range, range).length > 0 }
        if let existing, existing.range != range { return false }
        if let note {
            guard existing != nil || all.count < 1024, !note.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !quote.contains("\u{fffc}"), !quote.contains(where: { $0.isNewline }),
                  let data = try? note.attribute() else { return false }
            part.addAttribute(.reviewNote, value: data, range: NSRange(location: 0, length: part.length))
        } else {
            part.removeAttribute(.reviewNote, range: NSRange(location: 0, length: part.length))
        }
        apply(part, at: range, selection: range)
        return true
    }

    @discardableResult
    func correct(_ word: SpellingIssue, to replacement: String) -> Bool {
        guard let view, view.isEditable, view.markedTextRange == nil, !replacement.isEmpty,
              word.range.length > 0, NSMaxRange(word.range) <= view.textStorage.length,
              (view.textStorage.string as NSString).substring(with: word.range) == word.word else { return false }
        let formatted = NSMutableAttributedString(attributedString: view.textStorage.attributedSubstring(from: word.range))
        // Preserve individual runs outside the changed letters.
        let old = Array(word.word)
        let new = Array(replacement)
        let first = zip(old, new).prefix { $0.0 == $0.1 }.count
        let last = zip(old.dropFirst(first).reversed(), new.dropFirst(first).reversed()).prefix { $0.0 == $0.1 }.count
        let prefix = String(old.prefix(first)).utf16.count
        let suffix = String(old.suffix(last)).utf16.count
        formatted.replaceCharacters(in: NSRange(location: prefix, length: formatted.length - prefix - suffix),
                                    with: String(new.dropFirst(first).dropLast(last)))
        apply(formatted, at: word.range, selection: NSRange(location: word.range.location, length: formatted.length))
        return true
    }
}

struct SpellingIssue {
    let word: String
    let range: NSRange
    let suggestions: [String]
}

@MainActor
final class GermanSpelling {
    private let checker = UITextChecker()
    private let language = UITextChecker.availableLanguages.first { $0 == "de_DE" || $0 == "de-DE" }
        ?? UITextChecker.availableLanguages.first { $0.hasPrefix("de") }

    var available: Bool { language != nil }

    func next(in text: String, from offset: Int) -> SpellingIssue? {
        let ns = text as NSString
        guard let language, offset >= 0, offset < ns.length else { return nil }
        let found = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: ns.length),
                                                startingAt: offset, wrap: false, language: language)
        guard found.location != NSNotFound, found.length > 0, NSMaxRange(found) <= ns.length else { return nil }
        let guesses = checker.guesses(forWordRange: found, in: text, language: language) ?? []
        return SpellingIssue(word: ns.substring(with: found), range: found, suggestions: Array(guesses.prefix(6)))
    }
}
