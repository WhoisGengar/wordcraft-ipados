import SwiftUI
import UIKit

struct FrameStyle: Codable, Equatable {
    // top, bottom, left, right, horizontal, vertical, falling, rising
    var edges = 15
    var ink = "164678"
    var weight = 2
    var dash = 0
    var shade: String?

    func line(_ ctx: CGContext, rect: CGRect, flags: Int) {
        let w = CGFloat(max(0, min(8, weight))) / 2
        guard w > 0 else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setStrokeColor(Ink.ui(ink).cgColor)
        ctx.setLineWidth(dash == 3 ? w * 0.6 : w)
        if dash == 1 { ctx.setLineDash(phase: 0, lengths: [5,3]) }
        if dash == 2 { ctx.setLineDash(phase: 0, lengths: [1,2]) }
        for pass in 0..<(dash == 3 ? 2 : 1) {
            let inset = w / 2 + CGFloat(pass) * (w + 1)
            let r = rect.insetBy(dx: inset, dy: inset)
            func segment(_ flag: Int, _ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) {
                if flags & flag == 0 { return }
                ctx.move(to: CGPoint(x: x, y: y))
                ctx.addLine(to: CGPoint(x: a, y: b))
            }
            segment(1, r.minX, r.minY, r.maxX, r.minY)
            segment(2, r.minX, r.maxY, r.maxX, r.maxY)
            segment(4, r.minX, r.minY, r.minX, r.maxY)
            segment(8, r.maxX, r.minY, r.maxX, r.maxY)
            segment(64, r.minX, r.minY, r.maxX, r.maxY)
            segment(128, r.minX, r.maxY, r.maxX, r.minY)
            ctx.strokePath()
        }
    }

    func cell(row: Int, column: Int, lastRow: Bool, lastColumn: Bool) -> Int {
        var flags = edges & 192
        if row == 0 && edges & 1 != 0 { flags |= 1 }
        if edges & (lastRow ? 2 : 16) != 0 { flags |= 2 }
        if column == 0 && edges & 4 != 0 { flags |= 4 }
        if edges & (lastColumn ? 8 : 32) != 0 { flags |= 8 }
        return flags
    }
}

extension PaperLayoutManager {
    func paintFrames(_ glyphs: NSRange, origin: CGPoint) {
        guard glyphs.length > 0, let textStorage, let ctx = UIGraphicsGetCurrentContext() else { return }
        let visible = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let raw = textStorage.string as NSString
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: origin.x, y: origin.y)
        textStorage.enumerateAttribute(.wcFrame, in: visible) { value, run, _ in
            guard let data = value as? Data, let style = try? JSONDecoder().decode(FrameStyle.self, from: data) else { return }
            let lines = self.glyphRange(forCharacterRange: run, actualCharacterRange: nil)
            self.enumerateLineFragments(forGlyphRange: lines) { rect, _, _, line, _ in
                let chars = self.characterRange(forGlyphRange: line, actualGlyphRange: nil)
                let para = raw.paragraphRange(for: chars)
                func adjacent(_ n: Int) -> Bool {
                    n >= 0 && n < textStorage.length && textStorage.attribute(.wcFrame, at: n, effectiveRange: nil) as? Data == data
                }
                var flags = style.edges & 12
                if chars.location == para.location {
                    if style.edges & 1 != 0 && !adjacent(chars.location-1) { flags |= 1 }
                    if style.edges & 16 != 0 && chars.location > 0,
                       textStorage.attribute(.wcFrame, at: chars.location - 1, effectiveRange: nil) != nil { flags |= 1 }
                }
                if NSMaxRange(chars) >= NSMaxRange(para) && !adjacent(NSMaxRange(para)) { flags |= style.edges & 2 }
                if let shade = style.shade { ctx.setFillColor(Ink.ui(shade).cgColor); ctx.fill(rect) }
                style.line(ctx, rect: rect, flags: flags)
            }
        }
    }
}

extension EditingControls {
    func frameParagraphs(_ style: FrameStyle?) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        let sel = view.selectedRange
        let range = (view.textStorage.string as NSString).paragraphRange(for: sel)
        let data = style.flatMap { try? JSONEncoder().encode($0) }
        if range.length == 0 {
            var attrs = view.typingAttributes
            attrs[.wcFrame] = data
            view.typingAttributes = attrs
            return
        }
        let formatted = NSMutableAttributedString(attributedString: view.textStorage.attributedSubstring(from: range))
        let all = NSRange(location: 0, length: formatted.length)
        if let data { formatted.addAttribute(.wcFrame, value: data, range: all) }
        else { formatted.removeAttribute(.wcFrame, range: all) }
        apply(formatted, at: range, selection: sel)
    }
}

struct FrameChoices: View {
    @Binding var style: FrameStyle
    let table: Bool
    private func option(_ title: LocalizedStringKey, _ flags: Int, _ icon: String) -> some View {
        Button {
            if flags == 0 || flags == 15 || flags == 63 || flags == 48 { style.edges = flags }
            else { style.edges ^= flags }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(Color.accentColor).frame(width: 20)
                Text(title).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if flags == 0 ? style.edges == 0 : style.edges & flags == flags { Image(systemName: "checkmark") }
            }.font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    var body: some View {
        Section("Borders") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210),spacing: 20)], spacing: 4) {
                option("Bottom border", 2, "rectangle.bottomhalf.filled")
                option("Top border", 1, "rectangle.tophalf.filled")
                option("Left border", 4, "rectangle.lefthalf.filled")
                option("Right border", 8, "rectangle.righthalf.filled")
                option("No border", 0, "square.dashed")
                option("All borders", 63, "square.grid.2x2")
                option("Outside borders", 15, "square")
                option("Inside borders", 48, "plus")
                option("Inside horizontal", 16, "minus")
                if table {
                    option("Inside vertical", 32, "rectangle.split.2x1")
                    option("Diagonal down", 64, "arrow.down.right")
                    option("Diagonal up", 128, "arrow.up.right")
                }
            }
        }
        Section("Borders and shading") {
            Canvas { context, size in
                context.withCGContext { cg in
                    let r = CGRect(origin: .zero, size: size)
                    cg.setFillColor(Ink.ui(style.shade ?? "FFFFFF").cgColor)
                    cg.fill(r)
                    for i in 0...1 {
                        for j in 0...(table ? 1 : 0) {
                            let w = table ? r.width/2 : r.width
                            let box = CGRect(x: CGFloat(j)*w, y: CGFloat(i)*r.height/2, width: w, height: r.height/2)
                            style.line(cg, rect: box, flags: style.cell(row: i, column: j, lastRow: i == 1, lastColumn: !table || j == 1))
                        }
                    }
                }
            }.frame(height: 74).accessibilityLabel("Preview")
            Picker("Line style", selection: $style.dash) {
                Text("Solid").tag(0)
                Text("Dashed").tag(1)
                Text("Dotted").tag(2)
                Text("Double line").tag(3)
            }
            ColorPicker("Border color", selection: Binding(get: { Color(uiColor: Ink.ui(style.ink)) },
                set: { style.ink = Ink.hex(UIColor($0)) }), supportsOpacity: false)
            Stepper(value: $style.weight, in: 1...8) {
                Text("Line width")
                Text(verbatim: String(format: "%.1f pt", locale: Locale(identifier: "de_DE"), Double(style.weight)/2))
            }
            if !table {
                Toggle("Shading", isOn: Binding(get: { style.shade != nil }, set: { style.shade = $0 ? "D9E2F3" : nil }))
                if let shade = style.shade {
                    ColorPicker("Fill color", selection: Binding(get: { Color(uiColor: Ink.ui(shade)) },
                        set: { style.shade = Ink.hex(UIColor($0)) }), supportsOpacity: false)
                }
            }
        }
    }
}

struct BorderPanel: View {
    let controls: EditingControls
    @Environment(\.dismiss) private var dismiss
    @State private var style = FrameStyle(edges: 0)
    @State private var drawing = false
    @State private var failed = false
    @State private var rows = 3
    @State private var columns = 3

    var body: some View {
        NavigationStack {
            Form {
                Picker("Borders", selection: $drawing) {
                    Text("Paragraph").tag(false)
                    Text("Draw table").tag(true)
                }.pickerStyle(.segmented)
                if drawing {
                    Section {
                        Text(verbatim: "\(columns) × \(rows)").font(.headline)
                        GeometryReader { geo in
                            Canvas { context, size in
                                for i in 0..<10 {
                                    for j in 0..<6 {
                                        let w = size.width/6, h = size.height/10
                                        let box = CGRect(x: CGFloat(j)*w, y: CGFloat(i)*h, width: w, height: h).insetBy(dx: 2, dy: 2)
                                        context.fill(Path(roundedRect: box, cornerRadius: 4),
                                            with: .color(i < rows && j < columns ? Color.accentColor : Color.gray.opacity(0.2)))
                                    }
                                }
                            }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { value in
                                columns = min(6, max(1, 1 + Int(value.location.x * 6 / max(1, geo.size.width))))
                                rows = min(10, max(1, 1 + Int(value.location.y * 10 / max(1, geo.size.height))))
                            })
                        }.frame(height: 260)
                        Stepper("Rows", value: $rows, in: 1...10)
                        Stepper("Columns", value: $columns, in: 1...6)
                    }
                } else {
                    Button("Horizontal line", systemImage: "minus") {
                        style.edges = 2
                        controls.frameParagraphs(style)
                        dismiss()
                    }
                    FrameChoices(style: $style, table: false)
                }
            }
            .navigationTitle("Borders and shading").navigationBarTitleDisplayMode(.inline)
            .alert("The table could not be inserted.", isPresented: $failed) { Button("OK", role: .cancel) {} }
            .onAppear {
                guard let view = controls.view, view.selectedRange.location < view.textStorage.length,
                      let bytes = view.textStorage.attribute(.wcFrame, at: view.selectedRange.location, effectiveRange: nil) as? Data,
                      let saved = try? JSONDecoder().decode(FrameStyle.self, from: bytes) else { return }
                style = saved
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        if drawing {
                            let grid = Array(repeating: Array(repeating: "", count: columns), count: rows)
                            do { try controls.put(DocumentObject(cells: grid), replacing: nil) }
                            catch { failed = true; return }
                        } else { controls.frameParagraphs(style.edges == 0 && style.shade == nil ? nil : style) }
                        dismiss()
                    }
                }
            }
        }
    }
}
