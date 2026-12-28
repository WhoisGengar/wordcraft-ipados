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

    static let pencil = [
        TestGroup(title: String(localized: "Pencil group 1"), items: [
            TestStep(id: 1, title: String(localized: "Pencil title 1"), detail: String(localized: "Pencil step 1")),
            TestStep(id: 2, title: String(localized: "Pencil title 2"), detail: String(localized: "Pencil step 2")),
            TestStep(id: 3, title: String(localized: "Pencil title 3"), detail: String(localized: "Pencil step 3")),
        ]),
        TestGroup(title: String(localized: "Pencil group 2"), items: [
            TestStep(id: 4, title: String(localized: "Pencil title 4"), detail: String(localized: "Pencil step 4")),
            TestStep(id: 5, title: String(localized: "Pencil title 5"), detail: String(localized: "Pencil step 5")),
            TestStep(id: 6, title: String(localized: "Pencil title 6"), detail: String(localized: "Pencil step 6")),
            TestStep(id: 7, title: String(localized: "Pencil title 7"), detail: String(localized: "Pencil step 7")),
        ]),
        TestGroup(title: String(localized: "Pencil group 3"), items: [
            TestStep(id: 8, title: String(localized: "Pencil title 8"), detail: String(localized: "Pencil step 8")),
            TestStep(id: 9, title: String(localized: "Pencil title 9"), detail: String(localized: "Pencil step 9")),
            TestStep(id: 10, title: String(localized: "Pencil title 10"), detail: String(localized: "Pencil step 10")),
            TestStep(id: 11, title: String(localized: "Pencil title 11"), detail: String(localized: "Pencil step 11")),
            TestStep(id: 12, title: String(localized: "Pencil title 12"), detail: String(localized: "Pencil step 12")),
        ]),
    ]

    static let desktop = [
        TestGroup(title: String(localized: "Desktop group 1"), items: [
            TestStep(id: 1, title: String(localized: "Desktop title 1"), detail: String(localized: "Desktop step 1")),
            TestStep(id: 2, title: String(localized: "Desktop title 2"), detail: String(localized: "Desktop step 2")),
            TestStep(id: 3, title: String(localized: "Desktop title 3"), detail: String(localized: "Desktop step 3")),
            TestStep(id: 4, title: String(localized: "Desktop title 4"), detail: String(localized: "Desktop step 4")),
        ]),
        TestGroup(title: String(localized: "Desktop group 2"), items: [
            TestStep(id: 5, title: String(localized: "Desktop title 5"), detail: String(localized: "Desktop step 5")),
            TestStep(id: 6, title: String(localized: "Desktop title 6"), detail: String(localized: "Desktop step 6")),
            TestStep(id: 7, title: String(localized: "Desktop title 7"), detail: String(localized: "Desktop step 7")),
            TestStep(id: 8, title: String(localized: "Desktop title 8"), detail: String(localized: "Desktop step 8")),
            TestStep(id: 9, title: String(localized: "Desktop title 9"), detail: String(localized: "Desktop step 9")),
        ]),
        TestGroup(title: String(localized: "Desktop group 3"), items: [
            TestStep(id: 10, title: String(localized: "Desktop title 10"), detail: String(localized: "Desktop step 10")),
            TestStep(id: 11, title: String(localized: "Desktop title 11"), detail: String(localized: "Desktop step 11")),
            TestStep(id: 12, title: String(localized: "Desktop title 12"), detail: String(localized: "Desktop step 12")),
            TestStep(id: 13, title: String(localized: "Desktop title 13"), detail: String(localized: "Desktop step 13")),
        ]),
    ]

    static let opening = [
        TestGroup(title: String(localized: "Open group 1"), items: [
            TestStep(id: 1, title: String(localized: "Open title 1"), detail: String(localized: "Open step 1")),
            TestStep(id: 2, title: String(localized: "Open title 2"), detail: String(localized: "Open step 2")),
            TestStep(id: 3, title: String(localized: "Open title 3"), detail: String(localized: "Open step 3")),
            TestStep(id: 4, title: String(localized: "Open title 4"), detail: String(localized: "Open step 4")),
        ]),
        TestGroup(title: String(localized: "Open group 2"), items: [
            TestStep(id: 5, title: String(localized: "Open title 5"), detail: String(localized: "Open step 5")),
            TestStep(id: 6, title: String(localized: "Open title 6"), detail: String(localized: "Open step 6")),
            TestStep(id: 7, title: String(localized: "Open title 7"), detail: String(localized: "Open step 7")),
            TestStep(id: 8, title: String(localized: "Open title 8"), detail: String(localized: "Open step 8")),
            TestStep(id: 9, title: String(localized: "Open title 9"), detail: String(localized: "Open step 9")),
            TestStep(id: 10, title: String(localized: "Open title 10"), detail: String(localized: "Open step 10")),
        ]),
    ]

    static let colors = [
        TestGroup(title: String(localized: "Ink group 1"), items: [
            TestStep(id: 1, title: String(localized: "Ink title 1"), detail: String(localized: "Ink step 1")),
            TestStep(id: 2, title: String(localized: "Ink title 2"), detail: String(localized: "Ink step 2")),
            TestStep(id: 3, title: String(localized: "Ink title 3"), detail: String(localized: "Ink step 3")),
            TestStep(id: 4, title: String(localized: "Ink title 4"), detail: String(localized: "Ink step 4"))
        ]),
        TestGroup(title: String(localized: "Ink group 2"), items: [
            TestStep(id: 5, title: String(localized: "Ink title 5"), detail: String(localized: "Ink step 5")),
            TestStep(id: 6, title: String(localized: "Ink title 6"), detail: String(localized: "Ink step 6")),
            TestStep(id: 7, title: String(localized: "Ink title 7"), detail: String(localized: "Ink step 7")),
            TestStep(id: 8, title: String(localized: "Ink title 8"), detail: String(localized: "Ink step 8")),
            TestStep(id: 9, title: String(localized: "Ink title 9"), detail: String(localized: "Ink step 9"))
        ]),
        TestGroup(title: String(localized: "Ink group 3"), items: [
            TestStep(id: 10, title: String(localized: "Ink title 10"), detail: String(localized: "Ink step 10")),
            TestStep(id: 11, title: String(localized: "Ink title 11"), detail: String(localized: "Ink step 11"))
        ])
    ]

    static let writer = [
        TestGroup(title: String(localized: "Writer group 1"), items: [
            TestStep(id: 1, title: String(localized: "Writer title 1"), detail: String(localized: "Writer step 1")),
            TestStep(id: 2, title: String(localized: "Writer title 2"), detail: String(localized: "Writer step 2")),
            TestStep(id: 3, title: String(localized: "Writer title 3"), detail: String(localized: "Writer step 3")),
            TestStep(id: 4, title: String(localized: "Writer title 4"), detail: String(localized: "Writer step 4")),
            TestStep(id: 5, title: String(localized: "Writer title 5"), detail: String(localized: "Writer step 5")),
            TestStep(id: 6, title: String(localized: "Writer title 6"), detail: String(localized: "Writer step 6"))
        ]),
        TestGroup(title: String(localized: "Writer group 2"), items: [
            TestStep(id: 7, title: String(localized: "Writer title 7"), detail: String(localized: "Writer step 7")),
            TestStep(id: 8, title: String(localized: "Writer title 8"), detail: String(localized: "Writer step 8")),
            TestStep(id: 9, title: String(localized: "Writer title 9"), detail: String(localized: "Writer step 9")),
            TestStep(id: 10, title: String(localized: "Writer title 10"), detail: String(localized: "Writer step 10")),
            TestStep(id: 11, title: String(localized: "Writer title 11"), detail: String(localized: "Writer step 11"))
        ]),
        TestGroup(title: String(localized: "Writer group 3"), items: [
            TestStep(id: 12, title: String(localized: "Writer title 12"), detail: String(localized: "Writer step 12")),
            TestStep(id: 13, title: String(localized: "Writer title 13"), detail: String(localized: "Writer step 13")),
            TestStep(id: 14, title: String(localized: "Writer title 14"), detail: String(localized: "Writer step 14")),
            TestStep(id: 15, title: String(localized: "Writer title 15"), detail: String(localized: "Writer step 15")),
            TestStep(id: 16, title: String(localized: "Writer title 16"), detail: String(localized: "Writer step 16")),
            TestStep(id: 17, title: String(localized: "Writer title 17"), detail: String(localized: "Writer step 17"))
        ]),
        TestGroup(title: String(localized: "Writer group 4"), items: [
            TestStep(id: 18, title: String(localized: "Writer title 18"), detail: String(localized: "Writer step 18")),
            TestStep(id: 19, title: String(localized: "Writer title 19"), detail: String(localized: "Writer step 19")),
            TestStep(id: 20, title: String(localized: "Writer title 20"), detail: String(localized: "Writer step 20"))
        ])
    ]

    static let studio = [
        TestGroup(title: String(localized: "Studio group 1"), items: [
            TestStep(id: 1, title: String(localized: "Studio title 1"), detail: String(localized: "Studio step 1")),
            TestStep(id: 2, title: String(localized: "Studio title 2"), detail: String(localized: "Studio step 2")),
            TestStep(id: 3, title: String(localized: "Studio title 3"), detail: String(localized: "Studio step 3")),
            TestStep(id: 4, title: String(localized: "Studio title 4"), detail: String(localized: "Studio step 4")),
            TestStep(id: 5, title: String(localized: "Studio title 5"), detail: String(localized: "Studio step 5")),
            TestStep(id: 6, title: String(localized: "Studio title 6"), detail: String(localized: "Studio step 6")),
            TestStep(id: 7, title: String(localized: "Studio title 7"), detail: String(localized: "Studio step 7")),
            TestStep(id: 8, title: String(localized: "Studio title 8"), detail: String(localized: "Studio step 8"))
        ]),
        TestGroup(title: String(localized: "Studio group 2"), items: [
            TestStep(id: 9, title: String(localized: "Studio title 9"), detail: String(localized: "Studio step 9")),
            TestStep(id: 10, title: String(localized: "Studio title 10"), detail: String(localized: "Studio step 10")),
            TestStep(id: 11, title: String(localized: "Studio title 11"), detail: String(localized: "Studio step 11")),
            TestStep(id: 12, title: String(localized: "Studio title 12"), detail: String(localized: "Studio step 12")),
            TestStep(id: 13, title: String(localized: "Studio title 13"), detail: String(localized: "Studio step 13"))
        ]),
        TestGroup(title: String(localized: "Studio group 3"), items: [
            TestStep(id: 14, title: String(localized: "Studio title 14"), detail: String(localized: "Studio step 14")),
            TestStep(id: 15, title: String(localized: "Studio title 15"), detail: String(localized: "Studio step 15")),
            TestStep(id: 16, title: String(localized: "Studio title 16"), detail: String(localized: "Studio step 16")),
            TestStep(id: 17, title: String(localized: "Studio title 17"), detail: String(localized: "Studio step 17"))
        ]),
        TestGroup(title: String(localized: "Studio group 4"), items: [
            TestStep(id: 18, title: String(localized: "Studio title 18"), detail: String(localized: "Studio step 18")),
            TestStep(id: 19, title: String(localized: "Studio title 19"), detail: String(localized: "Studio step 19")),
            TestStep(id: 20, title: String(localized: "Studio title 20"), detail: String(localized: "Studio step 20"))
        ])
    ]

    static let gestures = [
        TestGroup(title: String(localized: "Gesture group 1"), items: [
            TestStep(id: 1, title: String(localized: "Gesture title 1"), detail: String(localized: "Gesture step 1")),
            TestStep(id: 2, title: String(localized: "Gesture title 2"), detail: String(localized: "Gesture step 2")),
            TestStep(id: 3, title: String(localized: "Gesture title 3"), detail: String(localized: "Gesture step 3")),
            TestStep(id: 4, title: String(localized: "Gesture title 4"), detail: String(localized: "Gesture step 4"))
        ]),
        TestGroup(title: String(localized: "Gesture group 2"), items: [
            TestStep(id: 5, title: String(localized: "Gesture title 5"), detail: String(localized: "Gesture step 5")),
            TestStep(id: 6, title: String(localized: "Gesture title 6"), detail: String(localized: "Gesture step 6")),
            TestStep(id: 7, title: String(localized: "Gesture title 7"), detail: String(localized: "Gesture step 7")),
            TestStep(id: 8, title: String(localized: "Gesture title 8"), detail: String(localized: "Gesture step 8"))
        ]),
        TestGroup(title: String(localized: "Gesture group 3"), items: [
            TestStep(id: 9, title: String(localized: "Gesture title 9"), detail: String(localized: "Gesture step 9")),
            TestStep(id: 10, title: String(localized: "Gesture title 10"), detail: String(localized: "Gesture step 10")),
            TestStep(id: 11, title: String(localized: "Gesture title 11"), detail: String(localized: "Gesture step 11")),
            TestStep(id: 12, title: String(localized: "Gesture title 12"), detail: String(localized: "Gesture step 12"))
        ])
    ]

    static let all = [
        TestGroup(title: String(localized: "Tour group 1"), items: [
            TestStep(id: 1, title: String(localized: "Tour title 1"), detail: String(localized: "Tour step 1")),
            TestStep(id: 2, title: String(localized: "Tour title 2"), detail: String(localized: "Tour step 2")),
            TestStep(id: 3, title: String(localized: "Tour title 3"), detail: String(localized: "Tour step 3")),
            TestStep(id: 4, title: String(localized: "Tour title 4"), detail: String(localized: "Tour step 4"))
        ]),
        TestGroup(title: String(localized: "Tour group 2"), items: [
            TestStep(id: 5, title: String(localized: "Tour title 5"), detail: String(localized: "Tour step 5")),
            TestStep(id: 6, title: String(localized: "Tour title 6"), detail: String(localized: "Tour step 6")),
            TestStep(id: 7, title: String(localized: "Tour title 7"), detail: String(localized: "Tour step 7")),
            TestStep(id: 8, title: String(localized: "Tour title 8"), detail: String(localized: "Tour step 8"))
        ]),
        TestGroup(title: String(localized: "Tour group 3"), items: [
            TestStep(id: 9, title: String(localized: "Tour title 9"), detail: String(localized: "Tour step 9")),
            TestStep(id: 10, title: String(localized: "Tour title 10"), detail: String(localized: "Tour step 10")),
            TestStep(id: 11, title: String(localized: "Tour title 11"), detail: String(localized: "Tour step 11")),
            TestStep(id: 12, title: String(localized: "Tour title 12"), detail: String(localized: "Tour step 12"))
        ]),
        TestGroup(title: String(localized: "Tour group 4"), items: [
            TestStep(id: 13, title: String(localized: "Tour title 13"), detail: String(localized: "Tour step 13")),
            TestStep(id: 14, title: String(localized: "Tour title 14"), detail: String(localized: "Tour step 14")),
            TestStep(id: 15, title: String(localized: "Tour title 15"), detail: String(localized: "Tour step 15")),
            TestStep(id: 16, title: String(localized: "Tour title 16"), detail: String(localized: "Tour step 16"))
        ])
    ]

    static let writing = [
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

enum ChecklistVersion: String {
    case review = "1.2", writing = "1.6", tour = "2.0", gestures = "3.0", studio = "4.0", writer = "5.0", colors = "6.0", opening = "7.0", desktop = "8.0", pencil = "9.0"

    var groups: [TestGroup] {
        switch self {
        case .review: return TestGroup.previous
        case .writing: return TestGroup.writing
        case .tour: return TestGroup.all
        case .pencil: return TestGroup.pencil
        case .desktop: return TestGroup.desktop
        case .opening: return TestGroup.opening
        case .colors: return TestGroup.colors
        case .writer: return TestGroup.writer
        case .studio: return TestGroup.studio
        case .gestures: return TestGroup.gestures
        }
    }

    var title: String {
        switch self {
        case .review: return String(localized: "Test checklist 1.2")
        case .writing: return String(localized: "Test checklist 1.6")
        case .tour: return String(localized: "Test checklist 2.0")
        case .pencil: return String(localized: "Test checklist 9.0")
        case .desktop: return String(localized: "Test checklist 8.0")
        case .opening: return String(localized: "Test checklist 7.0")
        case .colors: return String(localized: "Test checklist 6.0")
        case .writer: return String(localized: "Test checklist 5.0")
        case .studio: return String(localized: "Test checklist 4.0")
        case .gestures: return String(localized: "Test checklist 3.0")
        }
    }

    var total: Int { groups.reduce(0) { $0 + $1.items.count } }
}

struct TestProgress: Codable {
    enum Result: String, Codable { case passed, failed }
    var results: [Int: Result] = [:]
    var notes = ""

    mutating func mark(_ step: Int, _ result: Result) {
        results[step] = results[step] == result ? nil : result
    }

    var passed: Int { results.values.filter { $0 == .passed }.count }


    func summary(_ version: ChecklistVersion) -> String {
        String(passed) + " " + String(localized: "passed") + " · " +
        String(results.count - passed) + " " + String(localized: "with issues") + " · " +
        String(version.total - results.count) + " " + String(localized: "pending")
    }

    var report: String { report(version: .writer) }

    func report(version: ChecklistVersion) -> String {
        var lines = ["WordCraft " + version.rawValue, summary(version)]
        for group in version.groups {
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
    let version: ChecklistVersion
    @AppStorage private var saved: Data

    init(version: ChecklistVersion = .desktop) {
        self.version = version
        _saved = AppStorage(wrappedValue: Data(), "wordcraft.checklist." + version.rawValue)
    }
    @State private var progress = TestProgress()
    @State private var confirmReset = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: progress.summary(version)).font(.headline).monospacedDigit()
                    ProgressView(value: Double(progress.results.count), total: Double(version.total))
                    Text("Tap the check mark for success or the cross for an issue. Tap again to clear.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding()
                List {
                    ForEach(version.groups) { group in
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
                    UIPasteboard.general.string = progress.report(version: version)
                    copied = true
                } label: {
                    if copied { Label("Report copied", systemImage: "checkmark") }
                    else { Label("Copy report", systemImage: "doc.on.doc") }
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .padding()
            }
            .navigationTitle(version.title)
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
