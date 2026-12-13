import SwiftUI
import PDFKit

enum WritingTemplate: String, Identifiable, CaseIterable {
    case letter, minutes, report, schedule
    var id: String { rawValue }

    var name: String {
        switch self {
        case .letter: return String(localized: "Letter")
        case .minutes: return String(localized: "Meeting minutes")
        case .report: return String(localized: "Report")
        case .schedule: return String(localized: "Weekly plan")
        }
    }

    var detail: String {
        switch self {
        case .letter: return String(localized: "Address, subject and signature")
        case .minutes: return String(localized: "Decisions with an editable task table")
        case .report: return String(localized: "Sections, subheadings and conclusion")
        case .schedule: return String(localized: "Five working days and space for notes")
        }
    }

    // Original sample content, generated with the same fonts and attachment
    // models used in the editor. Each insertion gets a new immutable snapshot.
    func content() throws -> NSAttributedString {
        let text = NSMutableAttributedString(string: "")
        let blue = UIColor(red: 0.10, green: 0.26, blue: 0.49, alpha: 1)
        func line(_ value: String, size: CGFloat = 15, strong: Bool = false,
                  gap: CGFloat = 9, right: Bool = false) {
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = gap
            style.alignment = right ? .right : .left
            let font = strong ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
            text.append(NSAttributedString(string: value + "\n", attributes: [
                .font: font, .foregroundColor: strong ? blue : UIColor.black, .paragraphStyle: style
            ]))
        }
        func table(_ cells: [[String]]) throws {
            let block = try BlockAttachment(DocumentObject(cells: cells))
            text.append(NSAttributedString(attachment: block))
            line("")
        }
        switch self {
        case .letter:
            line(String(localized: "[Name]   ·   [Street]   ·   [City]"), size: 13, strong: true, gap: 38)
            line(String(localized: "[Recipient]"), gap: 2)
            line(String(localized: "[Street and number]"), gap: 2)
            line(String(localized: "[Postal code and city]"), gap: 22)
            line(String(localized: "[Place, date]"), right: true)
            line(String(localized: "[Subject]"), size: 22, strong: true, gap: 24)
            line(String(localized: "Dear Sir or Madam,"))
            line(String(localized: "[Describe your request here.]"), gap: 36)
            line(String(localized: "Kind regards"), gap: 32)
            line(String(localized: "[Name]"))
        case .minutes:
            line(name, size: 30, strong: true)
            line(String(localized: "[Date]   ·   [Location]   ·   [Attendees]"), gap: 22)
            line(String(localized: "Agenda"), size: 24, strong: true)
            line(String(localized: "• [Topic]"))
            line(String(localized: "Decisions"), size: 24, strong: true)
            line(String(localized: "[Record the outcome.]"))
            line(String(localized: "Tasks"), size: 24, strong: true)
            try table([[String(localized: "Task"), String(localized: "Owner"), String(localized: "Due date")],
                       ["", "", ""], ["", "", ""], ["", "", ""]])
            line(String(localized: "Next meeting"), size: 19, strong: true)
            line(String(localized: "[Place, date]"))
        case .report:
            line(String(localized: "[Report title]"), size: 30, strong: true)
            line(String(localized: "[Author]   ·   [Date]"), gap: 22)
            line(String(localized: "Introduction"), size: 24, strong: true)
            line(String(localized: "[Describe the starting point and the goal.]"), gap: 20)
            line(String(localized: "Results"), size: 24, strong: true)
            line(String(localized: "Approach"), size: 19, strong: true)
            line(String(localized: "[Describe your approach.]"), gap: 20)
            line(String(localized: "Observations"), size: 19, strong: true)
            line(String(localized: "[Summarize your findings.]"), gap: 20)
            line(String(localized: "Conclusion"), size: 24, strong: true)
            line(String(localized: "[What follows from the results?]"))
        case .schedule:
            line(name, size: 30, strong: true)
            line(String(localized: "Week of [date]"), gap: 20)
            let days = [String(localized: "Monday"), String(localized: "Tuesday"), String(localized: "Wednesday"),
                        String(localized: "Thursday"), String(localized: "Friday")]
            let labels = [String(localized: "Day"), String(localized: "Morning"), String(localized: "Afternoon")]
            try table([labels] + days.map { [$0, "", ""] })
            line(String(localized: "Priorities"), size: 24, strong: true)
            line(String(localized: "• [Task]"))
            line(String(localized: "Notes"), size: 24, strong: true)
            line(String(localized: "[What should I remember?]"))
        }
        return text
    }
}

extension EditingControls {
    @discardableResult
    func startTemplate(_ item: WritingTemplate) throws -> Bool {
        guard let view, view.isEditable, view.markedTextRange == nil, view.textStorage.length == 0 else { return false }
        let text = try item.content()
        let field = (text.string as NSString).range(of: #"\[[^\]\n]+\]"#, options: .regularExpression)
        let selection = field.location == NSNotFound ? NSRange(location: 0, length: 0) : field
        apply(text, at: NSRange(location: 0, length: 0), selection: selection)
        view.scrollRangeToVisible(selection)
        return true
    }
}

struct TemplateGallery: View {
    @ObservedObject var controls: EditingControls
    @Environment(\.dismiss) private var dismiss
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Select a template in an empty document. Replace the text in brackets with your own.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 205), spacing: 16)], spacing: 16) {
                        ForEach(WritingTemplate.allCases) { item in
                            Button {
                                do {
                                    if try controls.startTemplate(item) { dismiss() }
                                    else { failure = String(localized: "Open a new blank document to use a template. Your text is unchanged.") }
                                } catch { failure = DocumentExchange.message(for: error) }
                            } label: { TemplateCard(item: item) }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                        }
                    }
                }.padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Templates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction) }
            .alert("Templates", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(verbatim: failure ?? "") }
        }
    }
}

private struct TemplateCard: View {
    let item: WritingTemplate
    @State private var preview: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack {
                Color(uiColor: .tertiarySystemFill)
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFit().padding(10)
                        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                } else {
                    Image(systemName: "doc.text").font(.largeTitle).foregroundStyle(.secondary)
                }
            }
            .frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 9)).accessibilityHidden(true)
            Text(verbatim: item.name).font(.headline)
            Text(verbatim: item.detail).font(.subheadline).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
        }
        .multilineTextAlignment(.leading).padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .task {
            guard preview == nil, let text = try? item.content(),
                  let pdf = try? PageLayout().render(RichDocument(text: text)) else { return }
            preview = PDFDocument(data: pdf.data)?.page(at: 0)?.thumbnail(of: CGSize(width: 220, height: 310), for: .mediaBox)
        }
    }
}
