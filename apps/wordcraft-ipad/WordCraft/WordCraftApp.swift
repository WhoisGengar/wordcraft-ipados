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

private struct DocumentEditor: View {
    @Binding var document: RichDocument
    let fileURL: URL?
    @StateObject private var editing = EditingControls()
    @State private var choosingFile = false
    @State private var exportCopy: DOCXCopy?
    @State private var showingExporter = false
    @State private var converting = false
    @State private var failure: String?
    @State private var confirmImport = false
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        RichEditor(document: $document, controls: editing)
            .frame(maxWidth: 820)
            .background(.white)
            .shadow(color: .black.opacity(0.10), radius: 5, y: 2)
            .padding(width == .regular ? 20 : 0)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .disabled(converting)
            .overlay {
                if converting {
                    ProgressView("Converting document…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Bold", systemImage: "bold") { editing.bold() }
                        .keyboardShortcut("b")
                        .accessibilityAddTraits(editing.isBold ? .isSelected : [])
                        .tint(editing.isBold ? .accentColor : .primary)
                    Button("Italic", systemImage: "italic") { editing.italic() }
                        .keyboardShortcut("i")
                        .accessibilityAddTraits(editing.isItalic ? .isSelected : [])
                        .tint(editing.isItalic ? .accentColor : .primary)
                    Button("Underline", systemImage: "underline") { editing.underline() }
                        .keyboardShortcut("u")
                        .accessibilityAddTraits(editing.isUnderlined ? .isSelected : [])
                        .tint(editing.isUnderlined ? .accentColor : .primary)
                    Spacer()
                    Button("Find", systemImage: "magnifyingglass") { editing.find() }
                        .keyboardShortcut("f")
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
                        Text("Import into a blank document. Complex layouts and embedded objects may change.")
                    }
                    .disabled(converting)
                }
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
