import SwiftUI

struct TextPreset: Codable, Identifiable {
    let name: String
    var size: Int
    var bold: Bool = false
    var italic: Bool = false
    var hex = "000000"
    var spacing = 6
    var heading: Int?
    var family: String?
    var id: String { name }

    static var styles: [TextPreset] {
        let titles = (1...9).map { depth in
            TextPreset(name: String(localized: "Heading") + " \(depth)", size: [24,19,18,17,16,15,14,13,12][depth-1],
                       bold: true, hex: depth < 3 ? "164678" : "156082", spacing: 10, heading: depth)
        }
        return [TextPreset(name: String(localized: "Body text"), size: 17),
                TextPreset(name: String(localized: "No spacing"), size: 17, spacing: 0),
                TextPreset(name: String(localized: "Title"), size: 30, bold: true, spacing: 16),
                TextPreset(name: String(localized: "Subtitle"), size: 16, hex: "526779")] + titles +
               [TextPreset(name: String(localized: "Quotation"), size: 16, italic: true, hex: "44546A", spacing: 12),
                TextPreset(name: String(localized: "Emphasis"), size: 17, bold: true, italic: true, hex: "156082"),
                TextPreset(name: String(localized: "Caption"), size: 12, hex: "44546A", spacing: 4)]
    }

    var font: UIFont {
        var traits = UIFontDescriptor.SymbolicTraits()
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        let base = family.map { UIFontDescriptor(fontAttributes: [.family: $0]) } ?? UIFont.systemFont(ofSize: 17).fontDescriptor
        return UIFont(descriptor: base.withSymbolicTraits(traits) ?? base, size: CGFloat(max(8, min(96, size))))
    }
}

extension EditingControls {
    func applyPreset(_ style: TextPreset) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        let sel = view.selectedRange
        let range = (view.textStorage.string as NSString).paragraphRange(for: sel)
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = CGFloat(style.spacing)
        let attrs: [NSAttributedString.Key:Any] = [.font: style.font, .foregroundColor: Ink.ui(style.hex),
            .paragraphStyle: paragraph, .wcHeading: Data([UInt8(style.heading ?? 0)])]
        if range.length == 0 { view.typingAttributes.merge(attrs) { _, rhs in rhs }; refresh(); return }
        let result = NSMutableAttributedString(attributedString: view.textStorage.attributedSubstring(from: range))
        let all = NSRange(location: 0, length: result.length)
        result.addAttributes(attrs, range: all)
        apply(result, at: range, selection: sel)
    }

    func breakAtCaret() {
        guard let view, paged, view.isEditable, view.markedTextRange == nil, pageCount < 1000 else { return }
        let point = NSRange(location: view.selectedRange.location, length: 0)
        let split = NSAttributedString(string: PageBreak.separator, attributes: [.font: UIFont.systemFont(ofSize: 17)])
        apply(split, at: point, selection: NSRange(location: point.location + 1, length: 0))
        view.layoutIfNeeded()
        view.scrollRangeToVisible(view.selectedRange)
    }

    // Only the generated region is replaced. Count pages again with the index
    // inserted so that a multi-page contents list does not offset its own numbers.
    @discardableResult
    func makeContents() -> Bool {
        guard let view, view.isEditable, view.markedTextRange == nil, paged else { return false }
        let source = view.textStorage
        var region = NSRange(location: view.selectedRange.location, length: 0)
        source.enumerateAttribute(.wcIndex, in: NSRange(location: 0, length: source.length)) { value, run, stop in
            if value != nil { region = run; stop.pointee = true }
        }
        let test = PaperTextView.make()
        test.frame = CGRect(x: 0, y: 0, width: 720, height: 720)
        test.configure(layout)
        test.attributedText = source
        var length = region.length
        let contents = NSMutableAttributedString(string: "")
        for _ in 0..<4 {
            test.invalidatePages()
            test.layoutIfNeeded()
            let headings = NavigationIndex(view: test, paper: layout).headings
            guard !headings.isEmpty else { return false }
            let candidate = NSMutableAttributedString(string: String(localized: "Table of contents") + "\n",
                 attributes: [.font: UIFont.boldSystemFont(ofSize: 21), .foregroundColor: Ink.ui("164678")])
            for entry in headings {
                let p = NSMutableParagraphStyle()
                p.firstLineHeadIndent = CGFloat(entry.level) * 12
                p.tabStops = [NSTextTab(textAlignment: .right, location: layout.bodySize.width - 6, options: [:])]
                p.paragraphSpacing = 4
                let physical = entry.page ?? 1
                let from = min(1000, max(1, layout.numberFrom ?? 1))
                let display = physical >= from ? physical - from + min(9999, max(1, layout.numberStart ?? 1)) : physical
                let value = entry.title.replacingOccurrences(of: "\t", with: " ") + "\t" + String(display) + "\n"
                candidate.append(NSAttributedString(string: value, attributes: [.font: UIFont.systemFont(ofSize: 14), .paragraphStyle: p]))
            }
            candidate.addAttribute(.wcIndex, value: Data([1]), range: NSRange(location: 0, length: candidate.length))
            if candidate.string == contents.string { break }
            contents.setAttributedString(candidate)
            test.textStorage.replaceCharacters(in: NSRange(location: region.location, length: length), with: contents)
            length = contents.length
        }
        apply(contents, at: region, selection: NSRange(location: region.location + contents.length, length: 0))
        var attrs = view.typingAttributes
        attrs.removeValue(forKey: .wcIndex)
        view.typingAttributes = attrs
        return true
    }
}

struct FormatGallery: View {
    let controls: EditingControls
    @Environment(\.dismiss) private var dismiss
    @AppStorage("wordcraft.customStyles") private var data = Data()
    @State private var name = ""
    var custom: [TextPreset] { (try? JSONDecoder().decode([TextPreset].self, from: data)) ?? [] }

    @ViewBuilder private func previews(_ styles: [TextPreset]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 146))], spacing: 10) {
            ForEach(styles) { item in
                Button {
                    controls.applyPreset(item)
                    dismiss()
                } label: {
                    VStack(alignment: .leading) {
                        Text(verbatim: "AaBb 12").font(Font(item.font)).foregroundStyle(Color(uiColor: Ink.ui(item.hex)))
                            .lineLimit(1).minimumScaleFactor(0.35).frame(height: 44)
                        Text(verbatim: item.name).font(.caption).foregroundStyle(Color(uiColor: .darkGray))
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        .background(.white, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.gray.opacity(0.35)))
                }.buttonStyle(.plain)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Save current formatting") {
                    HStack {
                        TextField("Style name", text: $name)
                        Button("Save") {
                            guard let view = controls.view else { return }
                            let at = view.selectedRange.location
                            let attrs = at < view.textStorage.length ? view.textStorage.attributes(at: at, effectiveRange: nil) : view.typingAttributes
                            let font = attrs[.font] as? UIFont ?? UIFont.systemFont(ofSize: 17)
                            let traits = font.fontDescriptor.symbolicTraits
                            let style = TextPreset(name: name, size: Int(font.pointSize.rounded()), bold: traits.contains(.traitBold),
                                italic: traits.contains(.traitItalic), hex: Ink.hex(attrs[.foregroundColor] as? UIColor ?? .black),
                                spacing: Int((attrs[.paragraphStyle] as? NSParagraphStyle)?.paragraphSpacing ?? 0), family: font.familyName)
                            if let encoded = try? JSONEncoder().encode([style] + custom.filter { $0.name != name }) { data = encoded }
                            name = ""
                        }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                if !custom.isEmpty {
                    Section("My styles") {
                        previews(custom)
                        Menu("Delete style") {
                            ForEach(custom) { item in
                                Button(item.name, role: .destructive) {
                                    if let saved = try? JSONEncoder().encode(custom.filter { $0.id != item.id }) { data = saved }
                                }
                            }
                        }
                    }
                }
                Section("Styles") { previews(TextPreset.styles) }
            }
            .navigationTitle("Style gallery").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct ParagraphOptions: View {
    let controls: EditingControls
    @Environment(\.dismiss) private var dismiss
    @State private var left = 0
    @State private var right = 0
    @State private var first = 0
    @State private var before = 0
    @State private var after = 0
    @State private var spacing = 100
    @State private var hyphenate = false
    private let unit: CGFloat = 72 / 25.4
    private func distance(_ title: LocalizedStringKey, _ binding: Binding<Int>, min low: Int = 0) -> some View {
        Stepper(value: binding, in: low...80) {
            HStack {
                Text(title)
                Spacer()
                Text(verbatim: String(format: "%.1f cm", locale: Locale(identifier: "de_DE"), Double(binding.wrappedValue)/10))
                    .monospacedDigit()
            }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Indentation") {
                    distance("Left indent", $left)
                    distance("Right indent", $right)
                    distance("First line", $first, min: -left)
                    Text("Negative values create a hanging indent.")
                }
                Section("Spacing") {
                    Stepper(value: $before, in: 0...120) { Text("Space before paragraph"); Text(verbatim: "\(before) pt") }
                    Stepper(value: $after, in: 0...120) { Text("Space after paragraph"); Text(verbatim: "\(after) pt") }
                    Stepper(value: $spacing, in: 80...300, step: 5) { Text("Line spacing"); Text(verbatim: "\(spacing) %") }
                    Toggle("Hyphenation", isOn: $hyphenate)
                }
                if tooWide { Text("Reduce the indentation for this paper size.").foregroundStyle(.red) }
            }
            .navigationTitle("Paragraph").navigationBarTitleDisplayMode(.inline)
            .onChange(of: left) { _, value in first = max(-value, first) }
            .onAppear {
                guard let view = controls.view else { return }
                let pos = view.selectedRange.location
                let attrs = pos < view.textStorage.length ? view.textStorage.attributes(at: pos, effectiveRange: nil) : view.typingAttributes
                guard let p = attrs[.paragraphStyle] as? NSParagraphStyle else { return }
                left = max(0, min(80, Int((p.headIndent / unit).rounded())))
                right = max(0, min(80, Int((-p.tailIndent / unit).rounded())))
                first = max(-left, min(80, Int(((p.firstLineHeadIndent - p.headIndent) / unit).rounded())))
                before = Int(p.paragraphSpacingBefore)
                after = Int(p.paragraphSpacing)
                spacing = p.lineHeightMultiple == 0 ? 100 : Int(p.lineHeightMultiple * 100)
                hyphenate = p.hyphenationFactor > 0
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        controls.paragraph { p in
                            p.headIndent = CGFloat(left) * unit
                            p.tailIndent = -CGFloat(right) * unit
                            p.firstLineHeadIndent = CGFloat(left + first) * unit
                            p.paragraphSpacingBefore = CGFloat(before)
                            p.paragraphSpacing = CGFloat(after)
                            p.lineHeightMultiple = CGFloat(spacing) / 100
                            p.hyphenationFactor = hyphenate ? 1 : 0
                        }
                        dismiss()
                    }.disabled(tooWide)
                }
            }
        }
    }

    private var tooWide: Bool {
        CGFloat(left + right + max(0, first)) * unit > controls.layout.bodySize.width - 54
    }
}
