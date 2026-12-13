import SwiftUI
import UIKit

struct TestStep: Identifiable {
    let id: Int
    let title: String
    let detail: String
}

struct TestGroup: Identifiable {
    let title: String
    let items: [TestStep]
    var id: String { title }

    static let all = [
        TestGroup(title: String(localized: "Writing group 1"), items: [
            TestStep(id: 1, title: String(localized: "Writing title 1"), detail: String(localized: "Writing step 1")),
            TestStep(id: 2, title: String(localized: "Writing title 2"), detail: String(localized: "Writing step 2")),
            TestStep(id: 3, title: String(localized: "Writing title 3"), detail: String(localized: "Writing step 3")),
            TestStep(id: 4, title: String(localized: "Writing title 4"), detail: String(localized: "Writing step 4"))
        ]),
        TestGroup(title: String(localized: "Writing group 2"), items: [
            TestStep(id: 5, title: String(localized: "Writing title 5"), detail: String(localized: "Writing step 5")),
            TestStep(id: 6, title: String(localized: "Writing title 6"), detail: String(localized: "Writing step 6")),
            TestStep(id: 7, title: String(localized: "Writing title 7"), detail: String(localized: "Writing step 7")),
            TestStep(id: 8, title: String(localized: "Writing title 8"), detail: String(localized: "Writing step 8"))
        ]),
        TestGroup(title: String(localized: "Writing group 3"), items: [
            TestStep(id: 9, title: String(localized: "Writing title 9"), detail: String(localized: "Writing step 9")),
            TestStep(id: 10, title: String(localized: "Writing title 10"), detail: String(localized: "Writing step 10")),
            TestStep(id: 11, title: String(localized: "Writing title 11"), detail: String(localized: "Writing step 11")),
            TestStep(id: 12, title: String(localized: "Writing title 12"), detail: String(localized: "Writing step 12"))
        ]),
        TestGroup(title: String(localized: "Writing group 4"), items: [
            TestStep(id: 13, title: String(localized: "Writing title 13"), detail: String(localized: "Writing step 13")),
            TestStep(id: 14, title: String(localized: "Writing title 14"), detail: String(localized: "Writing step 14")),
            TestStep(id: 15, title: String(localized: "Writing title 15"), detail: String(localized: "Writing step 15")),
            TestStep(id: 16, title: String(localized: "Writing title 16"), detail: String(localized: "Writing step 16"))
        ])
    ]

    static let previous = [
        TestGroup(title: String(localized: "Check group 1"), items: [
            TestStep(id: 1, title: String(localized: "Check title 1"), detail: String(localized: "Check step 1")),
            TestStep(id: 2, title: String(localized: "Check title 2"), detail: String(localized: "Check step 2")),
            TestStep(id: 3, title: String(localized: "Check title 3"), detail: String(localized: "Check step 3")),
            TestStep(id: 4, title: String(localized: "Check title 4"), detail: String(localized: "Check step 4"))
        ]),
        TestGroup(title: String(localized: "Check group 2"), items: [
            TestStep(id: 5, title: String(localized: "Check title 5"), detail: String(localized: "Check step 5")),
            TestStep(id: 6, title: String(localized: "Check title 6"), detail: String(localized: "Check step 6")),
            TestStep(id: 7, title: String(localized: "Check title 7"), detail: String(localized: "Check step 7"))
        ]),
        TestGroup(title: String(localized: "Check group 3"), items: [
            TestStep(id: 8, title: String(localized: "Check title 8"), detail: String(localized: "Check step 8")),
            TestStep(id: 9, title: String(localized: "Check title 9"), detail: String(localized: "Check step 9")),
            TestStep(id: 10, title: String(localized: "Check title 10"), detail: String(localized: "Check step 10")),
            TestStep(id: 11, title: String(localized: "Check title 11"), detail: String(localized: "Check step 11")),
            TestStep(id: 12, title: String(localized: "Check title 12"), detail: String(localized: "Check step 12"))
        ]),
        TestGroup(title: String(localized: "Check group 4"), items: [
            TestStep(id: 13, title: String(localized: "Check title 13"), detail: String(localized: "Check step 13")),
            TestStep(id: 14, title: String(localized: "Check title 14"), detail: String(localized: "Check step 14")),
            TestStep(id: 15, title: String(localized: "Check title 15"), detail: String(localized: "Check step 15")),
            TestStep(id: 16, title: String(localized: "Check title 16"), detail: String(localized: "Check step 16"))
        ])
    ]
}

struct TestProgress: Codable {
    enum Result: String, Codable { case passed, failed }
    var results: [Int: Result] = [:]
    var notes = ""

    mutating func mark(_ step: Int, _ result: Result) {
        results[step] = results[step] == result ? nil : result
    }

    var passed: Int { results.values.filter { $0 == .passed }.count }
    var total: Int { TestGroup.all.reduce(0) { $0 + $1.items.count } }

    var summary: String {
        String(passed) + " " + String(localized: "passed") + " · " +
        String(results.count - passed) + " " + String(localized: "with issues") + " · " +
        String(total - results.count) + " " + String(localized: "pending")
    }

    var report: String { report(previous: false) }

    func report(previous: Bool) -> String {
        var lines = [previous ? "WordCraft 1.2" : "WordCraft 1.6", summary]
        for group in (previous ? TestGroup.previous : TestGroup.all) {
            lines.append("\n" + group.title)
            for item in group.items {
                let sign = results[item.id].map { $0 == .passed ? "✓" : "✗" } ?? "–"
                lines.append("\(sign) \(item.id). \(item.title)")
            }
        }
        if !notes.isEmpty { lines.append("\n" + notes) }
        return lines.joined(separator: "\n")
    }
}

struct TestChecklist: View {
    @Environment(\.dismiss) private var dismiss
    let previous: Bool
    @AppStorage private var saved: Data

    init(previous: Bool = false) {
        self.previous = previous
        _saved = AppStorage(wrappedValue: Data(), previous ? "wordcraft.checklist.1.2" : "wordcraft.checklist.1.6")
    }
    @State private var progress = TestProgress()
    @State private var confirmReset = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: progress.summary).font(.headline).monospacedDigit()
                    ProgressView(value: Double(progress.results.count), total: Double(progress.total))
                    Text("Tap the check mark for success or the cross for an issue. Tap again to clear.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding()
                List {
                    ForEach(previous ? TestGroup.previous : TestGroup.all) { group in
                        Section {
                            ForEach(group.items) { item in
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(verbatim: "\(item.id). \(item.title)").font(.headline)
                                        Text(verbatim: item.detail).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 4)
                                    mark(item, .passed)
                                    mark(item, .failed)
                                }.padding(.vertical, 8)
                            }
                        } header: { Text(verbatim: group.title) }
                    }
                    Section("Feedback") {
                        TextField("Step number and observation", text: $progress.notes, axis: .vertical)
                            .lineLimit(3...10)
                        Button("Reset checklist", role: .destructive) { confirmReset = true }
                    }
                }
                Button {
                    UIPasteboard.general.string = progress.report(previous: previous)
                    copied = true
                } label: {
                    if copied { Label("Report copied", systemImage: "checkmark") }
                    else { Label("Copy report", systemImage: "doc.on.doc") }
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .padding()
            }
            .navigationTitle(previous ? String(localized: "Test checklist 1.2") : String(localized: "Test checklist 1.6"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
            .confirmationDialog("Clear checks and notes?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset checklist", role: .destructive) { progress = TestProgress() }
            }
            .onAppear { progress = (try? JSONDecoder().decode(TestProgress.self, from: saved)) ?? TestProgress() }
            .onChange(of: progress.results) { _, _ in persist() }
            .onChange(of: progress.notes) { _, _ in persist() }
        }
    }

    private func persist() {
        copied = false
        if let data = try? JSONEncoder().encode(progress) { saved = data }
    }

    private func mark(_ item: TestStep, _ result: TestProgress.Result) -> some View {
        let active = progress.results[item.id] == result
        let symbol = result == .passed ? "checkmark.circle" : "xmark.circle"
        let name = result == .passed ? String(localized: "Passed") : String(localized: "Issue")
        return Button {
            progress.mark(item.id, result)
        } label: {
            Image(systemName: active ? symbol + ".fill" : symbol)
                .font(.title2)
                .foregroundStyle(active ? (result == .passed ? Color.green : Color.red) : Color.secondary)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(verbatim: "\(item.id). \(item.title), " + name))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
