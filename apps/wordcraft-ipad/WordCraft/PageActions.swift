import SwiftUI
import UIKit

enum PageAction {
    case remove, duplicate, blank, move(Int)
}

extension EditingControls {
    // Capture real TextKit page boundaries, not estimated character counts.
    // Reordering fixes the boundaries of the affected run of pages only.
    @discardableResult
    func changePage(_ page: Int, action: PageAction, expecting old: NavigationIndex) -> Bool {
        guard paged, let view = view as? PaperTextView, view.isEditable, view.markedTextRange == nil else { return false }
        let storage = view.textStorage
        let now = NavigationIndex(view: view, paper: layout)
        let starts = now.pages.map { $0.range.location }
        let i = page - 1
        guard starts.indices.contains(i), starts == old.pages.map({ $0.range.location }),
              old.revision == now.revision, old.length == storage.length else { return false }
        let edges = starts + [storage.length]
        let split = NSAttributedString(string: PageBreak.separator, attributes: [.font: UIFont.systemFont(ofSize: 17)])
        func body(_ index: Int) -> NSAttributedString {
            var end = edges[index + 1]
            if end > edges[index], PageBreak.follows(end, in: storage) { end -= 1 }
            return storage.attributedSubstring(from: NSRange(location: edges[index], length: end - edges[index]))
        }
        let replacement = NSMutableAttributedString(string: "")
        var start = edges[i]
        var end = edges[i + 1]
        var caret = start
        switch action {
        case .remove:
            if page == starts.count, start > 0 {
                let previous = (storage.string as NSString).character(at: start - 1)
                if previous == 0x2029 || (start == end && previous == 10) { start -= 1 }
            }
            guard start < end else { return false }
            caret = start
        case .duplicate, .blank:
            guard starts.count < 1000 else { return false }
            let content = body(i)
            start += content.length
            end = start
            replacement.append(split)
            caret = start + 1
            if case .duplicate = action {
                let copy = NSMutableAttributedString(attributedString: content)
                var count = 0, bytes = 0
                copy.enumerateAttribute(.attachment, in: NSRange(location: 0, length: copy.length)) { value, run, _ in
                    guard let block = value as? BlockAttachment else { return }
                    count += run.length
                    bytes += run.length * (block.model.picture?.count ?? 0)
                }
                let existing = objects()
                guard count + existing.count <= 128,
                      existing.reduce(bytes, { $0 + ($1.model.picture?.count ?? 0) }) <= 24 * 1024 * 1024 else { return false }
                let notes = Annotation.all(in: copy)
                guard notes.count + Annotation.all(in: storage).count <= 1024 else { return false }
                for annotation in notes {
                    var note = annotation.note
                    note.token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
                    guard let data = try? note.attribute() else { return false }
                    copy.addAttribute(.reviewNote, value: data, range: annotation.range)
                }
                replacement.append(copy)
            }
            if page < starts.count && !PageBreak.follows(start + 1, in: storage) { replacement.append(split) }
        case .move(let destination):
            let j = destination - 1
            guard starts.indices.contains(j), i != j else { return false }
            let first = min(i, j), last = max(i, j)
            start = edges[first]
            end = edges[last + 1]
            var order = Array(first...last)
            order.remove(at: i - first)
            order.insert(i, at: j - first)
            if first > 0 && !PageBreak.follows(start, in: storage) { replacement.append(split) }
            for (slot, index) in order.enumerated() {
                if index == i { caret = start + replacement.length }
                replacement.append(body(index))
                if slot + 1 < order.count || last + 1 < starts.count { replacement.append(split) }
            }
        }
        selectedObject = nil
        apply(replacement, at: NSRange(location: start, length: end - start),
              selection: NSRange(location: caret, length: 0))
        view.invalidatePages()
        view.layoutIfNeeded()
        let number = min(view.sheetCount, max(1, layout.pageIndex(at: view.caretRect(for: view.selectedTextRange?.start ?? view.beginningOfDocument).minY - view.textContainerInset.top) + 1))
        showPage(number, of: view.sheetCount)
        go(to: number)
        return true
    }
}

struct PageThumbnail: View {
    let controls: EditingControls
    let number: Int
    @State private var preview: UIImage?
    var body: some View {
        let paper = controls.layout
        let scale = min(58 / paper.bounds.width, 72 / paper.bounds.height)
        let size = CGSize(width: paper.bounds.width * scale, height: paper.bounds.height * scale)
        return Color.white.overlay {
            if let preview { Image(uiImage: preview).resizable() }
        }.task(id: number) { @MainActor in
            guard let view = controls.view else { return }
            let manager = view.layoutManager
            let y = CGFloat(number - 1) * paper.pitch
            let rect = CGRect(origin: CGPoint(x: 0, y: y), size: paper.bodySize)
            let range = manager.glyphRange(forBoundingRect: rect, in: view.textContainer)
            guard range.length > 0 else { return }
            preview = UIGraphicsImageRenderer(size: size).image { context in
                let cg = context.cgContext
                cg.scaleBy(x: scale, y: scale)
                cg.clip(to: paper.bounds.insetBy(dx: paper.margin, dy: paper.margin))
                let origin = CGPoint(x: paper.margin, y: paper.margin - y)
                UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                    let pictures = (view.textContainer as? PaperContainer)?.pictures.filter { $0.sheet == number - 1 } ?? []
                    for item in pictures where item.block.model.flow == .behind { item.draw(origin: origin) }
                    manager.drawBackground(forGlyphRange: range, at: origin)
                    manager.drawGlyphs(forGlyphRange: range, at: origin)
                    for item in pictures where item.block.model.flow != .behind { item.draw(origin: origin) }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .background(.white)
        .overlay(Rectangle().stroke(controls.currentPage == number ? Color.accentColor : Color.gray.opacity(0.45)))
        .accessibilityHidden(true)
    }
}
