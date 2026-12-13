import SwiftUI
import UIKit

struct NavigationEntry: Identifiable {
    let range: NSRange
    let title: String
    let level: Int
    let page: Int?
    var id: Int { range.location }
}

struct NavigationIndex {
    var headings: [NavigationEntry] = []
    var pages: [NavigationEntry] = []

    // Use the display's actual TextKit lines, including any page gaps and
    // attachment heights. No separate estimate based on text length.
    @MainActor
    init(view: UITextView, paper: PageLayout?) {
        let storage = view.textStorage
        let text = storage.string as NSString
        let manager = view.layoutManager
        var starts = [0]
        if let paper {
            manager.ensureLayout(for: view.textContainer)
            let glyphs = manager.glyphRange(for: view.textContainer)
            manager.enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, glyphRange, _ in
                let index = paper.pageIndex(at: line.minY)
                if index >= starts.count {
                    let pos = manager.characterIndexForGlyph(at: glyphRange.location)
                    while starts.count <= index { starts.append(pos) }
                }
            }
            if manager.extraLineFragmentTextContainer != nil {
                let last = paper.pageIndex(at: manager.extraLineFragmentRect.minY)
                while starts.count <= last { starts.append(text.length) }
            }
            for (offset, start) in starts.enumerated() {
                let end = offset + 1 < starts.count ? starts[offset + 1] : text.length
                let part = text.substring(with: NSRange(location: start, length: min(250, max(0, end - start))))
                let snippet = part.replacingOccurrences(of: "\u{fffc}", with: "◇")
                    .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                pages.append(NavigationEntry(range: NSRange(location: start, length: 0),
                    title: String(snippet.prefix(110)), level: 0, page: offset + 1))
            }
        }

        // Old RTFs store appearance, not semantic heading levels. Recognize
        // the presets as well as comparable imported headings.
        var position = 0
        var pageIndex = 0
        while position < text.length {
            var end = 0
            var contentEnd = 0
            text.getParagraphStart(nil, end: &end, contentsEnd: &contentEnd, for: NSRange(location: position, length: 0))
            guard end > position else { break }
            defer { position = end }
            let paragraph = NSRange(location: position, length: contentEnd - position)
            let first = text.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted,
                                              options: [], range: paragraph).location
            guard first != NSNotFound, let font = storage.attribute(.font, at: first, effectiveRange: nil) as? UIFont,
                  font.pointSize >= 18, font.fontDescriptor.symbolicTraits.contains(.traitBold) else { continue }
            let range = NSRange(location: first, length: contentEnd - first)
            let title = text.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.contains("\u{fffc}") else { continue }
            while pageIndex + 1 < starts.count && starts[pageIndex + 1] <= first { pageIndex += 1 }
            let level = font.pointSize >= 28 ? 0 : (font.pointSize >= 22 ? 1 : 2)
            headings.append(NavigationEntry(range: range, title: title, level: level,
                                            page: paper == nil ? nil : pageIndex + 1))
        }
    }
}

extension EditingControls {
    func jump(to entry: NavigationEntry) {
        guard let view, NSMaxRange(entry.range) <= view.textStorage.length else { return }
        selectedObject = nil
        view.selectedRange = NSRange(location: entry.range.location, length: 0)
        if entry.range.length == 0, let page = entry.page, paged {
            go(to: page)
        } else {
            view.scrollRangeToVisible(view.selectedRange)
        }
    }

    func fitPaper(wholePage: Bool) {
        guard let surface = (view as? PaperTextView)?.surface, paged else { return }
        let size = surface.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let widthFactor = size.width / (layout.bounds.width + 2 * PaperTextView.edge)
        let heightFactor = size.height / (layout.bounds.height + 2 * PaperTextView.edge)
        let baseline = min(1.15, widthFactor)
        let target = wholePage ? min(widthFactor, heightFactor) : widthFactor
        let page = currentPage
        setZoom(target / baseline)
        surface.configure(paper: layout, zoom: zoom)
        surface.layoutIfNeeded()
        if wholePage { go(to: page) }
    }
}

struct DocumentNavigation: View {
    @ObservedObject var controls: EditingControls
    @Environment(\.dismiss) private var dismiss
    @State private var index: NavigationIndex?
    @State private var pages = false
    @State private var search = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if controls.paged {
                    Picker("Navigation", selection: $pages) {
                        Text("Headings").tag(false)
                        Text("Pages").tag(true)
                    }
                    .pickerStyle(.segmented).padding()
                }
                if let index {
                    entries(pages ? index.pages : index.headings)
                } else {
                    ProgressView("Preparing pages…").frame(maxHeight: .infinity)
                }
            }
            .navigationTitle("Navigation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
            .searchable(text: $search, prompt: Text("Filter headings or page previews"))
            .task {
                if let view = controls.view {
                    let snapshot = NavigationIndex(view: view, paper: controls.paged ? controls.layout : nil)
                    if snapshot.headings.isEmpty && controls.paged { pages = true }
                    index = snapshot
                }
            }
        }
    }

    private func entries(_ all: [NavigationEntry]) -> some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = all.filter { entry in
            query.isEmpty || entry.title.localizedCaseInsensitiveContains(query)
                || (pages && entry.page.map { String($0) } == query)
        }
        return List {
            Section {
                if matches.isEmpty {
                    Text("No matching entries").foregroundStyle(.secondary)
                }
                ForEach(matches) { entry in
                    Button {
                        controls.jump(to: entry)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            if pages, let page = entry.page {
                                Text(verbatim: String(page)).font(.headline.monospacedDigit())
                                    .frame(width: 46, height: 54)
                                    .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                                    .accessibilityLabel(Text(verbatim: String(localized: "Page") + " \(page)"))
                            }
                            Text(verbatim: entry.title.isEmpty ? "—" : entry.title)
                                .font(!pages && entry.level < 2 ? .headline : .body)
                                .foregroundStyle(.primary).lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .padding(.leading, CGFloat(entry.level) * 14)
                            Spacer()
                            if !pages, let page = entry.page {
                                Text(verbatim: String(localized: "Page") + " \(page)").font(.subheadline)
                            }
                            Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                }
            } footer: {
                if pages { Text("Search the start of each page or enter its number.") }
                else { Text("Use the title and heading styles on Home. Bold paragraphs from 18 pt also appear here.") }
            }
        }
    }
}
