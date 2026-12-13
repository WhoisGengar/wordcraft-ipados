import SwiftUI

enum TableChange {
    case insertRow(Int), removeRow(Int), insertColumn(Int), removeColumn(Int)
    case sort(column: Int, ascending: Bool)
}

extension DocumentObject {
    @discardableResult
    mutating func editTable(_ change: TableChange) -> Bool {
        guard var grid = cells, let width = grid.first?.count, grid.allSatisfy({ $0.count == width }) else { return false }
        switch change {
        case .insertRow(let row):
            guard grid.count < 10, (0...grid.count).contains(row) else { return false }
            grid.insert(Array(repeating: "", count: width), at: row)
        case .removeRow(let row):
            guard grid.count > 1, grid.indices.contains(row) else { return false }
            grid.remove(at: row)
        case .insertColumn(let column):
            guard width < 6, (0...width).contains(column) else { return false }
            for index in grid.indices { grid[index].insert("", at: column) }
        case .removeColumn(let column):
            guard width > 1, (0..<width).contains(column) else { return false }
            for index in grid.indices { grid[index].remove(at: column) }
        case .sort(let column, let ascending):
            guard (0..<width).contains(column) else { return false }
            let start = head ? 1 : 0
            let locale = Locale(identifier: "de_DE")
            let rows = grid.dropFirst(start).sorted { left, right in
                let a = left[column].trimmingCharacters(in: .whitespacesAndNewlines)
                let b = right[column].trimmingCharacters(in: .whitespacesAndNewlines)
                if a.isEmpty || b.isEmpty { return !a.isEmpty && b.isEmpty }
                let order = a.compare(b, options: [.caseInsensitive, .numeric], range: nil, locale: locale)
                return ascending ? order == .orderedAscending : order == .orderedDescending
            }
            grid.replaceSubrange(start..., with: rows)
        }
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
                                cell(row: row, column: column)
                            }
                        }
                    }
                }
                .padding(.bottom, 6)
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
        Menu {
            Button("Insert row above", systemImage: "arrow.up") { edit(.insertRow(row)) }.disabled(rows >= 10)
            Button("Insert row below", systemImage: "arrow.down") { edit(.insertRow(row + 1)) }.disabled(rows >= 10)
            Button("Delete row", systemImage: "trash", role: .destructive) { edit(.removeRow(row)) }.disabled(rows <= 1)
        } label: { handle(String(row + 1), width: 56) }
        .accessibilityLabel(Text(verbatim: String(localized: "Row") + " \(row + 1)"))
    }

    private func columnMenu(_ column: Int) -> some View {
        let letter = String("ABCDEF".dropFirst(column).prefix(1))
        return Menu {
            Button("Insert column left", systemImage: "arrow.left") { edit(.insertColumn(column)) }.disabled(columns >= 6)
            Button("Insert column right", systemImage: "arrow.right") { edit(.insertColumn(column + 1)) }.disabled(columns >= 6)
            Divider()
            Button("Sort ascending", systemImage: "arrow.up") { edit(.sort(column: column, ascending: true)) }
            Button("Sort descending", systemImage: "arrow.down") { edit(.sort(column: column, ascending: false)) }
            Divider()
            Button("Delete column", systemImage: "trash", role: .destructive) { edit(.removeColumn(column)) }.disabled(columns <= 1)
        } label: { handle(letter, width: 165) }
        .accessibilityLabel(Text(verbatim: String(localized: "Column") + " " + letter))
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
        return TextField(name, text: binding)
            .focused($focus, equals: row * 6 + column)
            .font(.body.weight(row == 0 && model.head ? .bold : .regular))
            .frame(width: 149, height: 44).padding(.horizontal, 8)
            .background(row == 0 && model.head ? Color.accentColor.opacity(0.13) : Color(uiColor: .secondarySystemFill),
                        in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel(Text(verbatim: name))
    }
}
