import SwiftUI
import UniformTypeIdentifiers

@main
struct WordCraftApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: RichDocument()) { file in
            DocumentEditor(document: file.$document, fileURL: file.fileURL)
        }
        .environment(\.locale, Locale(identifier: "de"))
    }
}

struct DocumentEditor: View {
    @Binding var document: RichDocument
    let fileURL: URL?
    @StateObject private var editing = EditingControls()
    @State private var statistics = false
    @State private var previewing = false
    @State private var choosingFile = false
    @State private var exportCopy: DOCXCopy?
    @State private var showingExporter = false
    @State private var converting = false
    @State private var failure: String?
    @State private var confirmImport = false

    var body: some View {
        VStack(spacing: 0) {
            EditorRibbon(controls: editing, statistics: $statistics, previewing: $previewing)
                .fixedSize(horizontal: false, vertical: true)
            GeometryReader { area in
                let paper = editing.paged ? editing.layout : nil
                let width = paper.map { $0.bounds.width + 2 * PaperTextView.edge } ?? area.size.width
                let scale = paper == nil ? 1 : max(0.1, min(1.15, area.size.width / width))
                RichEditor(document: $document, controls: editing, paper: paper)
                    .frame(width: width, height: area.size.height / scale)
                    .scaleEffect(scale)
                    .position(x: area.size.width / 2, y: area.size.height / 2)
            }
            .clipped()
            .background(Color(white: 0.925))
            EditorStatus(text: document.text.string, controls: editing, statistics: $statistics)
        }
            .onAppear { editing.layout = document.layout }
            .onChange(of: editing.layout) { _, layout in
                if document.layout != layout { document.layout = layout }
            }
            .onChange(of: document.layout) { _, layout in
                if editing.layout != layout { editing.layout = layout }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color(red: 0.10, green: 0.26, blue: 0.49), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .disabled(converting)
            .overlay {
                if converting {
                    ProgressView("Converting document…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("PDF", systemImage: "doc.richtext") { previewing = true }
                        .labelStyle(.titleOnly)
                        .accessibilityLabel("PDF and print preview")
                        .help("PDF and print preview")
                        .keyboardShortcut("p")
                        .disabled(converting)
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu("DOCX") {
                        Button("Import DOCX…", systemImage: "doc.badge.plus") {
                            confirmImport = true
                        }
                        .disabled(document.text.length > 0)
                        Button("Export DOCX Copy…", systemImage: "square.and.arrow.up") {
                            let snapshot = document
                            convert({ try DocumentExchange.export(snapshot) }) { copy in
                                exportCopy = copy
                                showingExporter = true
                            }
                        }
                        .keyboardShortcut("e", modifiers: [.command, .shift])
                        Text("Use DOCX or PDF to share tables and pictures.")
                        Text("Import into a blank document. Complex layouts and embedded objects may change.")
                    }
                    .disabled(converting)
                }
            }
            .fullScreenCover(isPresented: $previewing) {
                PagePreview(source: document, filename: fileURL?.deletingPathExtension().lastPathComponent ?? "WordCraft",
                            layout: $editing.layout)
            }
            .confirmationDialog("Import DOCX as an editable RTF copy?", isPresented: $confirmImport,
                                titleVisibility: .visible) {
                Button("Choose DOCX…") { choosingFile = true }
            } message: {
                Text("The original stays in Files. Complex formatting, images and comments may be lost in the copy.")
            }
            .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.wordCraftDOCX]) { result in
                switch result {
                case .success(let url):
                    convert({ try DocumentExchange.readCopy(from: url) }) { imported in
                        guard document.text.length == 0 else {
                            failure = String(localized: "Import requires a blank document.")
                            return
                        }
                        document = imported
                    }
                case .failure(let error):
                    failure = DocumentExchange.message(for: error)
                }
            }
            .fileExporter(isPresented: $showingExporter, document: exportCopy, contentType: .wordCraftDOCX,
                          defaultFilename: (fileURL?.deletingPathExtension().lastPathComponent ?? "WordCraft") + String(localized: "-Copy")) { result in
                exportCopy = nil
                if case .failure(let error) = result { failure = DocumentExchange.message(for: error) }
            }
            .alert("Document Error", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
    }

    private func convert<Value: Sendable>(
        _ operation: @escaping @Sendable () throws -> Value,
        onSuccess: @escaping (Value) -> Void
    ) {
        converting = true
        Task { @MainActor in
            defer { converting = false }
            do {
                let result = try await Task.detached(priority: .userInitiated, operation: operation).value
                onSuccess(result)
            } catch {
                failure = DocumentExchange.message(for: error)
            }
        }
    }
}
