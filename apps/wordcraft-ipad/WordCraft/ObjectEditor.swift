import SwiftUI
import UniformTypeIdentifiers
import PhotosUI

struct ObjectTarget: Equatable, Identifiable {
    let id: Int
    let model: DocumentObject
}

private struct Draft: Identifiable {
    let id = UUID()
    let target: ObjectTarget?
    let model: DocumentObject
}

struct ObjectTools: View {
    @ObservedObject var controls: EditingControls
    @State private var draft: Draft?
    @State private var showingBands = false
    @State private var picking = false
    @State private var library = false
    @State private var photo: PhotosPickerItem?
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        Button("Table", systemImage: "tablecells") {
            draft = Draft(target: nil, model: .newTable)
        }
        .keyboardShortcut("t", modifiers: [.command, .option])
        Menu {
            Button("From Files", systemImage: "folder") { picking = true }
            Button("From Photos", systemImage: "photo.on.rectangle") { library = true }
        } label: { Label("Picture", systemImage: "photo") }
        .disabled(loading)
        .photosPicker(isPresented: $library, selection: $photo, matching: .images)
        .onChange(of: photo) { _, value in
            guard let value else { return }
            load {
                guard let data = try await value.loadTransferable(type: Data.self) else { throw ArchiveError.object }
                return data
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image]) { result in
            load {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 50 * 1024 * 1024 {
                    throw ArchiveError.size
                }
                return try Data(contentsOf: url, options: .mappedIfSafe)
            }
        }
        if loading { ProgressView() }
        Menu {
            let objects = controls.objects()
            if objects.isEmpty { Text("No tables or pictures yet") }
            ForEach(Array(objects.enumerated()), id: \.element.id) { index, target in
                let model = target.model
                let title = model.cells != nil ? String(localized: "Table") : String(localized: "Picture")
                Button {
                    draft = Draft(target: target, model: model)
                } label: {
                    Text(verbatim: "\(index + 1). \(title) · \(model.description.prefix(38))")
                }
            }
        } label: { Label("Edit object", systemImage: "pencil") }
        .sheet(item: $draft) { item in
            ObjectEditor(controls: controls, target: item.target, model: item.model)
        }
        Button("Header and footer", systemImage: "doc.text") { showingBands = true }
            .sheet(isPresented: $showingBands) { BandEditor(controls: controls, layout: controls.layout) }
            .alert("Document Error", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func load(_ read: @escaping @Sendable () async throws -> Data) {
        loading = true
        Task { @MainActor in
            defer { photo = nil; loading = false }
            do {
                let model = try await Task.detached(priority: .userInitiated) {
                    let data = try await read()
                    return try DocumentObject.photo(data)
                }.value
                draft = Draft(target: nil, model: model)
            } catch {
                self.error = DocumentExchange.message(for: error)
            }
        }
    }
}

private struct BandEditor: View {
    @ObservedObject var controls: EditingControls
    @State var layout: PageLayout
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("On every page") {
                    TextField("Header", text: $layout.header)
                    TextField("Footer", text: $layout.footer)
                    Toggle("Page numbers", isOn: $layout.numbered)
                }
                Text("Use one short line per field. Check the result in print preview.")
            }
            .navigationTitle("Header and footer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { controls.layout = layout; dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
        }
    }
}

private struct ObjectEditor: View {
    @ObservedObject var controls: EditingControls
    let target: ObjectTarget?
    @State var model: DocumentObject
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var remove = false
    @State private var preview: UIImage?

    var body: some View {
        NavigationStack {
            Form {
                if let cells = model.cells {
                    table(rows: cells.count, columns: cells.first?.count ?? 0)
                } else {
                    Section("Picture width") {
                        HStack {
                            Slider(value: Binding(get: { Double(model.percent) }, set: { model.percent = Int($0) }),
                                   in: 10...100, step: 1)
                                .accessibilityLabel("Picture width")
                            Text(verbatim: "\(model.percent) %").monospacedDigit()
                        }
                        TextField("Picture description", text: $model.alt)
                    }
                    if let preview {
                        GeometryReader { area in
                            Image(uiImage: preview).resizable().scaledToFit()
                                .frame(width: area.size.width * CGFloat(model.percent) / 100, height: area.size.height)
                                .accessibilityLabel(Text(verbatim: model.description))
                        }.frame(height: 230)
                    }
                }
                if target != nil {
                    Button("Remove object", role: .destructive) { remove = true }
                }
            }
            .task {
                if let data = model.picture { preview = DocumentObject.thumbnail(data, limit: 600) }
            }
            .navigationTitle(model.cells != nil ? String(localized: "Table") : String(localized: "Picture"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { save(model) }.keyboardShortcut("s")
                }
            }
            .confirmationDialog("Remove object?", isPresented: $remove, titleVisibility: .visible) {
                Button("Remove object", role: .destructive) { save(nil) }
            }
            .alert("Document Error", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    private func save(_ value: DocumentObject?) {
        do {
            try controls.put(value, replacing: target)
            dismiss()
        } catch { self.error = DocumentExchange.message(for: error) }
    }

    @ViewBuilder private func table(rows: Int, columns: Int) -> some View {
        Section {
            Stepper(value: Binding(get: { rows }, set: { resize(rows: $0, columns: columns) }), in: 1...10) {
                HStack { Text("Rows"); Text(verbatim: String(rows)) }
            }
            Stepper(value: Binding(get: { columns }, set: { resize(rows: rows, columns: $0) }), in: 1...6) {
                HStack { Text("Columns"); Text(verbatim: String(columns)) }
            }
            Toggle("Emphasize first row", isOn: $model.head)
        } footer: {
            Text("Reducing the size removes the last rows or columns when you apply the change.")
        }
        Section("Cell contents") {
            ScrollView(.horizontal) {
                VStack(spacing: 5) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: 5) {
                            ForEach(0..<columns, id: \.self) { c in
                                cell(row: r, column: c)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func cell(row: Int, column: Int) -> some View {
        let name = String(localized: "Row") + " \(row + 1), " + String(localized: "Column") + " \(column + 1)"
        let binding = Binding<String>(get: {
            guard let grid = model.cells, grid.indices.contains(row), grid[row].indices.contains(column) else { return "" }
            return grid[row][column]
        }, set: { value in
            guard let grid = model.cells, grid.indices.contains(row), grid[row].indices.contains(column) else { return }
            model.cells?[row][column] = value
        })
        return TextField(name, text: binding)
            .font(.body.weight(row == 0 && model.head ? .bold : .regular))
            .frame(width: 149, height: 44).padding(.horizontal, 8)
            .background(row == 0 && model.head ? Color.accentColor.opacity(0.13) : Color(uiColor: .secondarySystemFill),
                        in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel(Text(verbatim: name))
    }

    private func resize(rows: Int, columns: Int) {
        guard let old = model.cells else { return }
        var grid = Array(repeating: Array(repeating: "", count: columns), count: rows)
        for r in 0..<min(rows, old.count) {
            for c in 0..<min(columns, old[r].count) { grid[r][c] = old[r][c] }
        }
        model.cells = grid
    }
}
