import SwiftUI
import UIKit

struct SpellingPanel: View {
    @ObservedObject var controls: EditingControls
    @Environment(\.dismiss) private var dismiss
    @State private var spelling = GermanSpelling()
    @State private var issue: SpellingIssue?
    @State private var replacement = ""
    @State private var changed = false

    var body: some View {
        NavigationStack {
            Group {
                if !spelling.available {
                    ContentUnavailableView("German dictionary unavailable", systemImage: "text.book.closed",
                        description: Text("Add German under Settings, General, Keyboard, Keyboards and try again."))
                } else if let issue {
                    Form {
                        Section("Check this word") {
                            Text(verbatim: issue.word).font(.title2.bold()).textSelection(.enabled)
                            context(issue)
                        }
                        Section("Suggestions") {
                            if issue.suggestions.isEmpty { Text("No suggestion. Type your own correction.") }
                            ForEach(issue.suggestions, id: \.self) { guess in
                                Button { replacement = guess } label: {
                                    HStack {
                                        Text(verbatim: guess)
                                        Spacer()
                                        if replacement == guess { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        }
                        Section {
                            TextField("Correction", text: $replacement)
                                .autocorrectionDisabled().textInputAutocapitalization(.never)
                            Button("Replace and continue", systemImage: "checkmark.circle") {
                                let value = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
                                if controls.correct(issue, to: value) {
                                    scan(issue.range.location + value.utf16.count)
                                } else { changed = true }
                            }
                            .disabled(replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || replacement == issue.word)
                            Button("Skip once", systemImage: "forward.end") { scan(NSMaxRange(issue.range)) }
                        }
                    }
                } else {
                    ContentUnavailableView {
                        Label("Check complete", systemImage: "checkmark.circle")
                    } description: {
                        Text("No further matches in the body text.")
                    } actions: {
                        Button("Check again") { scan(0) }.buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("German spelling")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
            .onAppear { scan(0) }
            .alert("The text changed. Please check again.", isPresented: $changed) {
                Button("OK") { scan(0) }
            }
        }
    }

    private func scan(_ offset: Int) {
        issue = spelling.next(in: controls.view?.textStorage.string ?? "", from: offset)
        replacement = issue?.suggestions.first ?? ""
        if let issue { controls.show(issue.range) }
    }

    private func context(_ issue: SpellingIssue) -> some View {
        let ns = (controls.view?.textStorage.string ?? "") as NSString
        let first = max(0, issue.range.location - 55)
        let end = min(ns.length, NSMaxRange(issue.range) + 55)
        let excerpt = end > first ? ns.substring(with: ns.rangeOfComposedCharacterSequences(for:
            NSRange(location: first, length: end - first))) : ""
        return Text(verbatim: excerpt).foregroundStyle(.secondary)
    }
}

struct CommentsPanel: View {
    @ObservedObject var controls: EditingControls
    let compose: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var notes: [Annotation] = []
    @State private var draft: Annotation?
    @State private var message = ""
    @State private var problem = false
    @State private var showResolved = false
    @State private var removing: Annotation?

    var body: some View {
        NavigationStack {
            Group {
                if let draft {
                    Form {
                        Section("Selected passage") {
                            Text(verbatim: draft.quote).foregroundStyle(.secondary).lineLimit(5)
                        }
                        Section("Comment") {
                            TextField("Write a comment", text: $message, axis: .vertical)
                                .lineLimit(3...10)
                        }
                        Button("Save comment", systemImage: "checkmark") {
                            var updated = draft.note
                            updated.body = message.trimmingCharacters(in: .whitespacesAndNewlines)
                            if update(draft, with: updated) {
                                if compose { dismiss() } else { self.draft = nil }
                            }
                        }
                        .keyboardShortcut("s")
                        .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } else if compose {
                    ContentUnavailableView("Select text first", systemImage: "text.cursor",
                        description: Text("Select a passage within one paragraph, avoiding objects and existing comments."))
                } else {
                    List {
                        Section {
                            Toggle("Show resolved comments", isOn: $showResolved)
                        }
                        let shown = notes.filter { showResolved || !$0.note.resolved }
                        if shown.isEmpty {
                            Text("No comments in this view. Select some text and choose New comment.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(shown) { item in card(item) }
                    }
                }
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if draft != nil {
                        Button("Cancel") {
                            if compose { dismiss() } else { draft = nil }
                        }.keyboardShortcut(.cancelAction)
                    } else {
                        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                    }
                }
            }
            .onAppear {
                reload()
                if compose { prepare() }
            }
            .alert("The text changed. Please check again.", isPresented: $problem) {
                Button("OK") { dismiss() }
            }
            .confirmationDialog("Delete this comment?", isPresented: Binding(
                get: { removing != nil }, set: { if !$0 { removing = nil } }
            ), titleVisibility: .visible, presenting: removing) { item in
                Button("Delete comment", role: .destructive) { _ = update(item, with: nil) }
            }
        }
    }

    private func card(_ item: Annotation) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(item.note.author, systemImage: "person.crop.circle")
                    Spacer()
                    if item.note.resolved { Label("Resolved", systemImage: "checkmark.circle") }
                }.font(.caption.bold()).foregroundStyle(.secondary)
                Button {
                    controls.show(item.range)
                    dismiss()
                } label: {
                    Text(verbatim: "„" + item.quote + "“").lineLimit(3).multilineTextAlignment(.leading)
                }.buttonStyle(.borderless)
                Text(verbatim: item.note.body).textSelection(.enabled)
                HStack {
                    Button("Edit") { draft = item; message = item.note.body }
                    Spacer()
                    Button {
                        var note = item.note
                        note.resolved.toggle()
                        _ = update(item, with: note)
                    } label: {
                        if item.note.resolved { Text("Reopen") } else { Text("Resolve") }
                    }
                    Spacer()
                    Button("Delete comment", systemImage: "trash", role: .destructive) { removing = item }
                        .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                }.buttonStyle(.borderless)
            }.padding(.top, 6)
        }
    }

    private func prepare() {
        guard let view = controls.view else { return }
        let range = controls.commentSelection
        guard range.length > 0, NSMaxRange(range) <= view.textStorage.length,
              !notes.contains(where: { NSIntersectionRange($0.range, range).length > 0 }) else { return }
        let quote = (view.textStorage.string as NSString).substring(with: range)
        guard !quote.contains("\u{fffc}"), !quote.contains(where: { $0.isNewline }) else { return }
        draft = Annotation(range: range, quote: quote, note: ReviewNote(body: ""))
    }

    private func reload() {
        if let view = controls.view { notes = Annotation.all(in: view.textStorage) }
    }

    private func update(_ item: Annotation, with note: ReviewNote?) -> Bool {
        guard controls.annotate(item.range, quote: item.quote, note: note) else {
            problem = true
            return false
        }
        reload()
        return true
    }
}
