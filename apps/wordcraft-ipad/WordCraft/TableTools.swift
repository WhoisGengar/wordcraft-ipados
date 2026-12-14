import SwiftUI

struct TableTheme {
    let title: String
    let header: String
    let stripe: String
    let border: String

    static let styles = [
        TableTheme(title: String(localized: "Fern green"), header: Ink.fern, stripe: "E2EFDA", border: "A9D18E"),
        TableTheme(title: String(localized: "Ocean"), header: "156082", stripe: "DEEBF7", border: "9DC3E6"),
        TableTheme(title: String(localized: "Teal"), header: "007568", stripe: "D4F4ED", border: "58CDBF"),
        TableTheme(title: String(localized: "Purple"), header: "7030A0", stripe: "F1E5FA", border: "C79AEF"),
        TableTheme(title: String(localized: "Berry"), header: "940C34", stripe: "FDE7EA", border: "F28B96"),
        TableTheme(title: String(localized: "Orange"), header: "C65911", stripe: "FFE8D6", border: "F4B183"),
        TableTheme(title: String(localized: "Honey"), header: "FFC000", stripe: "FFF5CC", border: "BF9000"),
        TableTheme(title: String(localized: "Slate"), header: "333333", stripe: "E7E6E6", border: "999999")
    ]
}

enum TablePaint: Identifiable {
    case cell(Int, Int), row(Int), column(Int)
    var id: String {
        switch self {
        case .cell(let r, let c): return "cell-\(r)-\(c)"
        case .row(let r): return "row-\(r)"
        case .column(let c): return "column-\(c)"
        }
    }
    var title: LocalizedStringKey {
        switch self {
        case .cell: return "Cell color"
        case .row: return "Row color"
        case .column: return "Column color"
        }
    }
}

extension DocumentObject {
    var headerColor: String { headerInk.flatMap(Ink.parse) ?? "174582" }
    var baseColor: String { bodyInk.flatMap(Ink.parse) ?? "FFFFFF" }
    var stripeColor: String { stripeInk.flatMap(Ink.parse) ?? "F0F5FC" }

    func tableColor(_ r: Int, _ c: Int) -> String {
        if let custom = fills?["\(r):\(c)"].flatMap(Ink.parse) { return custom }
        if head && r == 0 { return headerColor }
        return r.isMultiple(of: 2) ? stripeColor : baseColor
    }

    mutating func applyTheme(_ style: TableTheme) {
        headerInk = style.header
        bodyInk = "FFFFFF"
        stripeInk = style.stripe
        stroke = style.border
        head = true
    }

    mutating func paint(_ target: TablePaint, color: String?) {
        guard let cells else { return }
        var values = fills ?? [:]
        for (r, row) in cells.enumerated() {
            for c in row.indices {
                let first = merged(r, c - 1) ? c - 1 : c
                switch target {
                case let .cell(i,j): guard r == i, first == j else { continue }
                case let .row(i): guard r == i else { continue }
                case let .column(j): guard first == j || (merged(r, first) && first + 1 == j) else { continue }
                }
                values["\(r):\(c)"] = color
            }
        }
        fills = values.isEmpty ? nil : values
    }

    // RTF keeps the theme and individual exceptions. DOCX needs concrete fills.
    mutating func flattenTableColors() {
        guard let cells, headerInk != nil || bodyInk != nil || stripeInk != nil else { return }
        var colors: [String:String] = [:]
        for (r, row) in cells.enumerated() {
            for c in row.indices { colors["\(r):\(c)"] = tableColor(r,c) }
        }
        fills = colors
    }
}

enum TableChange {
    case insertRow(Int), removeRow(Int), insertColumn(Int), removeColumn(Int)
    case swapRows(Int, Int), swapColumns(Int, Int), merge(Int, Int), split(Int, Int)
    case sort(column: Int, ascending: Bool)
}

extension DocumentObject {
    @discardableResult
    mutating func editTable(_ change: TableChange) -> Bool {
        guard var grid = cells, let width = grid.first?.count, grid.allSatisfy({ $0.count == width }) else { return false }
        var rr = Array(grid.indices)
        var cc = Array(0..<width)
        switch change {
        case .swapRows(let a, let b):
            guard rr.indices.contains(a), rr.indices.contains(b) else { return false }
            rr.swapAt(a, b)
            grid.swapAt(a, b)
        case .swapColumns(let a, let b):
            guard cc.indices.contains(a), cc.indices.contains(b) else { return false }
            cc.swapAt(a, b)
            for r in grid.indices { grid[r].swapAt(a, b) }
        case .merge(let r, let c):
            guard rr.indices.contains(r), c >= 0, c < width - 1,
                  !merged(r, c - 1), !merged(r, c), !merged(r, c + 1) else { return false }
            let text = grid[r][c...c+1].filter { !$0.isEmpty }.joined(separator: " ")
            guard text.utf8.count <= 4096 else { return false }
            grid[r][c] = text
            grid[r][c + 1] = ""
            joins = (joins ?? []) + ["\(r):\(c)"]
        case .split(let r, let c):
            guard merged(r, c) else { return false }
            joins?.removeAll { $0 == "\(r):\(c)" }
        case .insertRow(let row):
            guard grid.count < 10, (0...grid.count).contains(row) else { return false }
            rr.insert(-1, at: row)
            grid.insert(Array(repeating: "", count: width), at: row)
        case .removeRow(let row):
            guard grid.count > 1, grid.indices.contains(row) else { return false }
            rr.remove(at: row)
            grid.remove(at: row)
        case .insertColumn(let column):
            guard width < 6, (0...width).contains(column) else { return false }
            cc.insert(-1, at: column)
            for index in grid.indices { grid[index].insert("", at: column) }
        case .removeColumn(let column):
            guard width > 1, (0..<width).contains(column) else { return false }
            cc.remove(at: column)
            for index in grid.indices { grid[index].remove(at: column) }
        case .sort(let column, let ascending):
            guard (0..<width).contains(column) else { return false }
            let start = head ? 1 : 0
            let locale = Locale(identifier: "de_DE")
            let order = rr.dropFirst(start).sorted { l, r in
                let left = grid[l], right = grid[r]
                let a = left[column].trimmingCharacters(in: .whitespacesAndNewlines)
                let b = right[column].trimmingCharacters(in: .whitespacesAndNewlines)
                if a.isEmpty || b.isEmpty { return !a.isEmpty && b.isEmpty }
                let order = a.compare(b, options: [.caseInsensitive, .numeric], range: nil, locale: locale)
                return ascending ? order == .orderedAscending : order == .orderedDescending
            }
            rr.replaceSubrange(start..., with: order)
            grid = rr.map { grid[$0] }
        }
        remap(rows: rr, columns: cc)
        cells = grid
        return true
    }
}

// One menu per row and per column, outside the text fields so their native
// copy/paste actions and pointer selections continue to work.
struct TableGrid: View {
    @Binding var model: DocumentObject
    let rows: Int
    let columns: Int
    @State private var showGrid = false
    @State private var painting: TablePaint?
    @State private var dragStart: Int?
    @State private var prior: DocumentObject?
    @State private var lastEdit: DocumentObject?
    @FocusState private var focus: Int?

    private func recolor(_ update: (inout DocumentObject) -> Void) {
        focus = nil
        var next = model
        update(&next)
        if next != model {
            prior = model
            lastEdit = next
            model = next
        }
    }

    private func sample(_ style: TableTheme) -> some View {
        let active = model.head && model.headerColor == style.header && model.stripeColor == style.stripe
            && model.baseColor == "FFFFFF" && model.stroke == style.border
        return Button {
            recolor { $0.applyTheme(style) }
        } label: {
            VStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { r in
                    HStack(spacing: 1) {
                        ForEach(0..<3, id: \.self) { _ in
                            Rectangle().fill(Color(uiColor: Ink.ui(r == 0 ? style.header : (r == 2 ? style.stripe : "FFFFFF"))))
                        }
                    }.frame(height: r == 0 ? 14 : 9)
                }
            }
            .background(Color(uiColor: Ink.ui(style.border)))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(uiColor: Ink.ui(style.border))))
            .overlay {
                if active {
                    Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black)
                }
            }
            .padding(3).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: style.title))
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(Text(verbatim: style.title))
    }

    private var tableColors: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 59), spacing: 6)]) {
                ForEach(TableTheme.styles, id: \.header) { style in sample(style) }
            }
            SwatchButton(title: "Header color", code: model.headerColor) { hex in
                recolor { $0.head = true; $0.headerInk = hex; $0.paint(.row(0), color: nil) }
            }
            SwatchButton(title: "Table fill", code: model.baseColor) { hex in
                recolor { $0.bodyInk = hex; $0.stripeInk = hex }
            }
            SwatchButton(title: "Alternating rows", code: model.stripeColor) { hex in
                recolor { $0.stripeInk = hex }
            }
            SwatchButton(title: "Border color", code: model.stroke ?? "A6BAD1") { hex in
                recolor { $0.stroke = hex }
            }
            if model.fills?.isEmpty == false {
                Button("Clear individual cell colors") { recolor { $0.fills = nil } }
            }
        } header: {
            Text("Table styles")
        } footer: {
            Text("Cell colors override styles. Use the dots, row number or column letter to change them.")
        }
    }

    private func paintPicker(_ target: TablePaint) -> some View {
        let selected: String
        switch target {
        case .cell(let r, let c): selected = model.tableColor(r,c)
        default: selected = ""
        }
        return NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    SwatchGrid(code: selected) { hex in
                        recolor { $0.paint(target, color: hex) }
                        painting = nil
                    }
                    Button("Automatic") {
                        recolor { $0.paint(target, color: nil) }
                        painting = nil
                    }.frame(minHeight: 44)
                }.padding().frame(maxWidth: 432)
            }
            .navigationTitle(target.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { painting = nil }.keyboardShortcut(.cancelAction) }
        }
        .presentationDetents([.medium, .large])
    }

    var body: some View {
        tableColors
        Section {
            ScrollView(.horizontal) {
                VStack(spacing: 5) {
                    HStack(spacing: 5) {
                        Color.clear.frame(width: 56, height: 44)
                        ForEach(0..<columns, id: \.self) { column in
                            columnMenu(column)
                        }
                    }
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: 5) {
                            rowMenu(row)
                            ForEach(0..<columns, id: \.self) { column in
                                if !model.merged(row, column - 1) {
                                    cell(row: row, column: column)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 6)
            }
            HStack {
                Stepper(value: Binding(get: { model.thickness ?? 1 }, set: { model.thickness = $0 }), in: 0...6) {
                    Text("Line width")
                    Text(verbatim: String(format: "%.1f pt", Double(model.thickness ?? 1) / 2))
                }
            }
            Toggle("Show gridlines", isOn: $showGrid)
            NavigationLink("Borders and shading") {
                Form { FrameChoices(style: $model.frameStyle, table: true) }
                    .navigationTitle("Borders and shading")
            }
            if let prior, lastEdit == model {
                Button("Undo table change", systemImage: "arrow.uturn.backward") {
                    focus = nil
                    model = prior
                    self.prior = nil
                }
            }
        } header: {
            Text("Cell contents")
        } footer: {
            Text("Use the numbers for rows or the letters for columns. Sorting keeps the emphasized header at the top.")
        }
        .sheet(item: $painting) { target in paintPicker(target) }
        .onChange(of: rows) { _, _ in focus = nil }
        .onChange(of: columns) { _, _ in focus = nil }
    }

    private func edit(_ change: TableChange) {
        focus = nil
        var next = model
        if next.editTable(change), next != model {
            prior = model
            lastEdit = next
            model = next
        }
    }

    private func handle(_ label: String, width: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: label).font(.subheadline.bold()).monospacedDigit()
            Image(systemName: "chevron.down").font(.caption2)
        }
        .frame(width: width, height: 44)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }

    private func rowMenu(_ row: Int) -> some View {
        VStack(spacing: 0) {
        Menu {
            Button("Row color", systemImage: "paintpalette") { focus = nil; painting = .row(row) }
            Button("Move up", systemImage: "arrow.up") { edit(.swapRows(row, row - 1)) }.disabled(row == 0)
            Button("Move down", systemImage: "arrow.down") { edit(.swapRows(row, row + 1)) }.disabled(row + 1 >= rows)
            Button("Insert row above", systemImage: "arrow.up") { edit(.insertRow(row)) }.disabled(rows >= 10)
            Button("Insert row below", systemImage: "arrow.down") { edit(.insertRow(row + 1)) }.disabled(rows >= 10)
            Button("Delete row", systemImage: "trash", role: .destructive) { edit(.removeRow(row)) }.disabled(rows <= 1)
        } label: { handle(String(row + 1), width: 56).frame(height: 28).clipped() }
        .accessibilityLabel(Text(verbatim: String(localized: "Row") + " \(row + 1)"))
        resizeHandle(row, vertical: true)
        }.frame(width: 56, height: CGFloat(model.rowHeight(row)))
    }

    private func resizeHandle(_ n: Int, vertical: Bool) -> some View {
        let start = vertical ? model.rowHeight(n) : model.columnWidth(n)
        func set(_ value: Int) {
            if vertical {
                guard n < (model.cells?.count ?? 0) else { return }
                var sizes = (0..<rows).map { model.rowHeight($0) }
                sizes[n] = min(140, max(44, value))
                model.heights = sizes
            } else {
                guard n < (model.cells?.first?.count ?? 0) else { return }
                var sizes = (0..<columns).map { model.columnWidth($0) }
                sizes[n] = min(320, max(90, value))
                model.widths = sizes
            }
        }
        return Capsule().fill(Color.accentColor)
            .frame(width: vertical ? 21 : 4, height: vertical ? 4 : 21)
            .frame(width: vertical ? 44 : 26, height: vertical ? 16 : 44).contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { gesture in
                if dragStart == nil { dragStart = start }
                set((dragStart ?? start) + Int(vertical ? gesture.translation.height : gesture.translation.width))
            }.onEnded { _ in dragStart = nil })
            .accessibilityLabel(vertical ? Text("Row height") : Text("Column width"))
            .accessibilityValue(Text(verbatim: String(start)))
            .accessibilityAdjustableAction { direction in set(start + (direction == .increment ? 10 : -10)) }
    }

    private func columnMenu(_ column: Int) -> some View {
        let letter = String("ABCDEF".dropFirst(column).prefix(1))
        return HStack(spacing: 0) {
        Menu {
            Button("Column color", systemImage: "paintpalette") { focus = nil; painting = .column(column) }
            Button("Move left", systemImage: "arrow.left") { edit(.swapColumns(column, column - 1)) }.disabled(column == 0)
            Button("Move right", systemImage: "arrow.right") { edit(.swapColumns(column, column + 1)) }.disabled(column + 1 >= columns)
            Button("Insert column left", systemImage: "arrow.left") { edit(.insertColumn(column)) }.disabled(columns >= 6)
            Button("Insert column right", systemImage: "arrow.right") { edit(.insertColumn(column + 1)) }.disabled(columns >= 6)
            Divider()
            Button("Sort ascending", systemImage: "arrow.up") { edit(.sort(column: column, ascending: true)) }
            Button("Sort descending", systemImage: "arrow.down") { edit(.sort(column: column, ascending: false)) }
            Divider()
            Button("Delete column", systemImage: "trash", role: .destructive) { edit(.removeColumn(column)) }.disabled(columns <= 1)
        } label: { handle(letter, width: CGFloat(model.columnWidth(column) - 26)) }
        .accessibilityLabel(Text(verbatim: String(localized: "Column") + " " + letter))
        resizeHandle(column, vertical: false)
        }
    }

    private func cell(row: Int, column: Int) -> some View {
        let name = String(localized: "Row") + " \(row + 1), " + String(localized: "Column") + " \(column + 1)"
        let binding = Binding<String>(get: {
            guard let grid = model.cells, grid.indices.contains(row), grid[row].indices.contains(column) else { return "" }
            return grid[row][column]
        }, set: { value in
            guard let grid = model.cells, grid.indices.contains(row), grid[row].indices.contains(column),
                  grid[row][column] != value else { return }
            prior = nil
            model.cells?[row][column] = value
        })
        let joined = model.merged(row, column)
        let width = model.columnWidth(column) + (joined ? 5 + model.columnWidth(column + 1) : 0)
        let fill = model.tableColor(row, column)
        let ink = Color(uiColor: Ink.foreground(on: fill))
        return HStack(spacing: 0) {
            TextField(name, text: binding, prompt: Text(verbatim: name).foregroundColor(ink.opacity(0.75)))
            .foregroundStyle(ink).tint(ink)
            .focused($focus, equals: row * 6 + column)
            .font(.body.weight(row == 0 && model.head ? .bold : .regular))
            .padding(.leading, 7)
            .accessibilityLabel(Text(verbatim: name))
            Menu { cellActions(row, column) } label: {
                Image(systemName: "ellipsis").foregroundStyle(ink).frame(width: 38, height: 44)
            }.buttonStyle(.borderless).accessibilityLabel("Cell options")
        }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(showGrid ? ink : .clear, style: StrokeStyle(lineWidth: 1, dash: [3,2])))
            .contextMenu { cellActions(row, column) }
            .frame(width: CGFloat(width), height: CGFloat(model.rowHeight(row)))
            .background(Color(uiColor: Ink.ui(fill)),
                        in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder private func cellActions(_ r: Int, _ c: Int) -> some View {
        if model.merged(r, c) {
            Button("Split cells", systemImage: "rectangle.split.2x1") { edit(.split(r,c)) }
        } else {
            Button("Merge right", systemImage: "rectangle") { edit(.merge(r,c)) }
                .disabled(c + 1 >= columns || model.merged(r, c + 1))
        }
        Button("Cell color", systemImage: "paintpalette") {
            focus = nil
            painting = .cell(r,c)
        }
    }
}
