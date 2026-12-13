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
    let revision: String
    let length: Int
    var headings: [NavigationEntry] = []
    var pages: [NavigationEntry] = []

    // Use the display's actual TextKit lines, including any page gaps and
    // attachment heights. No separate estimate based on text length.
    @MainActor
    init(view: UITextView, paper: PageLayout?) {
        let storage = view.textStorage
        revision = storage.string
        length = storage.length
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
    @State private var pending: Int?
    @State private var failed = false
    @State private var generation = 0
    @State private var hovered: Int?
    @State private var revealed: Int?

    init(controls: EditingControls, startOnPages: Bool = false) {
        self.controls = controls
        _pages = State(initialValue: startOnPages)
    }

    private func refreshIndex() {
        guard let view = controls.view else { return }
        index = NavigationIndex(view: view, paper: controls.paged ? controls.layout : nil)
        revealed = nil
        generation += 1
    }

    private func change(_ page: Int, _ action: PageAction) {
        guard let index else { return }
        failed = !controls.changePage(page, action: action, expecting: index)
        refreshIndex()
    }

    @ViewBuilder private func actions(_ page: Int) -> some View {
        Button("Duplicate page", systemImage: "plus.square.on.square") { change(page, .duplicate) }
        Button("Blank page after", systemImage: "doc.badge.plus") { change(page, .blank) }
        Button("Move up", systemImage: "arrow.up") { change(page, .move(page - 1)) }.disabled(page == 1)
        Button("Move down", systemImage: "arrow.down") { change(page, .move(page + 1)) }
            .disabled(page == index?.pages.count)
        Divider()
        Button("Delete page", systemImage: "trash", role: .destructive) { pending = page }
    }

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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if pages && search.isEmpty { EditButton() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
            .alert("Delete page?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                   presenting: pending) { number in
                Button("Delete page", role: .destructive) { change(number, .remove) }
                Button("Cancel", role: .cancel) {}
            } message: { number in
                Text(verbatim: String(localized: "Page") + " \(number) · " + String(localized: "Its contents will be removed. You can undo this in the editor."))
            }
            .alert("Page could not be changed", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: { Text("Check the page and document size, then try again.") }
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
                    HStack {
                    Button {
                        controls.jump(to: entry)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            if pages, let page = entry.page {
                                PageThumbnail(controls: controls, number: page).id(generation)
                                Text(verbatim: String(page)).font(.headline.monospacedDigit())
                                    .frame(minWidth: 28)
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
                    .buttonStyle(.plain)
                    if pages, let page = entry.page {
                        if revealed == page {
                            Button("Delete page", role: .destructive) { pending = page }
                                .buttonStyle(.borderedProminent).tint(.red)
                        }
                        Menu { actions(page) } label: {
                            Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                        }.accessibilityLabel("Manage pages").buttonStyle(.borderless)
                    }
                    }
                    .onHover { inside in hovered = inside ? entry.page : nil }
                    .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
                        guard pages, let page = entry.page, hovered == page,
                              abs(value.translation.width) > abs(value.translation.height) else { return }
                        withAnimation { revealed = value.translation.width < -38 ? page : nil }
                    })
                    .contextMenu { if pages, let page = entry.page { actions(page) } }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if pages, hovered == nil, let page = entry.page {
                            Button("Delete page", systemImage: "trash", role: .destructive) { pending = page }
                            Button("Duplicate page", systemImage: "plus.square.on.square") { change(page, .duplicate) }
                                .tint(.blue)
                        }
                    }
                    .moveDisabled(!pages || !search.isEmpty)
                }
                .onMove { from, to in
                    guard pages, search.isEmpty, let row = from.first, from.count == 1 else { return }
                    let target = to > row ? to - 1 : to
                    if row != target { change(row + 1, .move(target + 1)) }
                }
            } footer: {
                if pages { Text("Swipe left or right-click a page. Use Edit to reorder pages. Text can reflow after a change.") }
                else { Text("Use the title and heading styles on Home. Bold paragraphs from 18 pt also appear here.") }
            }
        }
    }
}
