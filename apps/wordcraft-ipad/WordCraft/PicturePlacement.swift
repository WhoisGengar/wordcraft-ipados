import UIKit
import SwiftUI

enum PictureFlow: String, Codable, CaseIterable {
    case inline, wrap, front, behind
    var title: String {
        switch self {
        case .inline: return String(localized: "As paragraph")
        case .wrap: return String(localized: "Wrap text")
        case .front: return String(localized: "In front of text")
        case .behind: return String(localized: "Behind text")
        }
    }
}

extension DocumentObject {
    var flow: PictureFlow { picture == nil ? .inline : placement ?? .inline }

    func transformed(_ image: UIImage) -> UIImage? {
        let turns = (rotation ?? 0) % 4
        let dx = CGFloat(min(40, max(0, cropX ?? 0))) / 100
        let dy = CGFloat(min(40, max(0, cropY ?? 0))) / 100
        if turns == 0 && dx == 0 && dy == 0 { return image }
        let size = image.size
        let w = max(1, (size.width * (1 - 2 * dx)).rounded())
        let h = max(1, (size.height * (1 - 2 * dy)).rounded())
        let output = turns.isMultiple(of: 2) ? CGSize(width: w, height: h) : CGSize(width: h, height: w)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: output, format: format).image { context in
            context.cgContext.translateBy(x: output.width / 2, y: output.height / 2)
            context.cgContext.rotate(by: CGFloat(turns) * .pi / 2)
            image.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
        }
    }

    func renderedPhoto(limit: Int) -> UIImage? {
        guard let picture, let image = Self.thumbnail(picture, limit: limit) else { return nil }
        return transformed(image)
    }
}

struct FloatingPicture {
    let index: Int
    let block: BlockAttachment
    let rect: CGRect
    let sheet: Int

    func draw(origin: CGPoint) {
        block.image?.draw(in: rect.offsetBy(dx: origin.x, dy: origin.y))
    }
}

extension PaperContainer {
    // The attachment remains the undoable anchor, even when drawn on another
    // layer. Work from a clean layout so reopening and printing agree.
    func positionPictures() {
        guard let manager = layoutManager, let storage = manager.textStorage else { return }
        if !exclusionPaths.isEmpty { exclusionPaths = [] }
        pictures.removeAll()
        guard let paper else { return }
        var anchors: [(Int, BlockAttachment)] = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, run, _ in
            guard let block = value as? BlockAttachment, block.model.flow != .inline else { return }
            for index in run.location..<NSMaxRange(run) { anchors.append((index, block)) }
        }
        guard !anchors.isEmpty else { return }
        for pass in 0..<3 {
            manager.ensureLayout(for: self)
            var cuts: [UIBezierPath] = []
            pictures = anchors.map { index, block in
                let glyph = manager.glyphIndexForCharacter(at: index)
                let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                let sheet = paper.pageIndex(at: line.minY)
                let body = paper.bodySize
                var size = block.frame(for: body).size
                if block.model.flow == .wrap && size.width > body.width * 0.72 {
                    size.height *= body.width * 0.72 / size.width
                    size.width = body.width * 0.72
                }
                let top = CGFloat(sheet) * paper.pitch
                let x = min(1, max(0, block.model.left ?? 0)) * (body.width - size.width)
                let y = block.model.top.map { min(1, max(0, $0)) * (body.height - size.height) }
                    ?? min(body.height - size.height, max(0, line.minY - top))
                let rect = CGRect(origin: CGPoint(x: x, y: top + y), size: size)
                if block.model.flow == .wrap { cuts.append(UIBezierPath(rect: rect.insetBy(dx: -6, dy: -3))) }
                return FloatingPicture(index: index, block: block, rect: rect, sheet: sheet)
            }
            if pass == 2 || cuts.map(\.bounds) == exclusionPaths.map(\.bounds) { break }
            exclusionPaths = cuts
        }
    }
}

struct PictureSettings: View {
    @Binding var model: DocumentObject
    @State private var original: UIImage?
    @State private var preview: UIImage?

    var body: some View {
        Section("Picture layout") {
            Picker("Text wrapping", selection: Binding(get: { model.flow }, set: { model.placement = $0 })) {
                ForEach(PictureFlow.allCases, id: \.rawValue) { option in Text(verbatim: option.title).tag(option) }
            }
            if model.flow != .inline {
                Text("Drag the picture on its page. DOCX places it in a paragraph. PDF keeps its position.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Reset position") { model.left = nil; model.top = nil }
            }
            HStack {
                Button("Rotate left", systemImage: "rotate.left") { model.rotation = ((model.rotation ?? 0) + 3) % 4 }
                Spacer()
                Button("Rotate right", systemImage: "rotate.right") { model.rotation = ((model.rotation ?? 0) + 1) % 4 }
            }.buttonStyle(.borderless)
            crop("Crop sides", \.cropX)
            crop("Crop top and bottom", \.cropY)
            Button("Reset crop and rotation") { model.cropX = nil; model.cropY = nil; model.rotation = nil }
            if let preview {
                Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: 210)
                    .frame(maxWidth: .infinity).accessibilityLabel(Text(verbatim: model.description))
            }
        }
        .task {
            if let data = model.picture {
                original = DocumentObject.thumbnail(data, limit: 600)
                preview = original.flatMap(model.transformed)
            }
        }
        .onChange(of: [model.rotation, model.cropX, model.cropY]) { _, _ in
            preview = original.flatMap(model.transformed)
        }
    }

    private func crop(_ title: LocalizedStringKey, _ key: WritableKeyPath<DocumentObject, Int?>) -> some View {
        HStack {
            Text(title)
            Slider(value: Binding(get: { Double(model[keyPath: key] ?? 0) },
                                  set: { model[keyPath: key] = Int($0) }), in: 0...40, step: 1)
                .accessibilityLabel(Text(title))
            Text(verbatim: String(model[keyPath: key] ?? 0) + " %").monospacedDigit()
        }
    }
}

extension EditingControls {
    func floatingPeers(of target: ObjectTarget) -> [FloatingPicture] {
        guard let pictures = (view?.textContainer as? PaperContainer)?.pictures,
              let source = pictures.first(where: { $0.index == target.id && $0.block.model == target.model }) else { return [] }
        return pictures.filter { $0.sheet == source.sheet }
    }

    // Group updates form a single undo action, including intervening formatted text.
    private func adjustPictures(_ items: [FloatingPicture], selected: Int,
                                change: (FloatingPicture) -> DocumentObject) {
        guard let view, view.isEditable, view.markedTextRange == nil,
              let first = items.map(\.index).min(), let last = items.map(\.index).max(),
              first >= 0, last < view.textStorage.length else { return }
        let range = NSRange(location: first, length: last - first + 1)
        let replacement = NSMutableAttributedString(attributedString: view.textStorage.attributedSubstring(from: range))
        var next: ObjectTarget?
        for picture in items {
            let at = picture.index - first
            guard let existing = replacement.attribute(.attachment, at: at, effectiveRange: nil) as? BlockAttachment,
                  existing.model == picture.block.model else { return }
            let model = change(picture)
            guard let attachment = try? BlockAttachment(model) else { return }
            replacement.addAttribute(.attachment, value: attachment, range: NSRange(location: at, length: 1))
            if picture.index == selected { next = ObjectTarget(id: selected, model: model) }
        }
        apply(replacement, at: range, selection: view.selectedRange)
        selectedObject = next
        view.layoutIfNeeded()
    }

    func groupPictures(_ target: ObjectTarget, with other: Int?) {
        let peers = floatingPeers(of: target)
        let group = other.map { _ in UUID().uuidString }
        let items = peers.filter { item in
            if let other { return item.index == other || item.index == target.id }
            return item.block.model.cluster == target.model.cluster
        }
        guard other == nil || items.count == 2 else { return }
        adjustPictures(items, selected: target.id) { item in
            var model = item.block.model
            model.cluster = group
            return model
        }
    }

    func moveGroup(_ target: ObjectTarget, by delta: CGPoint) -> Bool {
        guard let group = target.model.cluster else { return false }
        let items = floatingPeers(of: target).filter { $0.block.model.cluster == group }
        guard items.count > 1, let anchor = items.first else { return false }
        let top = CGFloat(anchor.sheet) * layout.pitch
        let box = items.reduce(CGRect.null) { $0.union($1.rect) }
        let size = layout.bodySize
        let dx = min(size.width - box.maxX, max(-box.minX, delta.x))
        let dy = min(top + size.height - box.maxY, max(top - box.minY, delta.y))
        adjustPictures(items, selected: target.id) { item in
            var model = item.block.model
            model.left = (item.rect.minX + dx) / max(1, size.width - item.rect.width)
            model.top = (item.rect.minY - top + dy) / max(1, size.height - item.rect.height)
            return model
        }
        return true
    }
}
