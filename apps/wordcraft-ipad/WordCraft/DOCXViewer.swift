import QuickLook
import SwiftUI
import UniformTypeIdentifiers

// Quick Look needs a local URL. Use the same immutable snapshot for preview
// and conversion, even if a cloud provider changes or evicts the original.
final class DOCXPreviewFile: Sendable {
    let url: URL

    init(_ source: DOCXCopy) throws {
        guard !source.data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("docx")
        try source.data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

private struct OriginalPreview: UIViewControllerRepresentable {
    let file: DOCXPreviewFile

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let file: DOCXPreviewFile

        init(file: DOCXPreviewFile) { self.file = file }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            file.url as NSURL
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(file: file) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
}

struct DOCXViewer: View {
    let source: DOCXCopy
    let fileURL: URL?
    @State private var preview: DOCXPreviewFile?
    @State private var previewError: String?
    @State private var confirmCopy = false
    @State private var converting = false
    @State private var saving = false
    @State private var converted: RichDocument?
    @State private var notice: Notice?
    @State private var showTests = false
    @State private var desktop: DesktopInput?

    private struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    @ViewBuilder private var actions: some View {
        Button("Edit DOCX in PC mode", systemImage: "desktopcomputer") {
            desktop = DesktopInput(copy: source, url: fileURL)
        }.buttonStyle(.borderedProminent).frame(minHeight: 44)
        Button("RTF copy", systemImage: "doc.badge.plus") { confirmCopy = true }
            .buttonStyle(.bordered)
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(converting || saving)
            .frame(minHeight: 44)
    }

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Label("DOCX · Read only", systemImage: "lock").fixedSize()
                    Spacer()
                    actions.fixedSize()
                }
                VStack(alignment: .leading) {
                    Label("DOCX · Read only", systemImage: "lock")
                    actions
                }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
            .confirmationDialog("Save an editable RTF copy?", isPresented: $confirmCopy,
                                titleVisibility: .visible) {
                Button("Save RTF copy…") { converting = true }
            } message: {
                Text("The original stays unchanged. Check diagrams, images and page breaks in the copy.")
            }
            Divider()
            if let preview {
                OriginalPreview(file: preview)
            } else if let previewError {
                ContentUnavailableView {
                    Label("Preview unavailable", systemImage: "doc.badge.ellipsis")
                } description: {
                    Text(verbatim: previewError)
                }
            } else {
                ProgressView("Opening preview…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color(red: 0.10, green: 0.26, blue: 0.49), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Test checklist 8.0", systemImage: "checklist") { showTests = true }
                    .labelStyle(.iconOnly).help("Test checklist 8.0")
            }
        }
        .sheet(isPresented: $showTests) { TestChecklist(version: .desktop) }
        .fullScreenCover(item: $desktop) { DesktopEditor(input: $0) }
        .overlay {
            if converting {
                ProgressView("Converting document…").padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .task {
            guard preview == nil else { return }
            do {
                let file = try await Task.detached(priority: .userInitiated) { [source] in
                    try DOCXPreviewFile(source)
                }.value
                guard !Task.isCancelled else { return }
                if QLPreviewController.canPreview(file.url as NSURL) {
                    preview = file
                } else {
                    previewError = String(localized: "Try creating an editable copy.")
                }
            } catch {
                previewError = DocumentExchange.message(for: error)
            }
        }
        .task(id: converting) {
            guard converting else { return }
            defer { converting = false }
            do {
                let copy = try await Task.detached(priority: .userInitiated) { [source] in
                    try DocumentExchange.editableCopy(of: source)
                }.value
                guard !Task.isCancelled else { return }
                converted = copy
                saving = true
            } catch {
                if !Task.isCancelled { report(error) }
            }
        }
        .fileExporter(isPresented: $saving, document: converted, contentType: .rtf,
                      defaultFilename: (fileURL?.deletingPathExtension().lastPathComponent ?? "WordCraft")
                        + String(localized: "-Copy")) { result in
            converted = nil
            switch result {
            case .success(let url):
                notice = Notice(title: String(localized: "RTF copy saved"),
                                message: url.lastPathComponent + "\n\n" +
                                    String(localized: "Close the preview and open the saved copy in WordCraft to edit it."))
            case .failure(let error):
                report(error)
            }
        }
        .alert(item: $notice) { item in
            Alert(title: Text(verbatim: item.title), message: Text(verbatim: item.message),
                  dismissButton: .default(Text("OK")))
        }
    }

    private func report(_ error: Error) {
        if let message = DocumentExchange.message(for: error) {
            notice = Notice(title: String(localized: "Document Error"), message: message)
        }
    }
}
