import SwiftUI
import CryptoKit

// Three opt-in snapshots per local document URL. Never list or upload paths.
actor RecoveryStore {
    static let shared = RecoveryStore()
    let folder: URL

    init(folder: URL = URL.applicationSupportDirectory.appendingPathComponent("Recovery", isDirectory: true)) {
        self.folder = folder
    }

    private func destination(_ file: URL, version: Int = 0) -> URL {
        let id = SHA256.hash(data: Data(file.standardizedFileURL.path.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(version == 0 ? id : id + "-\(version)").appendingPathExtension("rtf")
    }

    func save(_ source: RichDocument, file: URL) throws {
        guard source.text.length > 0 else { return }
        let bytes = try ObjectArchive.write(source, snapshot: true)
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var location = folder
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try location.setResourceValues(flags)
        if let latest = try? Data(contentsOf: destination(file)), latest == bytes { return }
        // Returning to the previous version should keep the oldest distinct copy.
        let previous = destination(file, version: 1)
        if FileManager.default.fileExists(atPath: previous.path) {
            let data = try Data(contentsOf: previous)
            if data != bytes {
                try data.write(to: destination(file, version: 2), options: [.atomic, .completeFileProtection])
            }
        }
        let current = destination(file)
        if FileManager.default.fileExists(atPath: current.path) {
            try Data(contentsOf: current).write(to: previous, options: [.atomic, .completeFileProtection])
        }
        try bytes.write(to: destination(file), options: [.atomic, .completeFileProtection])
    }

    func read(_ file: URL, version: Int = 0) throws -> RichDocument {
        try RichDocument(rtf: Data(contentsOf: destination(file, version: version)))
    }

    func clear() throws {
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
    }
}

struct RecoveryMenu: View {
    let controls: EditingControls
    let file: URL?
    @AppStorage("wordcraft.automaticBackups") private var automatic = false
    @State private var revision = 0
    @State private var issue: String?
    @State private var clear = false
    @State private var available = false
    @State private var restored: RichDocument?
    @State private var saving = false

    private func restoreButton(_ name: LocalizedStringKey, _ n: Int) -> some View {
        Button(name) {
            guard let file else { return }
            Task {
                do { restored = try await RecoveryStore.shared.read(file, version: n) }
                catch { issue = String(localized: "No readable backup for this document.") }
            }
        }
    }

    var body: some View {
        Menu {
            Toggle("Automatic local backups", isOn: $automatic)
            Text("Up to three different local copies per file path. Moving or renaming the file changes its path.")
            Button("Back up now") { revision += 1 }.disabled(file == nil || (controls.view?.textStorage.length ?? 0) == 0 || saving)
            Menu("Restore backup") {
                restoreButton("Latest copy", 0)
                restoreButton("Previous copy", 1)
                restoreButton("Oldest copy", 2)
            }.disabled(file == nil || saving)
            Button("Delete all local backups", role: .destructive) { clear = true }
        } label: { Label("Recovery", systemImage: "clock.arrow.circlepath") }
        .onDisappear { revision = 0 }
        .task(id: revision) {
            guard revision > 0, let file, let view = controls.view else { return }
            saving = true
            defer { saving = false }
            do {
                try await RecoveryStore.shared.save(RichDocument(text: view.attributedText, layout: controls.layout), file: file)
                available = true
            } catch { if !Task.isCancelled { issue = String(localized: "Backup failed.") } }
        }
        .alert("Backup saved", isPresented: $available) { Button("OK", role: .cancel) {} }
        .alert("Delete all local backups?", isPresented: $clear) {
            Button("Cancel", role: .cancel) {}
            Button("Delete all local backups", role: .destructive) {
                automatic = false
                Task {
                    do { try await RecoveryStore.shared.clear() }
                    catch { issue = String(localized: "Could not delete the backups.") }
                }
            }
        }
        .alert("Restore backup?", isPresented: Binding(get: { restored != nil }, set: { if !$0 { restored = nil } }),
               presenting: restored) { snapshot in
            Button("Cancel", role: .cancel) {}
            Button("Restore backup", role: .destructive) {
                if let view = controls.view {
                    controls.restoreSnapshot(snapshot)
                    view.layoutIfNeeded()
                }
            }
        } message: { snapshot in
            Text(verbatim: String(localized: "Replace the open document with this copy?") + "\n" + String(snapshot.text.string.prefix(120)))
        }
        .alert("Document Error", isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(verbatim: issue ?? "") }
    }
}

extension EditingControls {
    func restoreSnapshot(_ snapshot: RichDocument) {
        guard let view, view.isEditable, view.markedTextRange == nil else { return }
        selectedObject = nil
        let previous = RichDocument(text: view.attributedText, layout: layout)
        view.undoManager?.registerUndo(withTarget: self) { $0.restoreSnapshot(previous) }
        layout = snapshot.layout
        view.textStorage.setAttributedString(snapshot.text)
        view.selectedRange = NSRange(location: 0, length: 0)
        view.delegate?.textViewDidChange?(view)
        (view as? PaperTextView)?.invalidatePages()
        refresh()
    }
}
