import SwiftUI

struct PaperNote: Codable {
    static let key = NSAttributedString.Key("wc5.footnote")
    let number: Int
    var body: String
    var line: String { "[\(number)] \(body)" }

    static func entries(_ text: NSAttributedString) -> [(NSRange, PaperNote)] {
        var result: [(NSRange, PaperNote)] = []
        text.enumerateAttribute(key, in: NSRange(location: 0, length: text.length)) { value, run, _ in
            guard let data = value as? Data, let item = try? JSONDecoder().decode(Self.self, from: data),
                  (1...999999).contains(item.number), item.body.utf16.count <= 320 else { return }
            result.append((run, item))
        }
        return result
    }

    static func appendix(_ text: NSAttributedString) -> String {
        let lines = entries(text).map { $0.1.line }
        return lines.isEmpty ? "" : "\n\n" + String(localized: "Footnotes") + "\n" + lines.joined(separator: "\n")
    }
}

extension PaperContainer {
    func prepareAnnotations() {
        guard let storage = layoutManager?.textStorage, let paper else { return }
        anchors = PaperNote.entries(storage)
        let reserve = anchors.isEmpty ? 0 : min(96, paper.bodySize.height * 0.22)
        if reserve != noteArea {
            noteArea = reserve
            layoutManager?.textContainerChangedGeometry(self)
        }
    }

    func marginalia() -> [Int: [(NSAttributedString, CGRect)]] {
        var result: [Int: [(NSAttributedString, CGRect)]] = [:]
        guard let manager = layoutManager, let paper else { return result }
        var groups: [Int: [String]] = [:]
        for (range, note) in anchors {
            let g = manager.glyphIndexForCharacter(at: range.location)
            let y = manager.lineFragmentRect(forGlyphAt: g, effectiveRange: nil).minY
            groups[paper.pageIndex(at: y), default: []].append(note.line)
        }
        noteOverflow = false
        for (page, lines) in groups {
            let value = NSAttributedString(string: lines.joined(separator: "\n"),
                attributes: [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.darkGray])
            let rect = CGRect(x: paper.margin, y: paper.bounds.height - paper.margin - noteArea + 6,
                              width: paper.bodySize.width, height: noteArea - 6)
            let height = value.boundingRect(with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                                            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
            if height > rect.height { noteOverflow = true }
            result[page, default: []].append((value,rect))
        }
        if paper.lineNumbers == true {
            var n = 0
            manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: self)) { rect, _, _, _, _ in
                n += 1
                let page = paper.pageIndex(at: rect.minY)
                let value = NSAttributedString(string: String(n), attributes: [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: 8, weight: .regular), .foregroundColor: UIColor.darkGray])
                let frame = CGRect(x: max(1, paper.margin - 27), y: rect.minY - CGFloat(page) * paper.pitch + paper.margin + 2,
                                   width: 26, height: 12)
                result[page, default: []].append((value, frame))
            }
        }
        return result
    }
}

extension EditingControls {
    func addNote(_ body: String, endnote: Bool) {
        guard let view, view.isEditable, view.markedTextRange == nil, !body.isEmpty, body.utf16.count <= 320 else { return }
        let text = view.textStorage
        let previous = PaperNote.entries(text).map { $0.1.number }.max() ?? 0
        let n = previous + 1
        let point = NSMaxRange(view.selectedRange)
        let id = endnote ? "E" + String((text.string.components(separatedBy: "[E").count + 1) / 2) : String(n)
        let marker = NSMutableAttributedString(string: "[\(id)]", attributes: [.font: UIFont.systemFont(ofSize: 10),
                                              .baselineOffset: 5, .foregroundColor: Ink.ui("164678")])
        if endnote {
            let range = NSRange(location: point, length: text.length - point)
            let after = marker.length
            marker.append(text.attributedSubstring(from: range))
            marker.append(NSAttributedString(string: "\n\n[\(id)] " + body, attributes: [.font: UIFont.systemFont(ofSize: 13)]))
            apply(marker, at: range, selection: NSRange(location: point + after, length: 0))
        } else {
            guard let data = try? JSONEncoder().encode(PaperNote(number: n, body: body)) else { return }
            marker.addAttribute(PaperNote.key, value: data, range: NSRange(location: 0, length: marker.length))
            apply(marker, at: NSRange(location: point, length: 0), selection: NSRange(location: point + marker.length, length: 0))
        }
        view.typingAttributes = [.font: UIFont.systemFont(ofSize: 17), .foregroundColor: UIColor.black]
    }

    // Keep an editable row with independent columns for exchange with DOCX.
    func columnDraft(count: Int) -> Draft? {
        guard let view, (2...3).contains(count) else { return nil }
        let selection = view.selectedRange
        let part = view.textStorage.attributedSubstring(from: selection)
        guard !part.string.contains("\u{fffc}"), !part.string.contains(PageBreak.separator),
              Annotation.all(in: part).isEmpty, PaperNote.entries(part).isEmpty else { return nil }
        var columns = Array(repeating: "", count: count)
        var column = 0, consumed = 0
        let raw = part.string as NSString
        part.string.enumerateSubstrings(in: part.string.startIndex..<part.string.endIndex, options: .byWords) { _, _, range, _ in
            let pos = NSRange(range, in: part.string).location
            if column + 1 < count && pos >= raw.length * (column + 1) / count {
                columns[column] = raw.substring(with: NSRange(location: consumed, length: pos - consumed))
                consumed = pos
                column += 1
            }
        }
        columns[column] = raw.substring(from: consumed)
        var block = DocumentObject(cells: [columns], head: false)
        block.edges = 0
        block.thickness = 0
        block.fills = Dictionary(uniqueKeysWithValues: (0..<count).map { ("0:\($0)", "FFFFFF") })
        guard block.valid else { return nil }
        return Draft(target: nil, model: block)
    }
}

struct NotePanel: View {
    let controls: EditingControls
    @Environment(\.dismiss) private var dismiss
    @State private var bodyText = ""
    @State private var endnote = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Footnotes and endnotes", selection: $endnote) {
                    Text("Footnote").tag(false)
                    Text("Endnote").tag(true)
                }.pickerStyle(.segmented)
                TextField("Note text", text: $bodyText, axis: .vertical).lineLimit(3...8)
                Text(verbatim: "\(bodyText.utf16.count) / 320").foregroundStyle(.secondary)
                Text("Footnotes appear below the page text. Endnotes are appended as editable text. DOCX lists footnotes at the end.")
                if let view = controls.view {
                    let entries = PaperNote.entries(view.textStorage)
                    if !entries.isEmpty {
                        Section("Footnotes") {
                            ForEach(entries.indices, id: \.self) { i in
                                Button {
                                    controls.show(entries[i].0)
                                    dismiss()
                                } label: { Text(verbatim: entries[i].1.line) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Footnotes and endnotes").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Insert") { controls.addNote(bodyText, endnote: endnote); dismiss() }
                        .disabled(bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.utf16.count > 320)
                }
            }
        }
    }
}
