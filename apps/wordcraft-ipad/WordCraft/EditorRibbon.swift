import SwiftUI
import UIKit

private enum RibbonPage: CaseIterable {
    case file, home, insert, layout, review, view

    var title: String {
        switch self {
        case .file: return String(localized: "File")
        case .home: return String(localized: "Home")
        case .insert: return String(localized: "Insert")
        case .layout: return String(localized: "Layout")
        case .review: return String(localized: "Review")
        case .view: return String(localized: "View")
        }
    }
}

struct EditorRibbon: View {
    @ObservedObject var controls: EditingControls
    @Binding var statistics: Bool
    @Binding var previewing: Bool
    @State private var page: RibbonPage = .home
    @State private var collapsed = false
    private static let families = UIFont.familyNames.filter { !$0.hasPrefix(".") }.sorted()
    private static let sizes: [CGFloat] = [8, 9, 10, 11, 12, 14, 16, 17, 18, 20, 22, 24, 26, 28, 32, 36, 40, 48, 56, 64, 72, 96]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(RibbonPage.allCases, id: \.self) { item in
                            let active = item == page && !collapsed
                            Button {
                                controls.selectedObject = nil
                                page = item
                                collapsed = false
                            } label: {
                                HStack(spacing: 5) {
                                    if item == .file { Image(systemName: "folder") }
                                    Text(verbatim: item.title)
                                    if item == .review && controls.noteCount > 0 {
                                        Text(verbatim: String(controls.noteCount))
                                            .font(.caption.bold()).monospacedDigit()
                                            .padding(.horizontal, 6).padding(.vertical, 1)
                                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                                    }
                                }
                                    .font(.subheadline.weight(active ? .bold : .medium))
                                    .foregroundStyle(active || item == .file ? Color.accentColor : Color.primary)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                    .overlay(alignment: .bottom) {
                                        if active { Capsule().fill(.tint).frame(height: 3).padding(.horizontal, 10) }
                                    }
                            }
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .hoverEffect(.highlight)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: false, vertical: true)
                action("Undo", "arrow.uturn.backward") { controls.undo() }
                action("Redo", "arrow.uturn.forward") { controls.redo() }
                action(collapsed ? "Show ribbon" : "Hide ribbon", collapsed ? "chevron.down" : "chevron.up") {
                    controls.selectedObject = nil
                    collapsed.toggle()
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
            }
            .padding(.horizontal, 6)
            if !collapsed || controls.selectedObject != nil {
                Divider()
                ScrollView(.horizontal) {
                    HStack(spacing: 2) {
                        if let target = controls.selectedObject {
                            objectActions(target)
                        } else {
                            switch page {
                            case .file: files
                            case .home: home
                            case .insert: insert
                            case .layout: layout
                            case .review: review
                            case .view: viewOptions
                            }
                        }
                    }
                    .frame(minHeight: 44)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }
                .fixedSize(horizontal: false, vertical: true)
                .id(controls.selectedObject == nil ? page.title : "object")
                .onChange(of: controls.selectedObject) { _, object in
                    if object != nil { collapsed = false }
                }
                .background(Color(uiColor: .systemBackground))
            }
            Divider()
        }
        .buttonStyle(.plain)
        .background(Color(uiColor: .secondarySystemGroupedBackground), ignoresSafeAreaEdges: [])
    }

    private func action(_ label: LocalizedStringKey, _ symbol: String, selected: Bool = false,
                        _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .frame(minWidth: 44, minHeight: 44)
                .background(selected ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 9))
                .overlay(alignment: .bottom) {
                    if selected { Capsule().fill(.tint).frame(width: 20, height: 3) }
                }
                .contentShape(Rectangle())
        }
        .hoverEffect(.highlight)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(Text(label))
    }

    private func field(_ value: String, label: LocalizedStringKey, width: CGFloat) -> some View {
        HStack {
            Text(verbatim: value).lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.down").font(.caption2)
        }
        .font(.subheadline)
        .padding(.horizontal, 9)
        .frame(width: width, height: 36)
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(.secondary.opacity(0.45)))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(verbatim: value))
    }

    private func group<Content: View>(_ name: LocalizedStringKey,
                                      @ViewBuilder _ items: () -> Content) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) { items() }
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder private func objectActions(_ target: ObjectTarget) -> some View {
        HStack(spacing: 20) {
            Button { controls.open(target) } label: { Label(target.editTitle, systemImage: "pencil") }
                .fontWeight(.semibold)
                .foregroundStyle(Color.accentColor)
                .keyboardShortcut(.return, modifiers: [.command])
            Divider().frame(height: 32)
            Button("Move up", systemImage: "arrow.up") { controls.step(target, down: false) }
                .disabled(controls.stepDestination(for: target, down: false) == nil)
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            Button("Move down", systemImage: "arrow.down") { controls.step(target, down: true) }
                .disabled(controls.stepDestination(for: target, down: true) == nil)
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Button("Done", systemImage: "checkmark") { controls.selectedObject = nil }
                .keyboardShortcut(.cancelAction)
        }
        .frame(minHeight: 62)
    }

    @ViewBuilder private var home: some View {
        group("Styles") {
            Menu {
                Button("Body text") { controls.style(size: 17, bold: false, color: .black, spacing: 6) }
                Button("Title") { controls.style(size: 30, bold: true, color: .black, spacing: 16) }
                Button("Heading 1") { controls.style(size: 24, bold: true, color: UIColor(red: 0.1, green: 0.26, blue: 0.49, alpha: 1), spacing: 10) }
                Button("Heading 2") { controls.style(size: 19, bold: true, color: UIColor(red: 0.1, green: 0.32, blue: 0.58, alpha: 1), spacing: 8) }
            } label: { Label("Styles", systemImage: "textformat.size").labelStyle(.iconOnly).frame(width: 50, height: 44) }
        }
        Divider().frame(height: 52)
        group("Font family") { fontMenus }
        Divider().frame(height: 52)
        group("Formatting") { formats }
        Divider().frame(height: 52)
        group("Lists") {
            Menu {
                Button("Bulleted list", systemImage: "list.bullet") { controls.list(.bullet) }
                    .keyboardShortcut("8", modifiers: [.command, .shift])
                Button("Numbered list", systemImage: "list.number") { controls.list(.number) }
                    .keyboardShortcut("7", modifiers: [.command, .shift])
                Button("Remove list markers", systemImage: "text.alignleft") { controls.list(.none) }
                Text("Markers are editable text. Press Return twice to finish.")
            } label: { Label("Lists", systemImage: "list.bullet").labelStyle(.iconOnly).frame(width: 50, height: 44) }
            .help("Lists")
        }
        Divider().frame(height: 52)
        group("Paragraph") { alignments }
        Divider().frame(height: 52)
        group("Editing") {
            action("Find", "magnifyingglass") { controls.find() }
            action("Replace", "arrow.left.arrow.right") { controls.find(replace: true) }
        }
    }

    @ViewBuilder private var fontMenus: some View {
        Menu {
            ForEach(Self.families, id: \.self) { family in
                Button(family) { controls.setFamily(family) }
            }
        } label: {
            let name = controls.fontFamily
            field(name.isEmpty || name.hasPrefix(".") ? String(localized: "System font") : name,
                  label: "Font family", width: 144)
        }
        Menu {
            ForEach(Self.sizes, id: \.self) { size in
                Button(String(Int(size)) + " pt") { controls.setSize(size) }
            }
        } label: {
            field(String(Int(controls.fontSize.rounded())), label: "Font size", width: 64)
        }
    }

    @ViewBuilder private var formats: some View {
        action("Bold", "bold", selected: controls.isBold) { controls.bold() }.keyboardShortcut("b")
        action("Italic", "italic", selected: controls.isItalic) { controls.italic() }.keyboardShortcut("i")
        action("Underline", "underline", selected: controls.isUnderlined) { controls.underline() }.keyboardShortcut("u")
        action("Strikethrough", "strikethrough", selected: controls.isStruck) { controls.strike() }
        Menu {
            Button("Black") { controls.setColor(.black) }
            Button("Blue") { controls.setColor(UIColor(red: 0.06, green: 0.26, blue: 0.68, alpha: 1)) }
            Button("Red") { controls.setColor(UIColor(red: 0.70, green: 0.09, blue: 0.15, alpha: 1)) }
            Button("Green") { controls.setColor(UIColor(red: 0.04, green: 0.39, blue: 0.22, alpha: 1)) }
            Button("Purple") { controls.setColor(UIColor(red: 0.42, green: 0.15, blue: 0.64, alpha: 1)) }
        } label: {
            Label("Font color", systemImage: "paintpalette").labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
        }
        .help("Font color")
        Menu {
            Button("Yellow") { controls.highlight(UIColor(red: 1, green: 0.91, blue: 0.44, alpha: 1)) }
            Button("Mint") { controls.highlight(UIColor(red: 0.62, green: 0.93, blue: 0.78, alpha: 1)) }
            Button("No highlight") { controls.highlight(.clear) }
        } label: {
            Label("Highlight", systemImage: "highlighter").labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
        }
        .help("Highlight")
        Menu {
            Button("Increase font size", systemImage: "plus") { controls.stepSize(1) }
            Button("Decrease font size", systemImage: "minus") { controls.stepSize(-1) }
            Divider()
            Button("Uppercase") { controls.changeCase(upper: true) }.disabled(controls.selectionLength == 0)
            Button("Lowercase") { controls.changeCase(upper: false) }.disabled(controls.selectionLength == 0)
            Divider()
            Button("Clear character formatting", systemImage: "eraser") { controls.clearCharacterStyle() }
        } label: { Label("Text tools", systemImage: "textformat").labelStyle(.iconOnly).frame(width: 44, height: 44) }
        .help("Text tools")
    }

    @ViewBuilder private var alignments: some View {
        action("Align left", "text.alignleft", selected: controls.alignment == .left) {
            controls.paragraph { $0.alignment = .left }
        }
        action("Center", "text.aligncenter", selected: controls.alignment == .center) {
            controls.paragraph { $0.alignment = .center }
        }
        action("Align right", "text.alignright", selected: controls.alignment == .right) {
            controls.paragraph { $0.alignment = .right }
        }
        action("Justify", "text.justify", selected: controls.alignment == .justified) {
            controls.paragraph { $0.alignment = .justified }
        }
    }

    @ViewBuilder private var layout: some View {
        Menu {
            Picker("Paper size", selection: $controls.layout.paper) {
                ForEach(PageLayout.Paper.allCases, id: \.self) { paper in
                    Text(verbatim: paper.rawValue).tag(paper)
                }
            }
            Picker("Orientation", selection: $controls.layout.landscape) {
                Text("Portrait").tag(false)
                Text("Landscape").tag(true)
            }
            Picker("Margins", selection: $controls.layout.marginMM) {
                ForEach([10, 15, 20, 25, 30], id: \.self) { value in
                    Text(verbatim: String(value) + " mm").tag(value)
                }
            }
            Toggle("Page numbers", isOn: $controls.layout.numbered)
            Toggle("Include page total", isOn: $controls.layout.totalEnabled)
                .disabled(!controls.layout.numbered)
        } label: { Label("Page setup", systemImage: "doc") }
        .padding(.horizontal, 8)
        Button("Print preview", systemImage: "doc.text.magnifyingglass") { previewing = true }
            .frame(minHeight: 44)
            .padding(.horizontal, 8)
        Divider().frame(height: 28).padding(.horizontal, 6)
        alignments
        Divider().frame(height: 28).padding(.horizontal, 6)
        action("Decrease indent", "decrease.indent") { controls.indent(by: -24) }
        action("Increase indent", "increase.indent") { controls.indent(by: 24) }
        Menu {
            ForEach([1.0, 1.15, 1.5, 2.0], id: \.self) { factor in
                Button(factor.formatted(.number.locale(Locale(identifier: "de_DE")))) {
                    controls.paragraph { $0.lineHeightMultiple = CGFloat(factor) }
                }
            }
        } label: { Label("Line spacing", systemImage: "arrow.up.and.down.text.horizontal") }
        .padding(.horizontal, 10)
        Menu {
            ForEach([0, 4, 6, 8, 12, 18, 24], id: \.self) { space in
                Button(String(space) + " pt") { controls.paragraph { $0.paragraphSpacing = CGFloat(space) } }
            }
        } label: { Label("Space after paragraph", systemImage: "paragraphsign") }
        .padding(.horizontal, 10)
    }

    @ViewBuilder private var viewOptions: some View {
        Toggle(isOn: $controls.mouseZoom) {
            Label("Mouse zoom", systemImage: controls.mouseZoom ? "computermouse.fill" : "computermouse")
        }
        .toggleStyle(.switch).fixedSize().padding(.horizontal, 8)
        .help("Zoom by scrolling over the page")
        Slider(value: Binding(get: { Double(controls.zoom) }, set: { controls.setZoom(CGFloat($0)) }),
               in: 0.2...5, step: 0.05)
            .frame(width: 132, height: 44)
            .accessibilityLabel("Zoom")
            .accessibilityValue(Text(verbatim: String(Int((controls.zoom * 100).rounded())) + " %"))
        Divider().frame(height: 32)
        Button("Navigation", systemImage: "list.bullet.indent") { controls.panel = .navigation }
            .padding(.horizontal, 8).frame(minHeight: 44)
        Button("Whole page", systemImage: "doc") { controls.fitPaper(wholePage: true) }
            .disabled(!controls.paged).padding(.horizontal, 8).frame(minHeight: 44)
        Button("Page width", systemImage: "arrow.left.and.right") { controls.fitPaper(wholePage: false) }
            .disabled(!controls.paged).padding(.horizontal, 8).frame(minHeight: 44)
        Divider().frame(height: 32)
        Picker("View", selection: $controls.paged) {
            Text("Print layout").tag(true)
            Text("Draft").tag(false)
        }
        .pickerStyle(.segmented)
        .fixedSize()
        .padding(.horizontal, 8)
        Button("Print preview", systemImage: "doc.text.magnifyingglass") { previewing = true }
            .padding(.horizontal, 8)
    }

    @ViewBuilder private var insert: some View {
        HStack(spacing: 22) {
            Button("New page", systemImage: "doc.badge.plus") { controls.appendSheet() }
                .disabled(!controls.paged || controls.pageCount >= 1000)
                .help("Append a page at the end")
            ObjectTools(controls: controls)
            Divider().frame(height: 34)
            Button("Date", systemImage: "calendar") { insertDate(date: .long, time: .none) }
            Button("Time", systemImage: "clock") { insertDate(date: .none, time: .short) }
            Menu {
                ForEach(["„", "“", "‚", "‘", "»", "«", "–", "—", "…", "€", "§", "©", "°", "±", "→"], id: \.self) { symbol in
                    Button(symbol) { controls.insert(symbol) }
                }
            } label: { Label("Symbol", systemImage: "character") }
            Button("Nonbreaking space", systemImage: "space") { controls.insert("\u{00a0}") }
        }
    }

    private func insertDate(date: DateFormatter.Style, time: DateFormatter.Style) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateStyle = date
        formatter.timeStyle = time
        controls.insert(formatter.string(from: Date()))
    }

    @ViewBuilder private var files: some View {
        group("Document") {
            Button("Templates", systemImage: "rectangle.grid.2x2") { controls.panel = .templates }
                .padding(.horizontal, 8).frame(minHeight: 44)
            Button("Document details", systemImage: "info.circle") { controls.panel = .info }
                .padding(.horizontal, 8).frame(minHeight: 44)
            Menu {
                Button("RTF copy", systemImage: "doc.on.doc") { controls.copyFormat = .original }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Button("RTF without comments", systemImage: "doc.badge.minus") { controls.copyFormat = .clean }
                Button("Plain text (TXT)", systemImage: "doc.plaintext") { controls.copyFormat = .plain }
                Text("Choose a new name. The current document stays open.")
            } label: { Label("Save a copy", systemImage: "square.and.arrow.down") }
                .padding(.horizontal, 8).frame(minHeight: 44)
        }
        Divider().frame(height: 52)
        group("Output") {
            Button("Print preview", systemImage: "printer") { previewing = true }
                .padding(.horizontal, 8).frame(minHeight: 44)
        }
        Divider().frame(height: 52)
        group("WordCraft") {
            Button("Test checklist 3.0", systemImage: "checklist") { controls.panel = .checklist }
                .foregroundStyle(Color.accentColor).fontWeight(.semibold)
                .padding(.horizontal, 8).frame(minHeight: 44)
            Menu {
                Button("Test checklist 2.0") { controls.panel = .tourChecklist }
                Button("Test checklist 1.6") { controls.panel = .writingChecklist }
                Button("Test checklist 1.2") { controls.panel = .previousChecklist }
            } label: { Label("Older checklists", systemImage: "clock.arrow.circlepath") }
            .padding(.horizontal, 8).frame(minHeight: 44)
        }
    }

    @ViewBuilder private var review: some View {
        group("Language") {
            Button("Spelling", systemImage: "textformat.abc") { controls.panel = .spelling }
                .padding(.horizontal, 8).frame(minHeight: 44)
                .keyboardShortcut("l", modifiers: [.command, .option])
        }
        Divider().frame(height: 52)
        group("Comments") {
            Button("New comment", systemImage: "plus.bubble") { controls.newComment() }
                .padding(.horizontal, 8).frame(minHeight: 44)
                .keyboardShortcut("m", modifiers: [.command, .option])
            Button("Comments", systemImage: "bubble.left.and.bubble.right") { controls.panel = .comments }
                .padding(.horizontal, 8).frame(minHeight: 44)
        }
        Divider().frame(height: 52)
        HStack(spacing: 22) {
            Button("Find", systemImage: "magnifyingglass") { controls.find() }
            Button("Replace", systemImage: "arrow.left.arrow.right") { controls.find(replace: true) }
            Button("Word count", systemImage: "number") { statistics = true }
        }
    }
}

private struct ZoomTools: View {
    @ObservedObject var controls: EditingControls

    var body: some View {
        HStack(spacing: 0) {
            Button { controls.setZoom(controls.zoom - 0.1) } label: {
                Image(systemName: "minus").frame(width: 44, height: 44)
            }
            .disabled(controls.zoom <= 0.2)
            .accessibilityLabel("Zoom out")
            .help("Zoom out")
            .keyboardShortcut("-")
            Menu {
                Button("Reset zoom") { controls.setZoom(1) }.keyboardShortcut("0")
                ForEach([20, 50, 75, 100, 125, 150, 200, 250, 300, 400, 500], id: \.self) { value in
                    Button(String(value) + " %") { controls.setZoom(CGFloat(value) / 100) }
                }
            } label: {
                Text(verbatim: String(Int((controls.zoom * 100).rounded())) + " %")
                    .monospacedDigit()
                    .frame(minWidth: 58, minHeight: 44)
            }
            .accessibilityLabel("Zoom")
            .accessibilityValue(Text(verbatim: String(Int((controls.zoom * 100).rounded())) + " %"))
            Button { controls.setZoom(controls.zoom + 0.1) } label: {
                Image(systemName: "plus").frame(width: 44, height: 44)
            }
            .disabled(controls.zoom >= 5)
            .accessibilityLabel("Zoom in")
            .help("Zoom in")
            .keyboardShortcut("+")
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct EditorStatus: View {
    let text: String
    @ObservedObject var controls: EditingControls
    @Binding var statistics: Bool
    @State private var longTextCounts: DocumentCounts?
    private var needsBackgroundCount: Bool { text.utf8.count > 4096 }

    var body: some View {
        let counts = needsBackgroundCount ? longTextCounts : document_counts(text)
        ScrollView(.horizontal) {
            HStack {
                Button {
                    controls.panel = .navigation
                } label: { Image(systemName: "list.bullet.indent").frame(width: 44, height: 44) }
                .accessibilityLabel("Navigation")
                .help("Navigation")
                .keyboardShortcut("g", modifiers: [.command, .option])
                if controls.paged {
                    Menu {
                        Button("First page") { controls.go(to: 1) }
                        Button("Previous page") { controls.go(to: controls.currentPage - 1) }
                            .disabled(controls.currentPage <= 1)
                        Button("Next page") { controls.go(to: controls.currentPage + 1) }
                            .disabled(controls.currentPage >= controls.pageCount)
                        Button("Last page") { controls.go(to: controls.pageCount) }
                        Divider()
                        Button("New page", systemImage: "doc.badge.plus") { controls.appendSheet() }
                            .disabled(controls.pageCount >= 1000)
                            .keyboardShortcut(.return, modifiers: [.command, .shift])
                    } label: {
                        HStack(spacing: 4) {
                            Text("Page")
                            Text(verbatim: String(controls.currentPage))
                            Text("of")
                            Text(verbatim: String(controls.pageCount))
                        }
                        .frame(minHeight: 44)
                    }
                    Divider().frame(height: 18)
                }
                Button { statistics = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "text.alignleft")
                        if let counts {
                            Text(verbatim: String(counts.words))
                            Text(verbatim: counts.words == 1 ? String(localized: "Word") : String(localized: "Words"))
                        } else {
                            Text("Word count")
                        }
                    }
                    .frame(minHeight: 44)
                }
                .keyboardShortcut("w", modifiers: [.command, .option])
                Spacer(minLength: 0)
                Button { controls.mouseZoom.toggle() } label: {
                    Image(systemName: controls.mouseZoom ? "computermouse.fill" : "computermouse")
                        .frame(width: 44, height: 44)
                        .background(controls.mouseZoom ? Color.accentColor.opacity(0.16) : .clear,
                                    in: RoundedRectangle(cornerRadius: 10))
                }
                .accessibilityLabel("Mouse zoom")
                .accessibilityValue(controls.mouseZoom ? Text("Mouse zoom on") : Text("Mouse zoom off"))
                .accessibilityAddTraits(controls.mouseZoom ? .isSelected : [])
                .help("Mouse zoom")
                ZoomTools(controls: controls)
                Button {
                    controls.paged.toggle()
                } label: {
                    Image(systemName: controls.paged ? "doc.text" : "text.justify")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(controls.paged ? Text("Switch to draft") : Text("Switch to print layout"))
                .help(controls.paged ? Text("Switch to draft") : Text("Switch to print layout"))
                .keyboardShortcut("d", modifiers: [.command, .option])
                Button("Find", systemImage: "magnifyingglass") { controls.find() }
                    .labelStyle(.iconOnly)
                    .help("Find")
                    .keyboardShortcut("f")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .containerRelativeFrame(.horizontal, alignment: .leading) { length, _ in max(620, length - 20) }
            .padding(.horizontal, 10)
        }
        .fixedSize(horizontal: false, vertical: true)
        .scrollIndicators(.hidden)
        .font(.subheadline)
        .background(.bar)
        .task(id: text) {
            // Avoid counting the full document on the UI thread after every keystroke.
            guard needsBackgroundCount else { longTextCounts = nil; return }
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            let snapshot = text
            let value = await Task.detached(priority: .utility) { document_counts(snapshot) }.value
            if !Task.isCancelled { longTextCounts = value }
        }
        .sheet(isPresented: $statistics) {
            NavigationStack {
                List {
                    Section("Document") { details(document_counts(text)) }
                    if let view = controls.view, controls.selectionLength > 0,
                       let range = view.selectedTextRange, let selected = view.text(in: range) {
                        Section("Selection") { details(document_counts(selected)) }
                    }
                }
                .navigationTitle("Word count")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { statistics = false } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private func details(_ value: DocumentCounts) -> some View {
        LabeledContent("Words", value: String(value.words))
        LabeledContent("Characters with spaces", value: String(value.characters))
        LabeledContent("Characters without spaces", value: String(value.nonspace))
    }
}
