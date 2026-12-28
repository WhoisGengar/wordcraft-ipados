import SwiftUI
import UniformTypeIdentifiers

@main
struct WordCraftApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: RichDocument()) { file in
            DocumentEditor(document: file.$document, fileURL: file.fileURL)
        }
        .environment(\.locale, Locale(identifier: "de"))

        DocumentGroup(viewing: PDFCopy.self) { file in
            PencilPreview(file: file.document, url: file.fileURL)
                .id(file.fileURL)
        }
        .environment(\.locale, Locale(identifier: "de"))

        DocumentGroup(viewing: DOCXCopy.self) { file in
            DOCXViewer(source: file.document, fileURL: file.fileURL)
                .id(file.document.id)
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
    @State private var desktop: DesktopInput?
    @State private var exportCopy: DOCXCopy?
    @State private var workingCopy: WorkingCopy?
    @State private var savingCopy = false
    @State private var showingExporter = false
    @State private var converting = false
    @State private var failure: String?
    @State private var confirmImport = false
    @AppStorage("wordcraft.appearance") private var theme = 0
    @State private var replacingPhoto = false
    @State private var photoTarget: ObjectTarget?

    private var editorContent: some View {
        VStack(spacing: 0) {
            if !editing.focusMode { EditorRibbon(controls: editing, statistics: $statistics, previewing: $previewing)
                .fixedSize(horizontal: false, vertical: true) }
            RichEditor(document: $document, controls: editing, paper: editing.paged ? editing.layout : nil)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .background(Color(white: 0.925))
            if !editing.focusMode { EditorStatus(text: document.text.string, controls: editing, statistics: $statistics) }
        }
            .preferredColorScheme(theme == 0 ? nil : (theme == 1 ? .light : .dark))
            .toolbar(editing.focusMode ? .hidden : .visible, for: .navigationBar)
            .overlay(alignment: .topTrailing) {
                if editing.focusMode {
                    Button("Exit focus", systemImage: "arrow.down.right.and.arrow.up.left") { editing.focusMode = false }
                        .labelStyle(.iconOnly).buttonStyle(.bordered).background(.regularMaterial, in: Circle())
                        .padding().keyboardShortcut(.escape, modifiers: [])
                }
            }
            .onChange(of: editing.replaceImage) { _, target in
                guard let target else { return }
                photoTarget = target
                replacingPhoto = true
                editing.replaceImage = nil
            }
            .fileImporter(isPresented: $replacingPhoto, allowedContentTypes: [.image]) { result in
                guard let target = photoTarget else { return }
                photoTarget = nil
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url, options: .mappedIfSafe)
                    var model = try DocumentObject.photo(data)
                    model.percent = target.model.percent
                    model.placement = target.model.placement
                    model.left = target.model.left
                    model.top = target.model.top
                    try editing.put(model, replacing: target)
                } catch { failure = DocumentExchange.message(for: error) }
            }
    }

    private var documentSurface: some View {
        editorContent
            .onAppear { editing.layout = document.layout; editing.fileURL = fileURL }
            .onChange(of: fileURL) { _, url in editing.fileURL = url }
            .task(id: editing.backupRevision) {
                guard editing.backupRevision > 0, let fileURL else { return }
                do {
                    try await Task.sleep(for: .seconds(8))
                    guard UserDefaults.standard.bool(forKey: "wordcraft.automaticBackups") else { return }
                    try await RecoveryStore.shared.save(document, file: fileURL)
                } catch { if !Task.isCancelled { failure = String(localized: "Backup failed.") } }
            }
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
                        if editing.noteCount > 0 { Text("DOCX includes comments, even resolved ones.") }
                        Text("Use DOCX or PDF to share tables and pictures.")
                        Text("Import into a blank document. Complex layouts and embedded objects may change.")
                    }
                    .disabled(converting)
                }
            }
    }

    private var withDesktop: some View {
        documentSurface
            .fullScreenCover(item: $desktop) { DesktopEditor(input: $0) }
            .fileImporter(isPresented: $editing.chooseDesktop, allowedContentTypes: DesktopInput.types) { result in
                switch result {
                case .success(let url):
                    convert({ try DesktopInput(file: url) }) { desktop = $0 }
                case .failure(let error):
                    failure = DocumentExchange.message(for: error)
                }
            }
            .onChange(of: editing.openDesktop) { _, open in
                guard open else { return }
                editing.openDesktop = false
                let snapshot = document
                convert({ try DocumentExchange.export(snapshot) }) { copy in
                    desktop = DesktopInput(copy: copy, url: fileURL)
                }
            }
    }

    private var withPanels: some View {
        withDesktop
            .sheet(item: $editing.panel) { panel in
                switch panel {
                case .spelling: SpellingPanel(controls: editing)
                case .comments, .compose: CommentsPanel(controls: editing, compose: panel == .compose)
                case .info: DocumentInfo(source: document, fileURL: fileURL, controls: editing)
                case .pencilChecklist: TestChecklist(version: .pencil)
                case .desktopChecklist: TestChecklist(version: .desktop)
                case .openingChecklist: TestChecklist(version: .opening)
                case .colorsChecklist: TestChecklist(version: .colors)
                case .checklist: TestChecklist(version: .writer)
                case .tourChecklist: TestChecklist(version: .tour)
                case .previousChecklist: TestChecklist(version: .review)
                case .writingChecklist: TestChecklist(version: .writing)
                case .templates: TemplateGallery(controls: editing)
                case .navigation: DocumentNavigation(controls: editing)
                case .pages: DocumentNavigation(controls: editing, startOnPages: true)
                case .studioChecklist: TestChecklist(version: .studio)
                case .notes: NotePanel(controls: editing)
                case .presets: FormatGallery(controls: editing)
                case .paragraph: ParagraphOptions(controls: editing)
                case .borders: BorderPanel(controls: editing)
                case .bullets: ListLibrary(controls: editing, tab: 0)
                case .numbers: ListLibrary(controls: editing, tab: 1)
                case .outline: ListLibrary(controls: editing, tab: 2)
                case .gestureChecklist: TestChecklist(version: .gestures)
                }
            }
    }

    private var withCopies: some View {
        withPanels
            .onChange(of: editing.copyFormat) { _, value in
                guard let value else { return }
                workingCopy = WorkingCopy(source: document, format: value)
                savingCopy = true
                editing.copyFormat = nil
            }
            .fileExporter(isPresented: $savingCopy, document: workingCopy,
                          contentType: workingCopy?.format == .plain ? .plainText : .rtf,
                          defaultFilename: (fileURL?.deletingPathExtension().lastPathComponent ?? "WordCraft")
                            + (workingCopy?.format.suffix ?? "")) { result in
                workingCopy = nil
                if case .failure(let error) = result { failure = DocumentExchange.message(for: error) }
            }
            .sheet(item: $editing.objectDraft) { draft in
                ObjectEditor(controls: editing, target: draft.target, model: draft.model)
            }
            .fullScreenCover(isPresented: $previewing) {
                PagePreview(source: document, filename: fileURL?.deletingPathExtension().lastPathComponent ?? "WordCraft",
                            layout: $editing.layout)
            }
    }

    var body: some View {
        withCopies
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
                get: { self.failure != nil }, set: { visible in if !visible { self.failure = nil } }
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
