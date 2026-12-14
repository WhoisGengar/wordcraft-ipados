import SwiftUI
import UIKit

extension NSAttributedString.Key {
    static let wcMarker = NSAttributedString.Key("wc5.marker")
    static let wcHeading = NSAttributedString.Key("wc5.heading")
    static let wcFrame = NSAttributedString.Key("wc5.frame")
    static let wcIndex = NSAttributedString.Key("wc5.index")
}

// Values, not file-system references, are part of the working document.
// Visible markers stay readable even without WordCraft metadata.
struct FormatRun: Codable {
    static let keys: [NSAttributedString.Key] = [.wcMarker, .wcHeading, .wcFrame, .wcIndex, PaperNote.key]
    var kind: Int
    var start: Int
    var count: Int
    var bytes: Data

    static func extract(_ text: NSMutableAttributedString) throws -> [FormatRun] {
        let range = NSRange(location: 0, length: text.length)
        var runs: [FormatRun] = []
        for (i,key) in keys.enumerated() {
            text.enumerateAttribute(key, in: range) { value, run, stop in
                guard let data = value as? Data else { return }
                runs.append(FormatRun(kind: i, start: run.location, count: run.length, bytes: data))
                if runs.count > 50000 { stop.pointee = true }
            }
            guard runs.count <= 50000 else { throw ArchiveError.size }
            text.removeAttribute(key, range: range)
        }
        return runs
    }

    func restore(_ text: NSMutableAttributedString) {
        guard Self.keys.indices.contains(kind), start >= 0, start < text.length,
              count > 0, count <= text.length - start, bytes.count <= 2048 else { return }
        text.addAttribute(Self.keys[kind], value: bytes, range: NSRange(location: start, length: count))
    }
}

struct ListPattern: Codable, Equatable, Hashable {
    enum Form: String, Codable { case decimal, upper, lower, roman, smallRoman, padded, bullet, outline }
    var form: Form
    var before = ""
    var after = "."
    var glyph = ""
    var color: String?
    var size: Int?
    var parents: [Int] = []

    static let formats = [ListPattern(form: .decimal), ListPattern(form: .decimal, after: ")"),
                          ListPattern(form: .upper), ListPattern(form: .lower, after: ")"),
                          ListPattern(form: .roman), ListPattern(form: .smallRoman),
                          ListPattern(form: .padded), ListPattern(form: .lower)]
    static let symbols = ["•","◦","▪","▫","●","○","◆","◇","–","→","➤","✓","☐","☑","★","✦"]
    var valid: Bool {
        parents.count < 9 && parents.allSatisfy { (1...999999).contains($0) } &&
        [before, after, glyph].allSatisfy { $0.utf16.count <= 32 && !$0.contains(where: { $0.isNewline || $0 == "\t" || $0 == "\u{fffc}" }) }
        && (form != .bullet || !glyph.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    func prefix(_ ordinal: Int) -> String {
        if form == .bullet { return glyph + " " }
        let n = min(999999, max(1, ordinal))
        var value = String(n)
        switch form {
        case .upper, .lower:
            let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
            var k = n
            value = ""
            while k > 0 { k -= 1; value.insert(letters[k % 26], at: value.startIndex); k /= 26 }
            if form == .lower { value = value.lowercased() }
        case .roman, .smallRoman:
            if n < 4000 {
                var k = n
                value = ""
                for (unit, digits) in [(1000,"M"),(900,"CM"),(500,"D"),(400,"CD"),(100,"C"),(90,"XC"),
                                       (50,"L"),(40,"XL"),(10,"X"),(9,"IX"),(5,"V"),(4,"IV"),(1,"I")] {
                    while k >= unit { value += digits; k -= unit }
                }
                if form == .smallRoman { value = value.lowercased() }
            }
        case .padded: value = String(format: "%02d", n)
        case .outline: value = (parents + [n]).map(String.init).joined(separator: ".")
        default: break
        }
        return before + value + after + "\t"
    }
}

struct ListStamp: Codable {
    var pattern: ListPattern
    var number: Int

    static func read(_ text: NSAttributedString, at start: Int) -> Self? {
        guard start >= 0, start < text.length, let data = text.attribute(.wcMarker, at: start, effectiveRange: nil) as? Data,
              let mark = try? JSONDecoder().decode(Self.self, from: data), mark.pattern.valid,
              (1...999999).contains(mark.number) else { return nil }
        let value = mark.pattern.prefix(mark.number)
        guard value.utf16.count <= text.length - start,
              (text.string as NSString).substring(with: NSRange(location: start, length: value.utf16.count)) == value else { return nil }
        return mark
    }

    func marker(attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        var attrs = attributes.filter { [.font, .foregroundColor, .paragraphStyle, .wcHeading, .wcFrame].contains($0.key) }
        if let code = pattern.color { attrs[.foregroundColor] = Ink.ui(code) }
        if let size = pattern.size { attrs[.font] = UIFont.systemFont(ofSize: CGFloat(max(8, min(72, size)))) }
        attrs[.wcMarker] = try? JSONEncoder().encode(self)
        return NSAttributedString(string: pattern.prefix(number), attributes: attrs)
    }
}

extension EditingControls {
    func documentPatterns() -> [ListPattern] {
        guard let text = view?.textStorage else { return [] }
        var result: [ListPattern] = []
        text.enumerateAttribute(.wcMarker, in: NSRange(location: 0, length: text.length)) { value, run, stop in
            if value != nil, let mark = ListStamp.read(text, at: run.location), !result.contains(mark.pattern) {
                result.append(mark.pattern)
                if result.count >= 24 { stop.pointee = true }
            }
        }
        return result
    }

    func lastMarker() -> ListStamp? {
        guard let view else { return nil }
        let text = view.textStorage
        let string = text.string as NSString
        var position = string.paragraphRange(for: view.selectedRange).location
        while position > 0 {
            position = string.paragraphRange(for: NSRange(location: position - 1, length: 1)).location
            if let mark = ListStamp.read(text, at: position), mark.pattern.form != .bullet { return mark }
            let old = ListKind.marker(in: string.substring(with: NSRange(location: position, length: min(10, text.length - position))))
            if old.kind == .number { return ListStamp(pattern: ListPattern(form: .decimal), number: old.number) }
        }
        return nil
    }

    func formatList(_ pattern: ListPattern?, start: Int = 1, byHeading: Bool = false) {
        guard let view, view.isEditable, view.markedTextRange == nil, pattern?.valid != false else { return }
        let storage = view.textStorage
        let raw = storage.string as NSString
        let selection = view.selectedRange
        let range = byHeading ? NSRange(location: 0, length: raw.length) : raw.paragraphRange(for: selection)
        var headings: [Int: Int] = [:]
        if byHeading {
            for entry in NavigationIndex(view: view, paper: nil).headings {
                headings[raw.paragraphRange(for: entry.range).location] = entry.level
            }
        }
        var counts = Array(repeating: 0, count: 9)
        counts[0] = max(0, min(999998, start - 1))
        var index = range.location
        var ordinal = start
        let result = NSMutableAttributedString(string: "")
        var caret = selection.location
        var changed = false
        repeat {
            var end = index, bodyEnd = index
            raw.getParagraphStart(nil, end: &end, contentsEnd: &bodyEnd, for: NSRange(location: index, length: 0))
            let line = raw.substring(with: NSRange(location: index, length: bodyEnd - index))
            let current = ListStamp.read(storage, at: index)
            let length = current.map { $0.pattern.prefix($0.number).utf16.count } ?? ListKind.marker(in: line).length
            var take = index
            if (!line.isEmpty || selection.length == 0) && !line.contains("\u{fffc}") && (!byHeading || headings[index] != nil) {
                var mark = NSAttributedString(string: "")
                if var config = pattern {
                    if byHeading, let depth = headings[index] {
                        counts[depth] += 1
                        for i in (depth+1)..<9 { counts[i] = 0 }
                        config.parents = counts.prefix(depth).map { max(1, $0) }
                        ordinal = counts[depth]
                    }
                    let offset = index + length
                    let attrs = offset < storage.length ? storage.attributes(at: offset, effectiveRange: nil) : view.typingAttributes
                    mark = ListStamp(pattern: config, number: min(999999, max(1, ordinal))).marker(attributes: attrs)
                    ordinal += 1
                }
                take += length
                changed = changed || length > 0 || mark.length > 0
                result.append(mark)
                if index <= selection.location && selection.location <= bodyEnd {
                    caret = range.location + result.length + max(0, selection.location - take)
                }
            }
            if take < end { result.append(storage.attributedSubstring(from: NSRange(location: take, length: end - take))) }
            guard end > index else { break }
            index = end
        } while index < NSMaxRange(range)
        guard changed else { return }
        let next = selection.length == 0 || byHeading ? NSRange(location: min(caret, range.location + result.length), length: 0)
                   : NSRange(location: range.location, length: result.length)
        let attrs = view.typingAttributes
        apply(result, at: range, selection: next)
        if next.length == 0 { view.typingAttributes = attrs.filter { $0.key != .wcMarker } }
    }

    func repeatMarker(_ mark: ListStamp, at start: Int, end: Int) -> Bool {
        guard let view, mark.number < 999999 else { return false }
        let text = view.textStorage
        let length = mark.pattern.prefix(mark.number).utf16.count
        if start + length == end {
            apply(NSAttributedString(string: ""), at: NSRange(location: start, length: length), selection: NSRange(location: start, length: 0))
        } else {
            let attrs = text.attributes(at: end - 1, effectiveRange: nil).filter { [.font, .foregroundColor, .paragraphStyle].contains($0.key) }
            let value = NSMutableAttributedString(string: "\n", attributes: attrs)
            value.append(ListStamp(pattern: mark.pattern, number: mark.number + 1).marker(attributes: attrs))
            apply(value, at: NSRange(location: end, length: 0), selection: NSRange(location: end + value.length, length: 0))
            view.typingAttributes = attrs
        }
        return true
    }
}

struct ListLibrary: View {
    let controls: EditingControls
    @State var tab: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @AppStorage("wordcraft.lists.recent") private var saved = Data()
    @State private var document: [ListPattern] = []
    @State private var previous: ListStamp?
    @State private var current: ListStamp?
    @State private var start = 1
    @State private var level = 1
    @State private var custom = "✧"
    @State private var prefix = ""
    @State private var suffix = "."
    @State private var symbolColor = Color.black
    @State private var size = 17
    @State private var tint = false

    private var recent: [ListPattern] {
        (try? JSONDecoder().decode([ListPattern].self, from: saved)) ?? []
    }

    private func use(_ pattern: ListPattern?, from n: Int? = nil, headings: Bool = false) {
        var choice = pattern
        if var item = choice {
            if tint { item.size = size; item.color = Ink.hex(UIColor(symbolColor)) }
            guard item.valid else { return }
            choice = item
            let history = [item] + Array(recent.filter { $0 != item }.prefix(11))
            if let data = try? JSONEncoder().encode(history) { saved = data }
        }
        controls.formatList(choice, start: min(999999, max(1, n ?? start)), byHeading: headings)
        dismiss()
    }

    private func grid(_ choices: [ListPattern]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: horizontalSize == .compact ? 2 : 4)
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(choices, id: \.self) { pattern in
                Button { use(pattern) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(0..<3) { n in
                            HStack {
                                Text(verbatim: pattern.prefix(min(999999, start) + n).trimmingCharacters(in: .whitespaces))
                                    .font(.body.bold()).foregroundStyle(Color.accentColor)
                                Capsule().fill(.secondary.opacity(0.35)).frame(height: 3)
                            }
                        }
                    }.padding(12).frame(maxWidth: .infinity)
                        .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain)
            }
        }
    }

    var outline: ListPattern {
        let path = (previous?.pattern.parents ?? []) + [previous?.number ?? 1]
        let parents = Array((path + Array(repeating: 1, count: 8)).prefix(level - 1))
        return ListPattern(form: .outline, before: prefix, after: suffix, parents: parents)
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Lists", selection: $tab) {
                    Text("Bullets").tag(0)
                    Text("Numbering").tag(1)
                    Text("Multilevel").tag(2)
                }.pickerStyle(.segmented)
                if tab == 0 {
                    Section("Bullet library") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 56))]) {
                            ForEach(ListPattern.symbols, id: \.self) { symbol in
                                Button { use(ListPattern(form: .bullet, glyph: symbol)) } label: {
                                    Text(verbatim: symbol).font(.title).frame(maxWidth: .infinity, minHeight: 48)
                                        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                                }.buttonStyle(.plain)
                            }
                        }
                        HStack {
                            TextField("Custom bullet", text: $custom)
                            let item = ListPattern(form: .bullet, glyph: custom)
                            Button("Apply") { use(item) }.disabled(!item.valid)
                        }
                    }
                } else {
                    Section {
                        Stepper(value: $start, in: 1...9999) {
                            HStack { Text("Start at"); TextField("Number", value: $start, format: .number.grouping(.never))
                                .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 80) }
                        }
                        if let previous {
                            Button("Continue numbering") { use(previous.pattern, from: previous.number + 1) }
                        }
                        Button("Restart numbering") { use(current?.pattern ?? ListPattern(form: .decimal), from: 1) }
                    }
                    if tab == 1 {
                        Section("Numbering library") { grid(ListPattern.formats) }
                    }
                    Section("Custom format") {
                        HStack {
                            TextField("Prefix", text: $prefix)
                            Text(verbatim: "1")
                            TextField("Suffix", text: $suffix)
                        }.textFieldStyle(.roundedBorder)
                        if tab == 2 {
                            Stepper(value: $level, in: 1...9) { Text("Level"); Text(verbatim: String(level)) }
                            Button("Number headings in this document") { use(ListPattern(form: .outline), headings: true) }
                        }
                        let item = tab == 2 ? outline : ListPattern(form: .decimal, before: prefix, after: suffix)
                        Button { use(item) } label: {
                            HStack { Text("Apply"); Spacer(); Text(verbatim: item.prefix(start)) }
                        }.disabled(!item.valid)
                    }
                }
                Section {
                    Toggle("Custom marker appearance", isOn: $tint)
                    if tint {
                        SwatchButton(title: "Marker color", code: Ink.hex(UIColor(symbolColor))) { symbolColor = Color(uiColor: Ink.ui($0)) }
                        Stepper(value: $size, in: 8...72) { Text("Marker size"); Text(verbatim: "\(size) pt") }
                    }
                }
                if !document.isEmpty { Section("Document formats") { grid(document) } }
                if !recent.isEmpty { Section("Recent formats") { grid(recent) } }
                Section {
                    Button("Remove list markers") { use(nil) }
                } footer: { Text("Markers are editable text. Press Return twice to finish.") }
            }
            .navigationTitle("List library").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
            .onAppear {
                document = controls.documentPatterns()
                previous = controls.lastMarker()
                if let view = controls.view {
                    let pos = (view.textStorage.string as NSString).paragraphRange(for: view.selectedRange).location
                    current = ListStamp.read(view.textStorage, at: pos)
                    level = (current?.pattern.parents.count ?? 0) + 1
                }
            }
        }
    }
}
