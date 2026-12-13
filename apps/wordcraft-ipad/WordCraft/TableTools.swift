import SwiftUI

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
    @State private var dragStart: Int?
    @State private var prior: DocumentObject?
    @State private var lastEdit: DocumentObject?
    @FocusState private var focus: Int?

    var body: some View {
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
                ColorPicker("Border color", selection: Binding(get: { Color(uiColor: Ink.ui(model.stroke ?? "A6BAD1")) },
                    set: { model.stroke = Ink.hex(UIColor($0)) }), supportsOpacity: false)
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
        let key = "\(row):\(column)"
        let joined = model.merged(row, column)
        let width = model.columnWidth(column) + (joined ? 5 + model.columnWidth(column + 1) : 0)
        let fill = model.fills?[key].map { Color(uiColor: Ink.ui($0)).opacity(0.35) }
        return HStack(spacing: 0) {
            TextField(name, text: binding)
            .focused($focus, equals: row * 6 + column)
            .font(.body.weight(row == 0 && model.head ? .bold : .regular))
            .padding(.leading, 7)
            .accessibilityLabel(Text(verbatim: name))
            Menu { cellActions(row, column, key) } label: {
                Image(systemName: "ellipsis").frame(width: 32, height: 44)
            }.buttonStyle(.borderless).accessibilityLabel("Cell options")
        }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(showGrid ? Color.secondary : .clear, style: StrokeStyle(lineWidth: 1, dash: [3,2])))
            .contextMenu { cellActions(row, column, key) }
            .frame(width: CGFloat(width), height: CGFloat(model.rowHeight(row)))
            .background(fill ?? (row == 0 && model.head ? Color.accentColor.opacity(0.13) : Color(uiColor: .secondarySystemFill)),
                        in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder private func cellActions(_ r: Int, _ c: Int, _ key: String) -> some View {
        if model.merged(r, c) {
            Button("Split cells", systemImage: "rectangle.split.2x1") { edit(.split(r,c)) }
        } else {
            Button("Merge right", systemImage: "rectangle") { edit(.merge(r,c)) }
                .disabled(c + 1 >= columns || model.merged(r, c + 1))
        }
        Menu("Cell color") {
            Button("Automatic") { model.fills?[key] = nil }
            ForEach(Ink.standard + ["D9E2F3", "FFF2CC", "E2EFDA"], id: \.self) { hex in
                Button {
                    if model.fills == nil { model.fills = [:] }
                    model.fills?[key] = hex
                } label: { Label("#" + hex, systemImage: "circle.fill").tint(Color(uiColor: Ink.ui(hex))) }
            }
        }
    }
}
