import UIKit

extension ObjectTarget {
    var editTitle: String {
        model.cells == nil ? String(localized: "Edit picture") : String(localized: "Edit table")
    }
}

extension EditingControls {
    func deleteObject(_ target: ObjectTarget) {
        guard let view, view.isEditable, view.markedTextRange == nil, objects().contains(target) else { return }
        let text = view.textStorage.string as NSString
        let alone = target.id == 0 || [10, 0x2029].contains(text.character(at: target.id - 1))
        let newline = alone && target.id + 1 < text.length && text.character(at: target.id + 1) == 10
        selectedObject = nil
        apply(NSAttributedString(string: ""), at: NSRange(location: target.id, length: newline ? 2 : 1),
              selection: NSRange(location: target.id, length: 0))
        view.layoutIfNeeded()
    }

    func open(_ target: ObjectTarget) {
        guard objects().contains(target) else { return }
        objectDraft = Draft(target: target, model: target.model)
    }

    // Destinations refer to the unmodified string. Use paragraph boundaries so
    // dragging across a line never splits a composed character or a text run.
    func stepDestination(for target: ObjectTarget, down: Bool) -> Int? {
        guard let view, target.id < view.textStorage.length else { return nil }
        let string = view.textStorage.string as NSString
        let here = string.paragraphRange(for: NSRange(location: target.id, length: 1))
        if down {
            let next = NSMaxRange(here)
            guard next < string.length else { return nil }
            return NSMaxRange(string.paragraphRange(for: NSRange(location: next, length: 1)))
        }
        guard here.location > 0 else { return nil }
        return string.paragraphRange(for: NSRange(location: here.location - 1, length: 1)).location
    }

    func step(_ target: ObjectTarget, down: Bool) {
        if let position = stepDestination(for: target, down: down) { move(target, to: position) }
    }

    func move(_ target: ObjectTarget, to destination: Int) {
        guard let view, view.isEditable, view.markedTextRange == nil, objects().contains(target) else { return }
        let storage = view.textStorage
        let string = storage.string as NSString
        guard destination >= 0, destination <= string.length else { return }
        let paragraph = string.paragraphRange(for: NSRange(location: target.id, length: 1))
        let end = NSMaxRange(paragraph)
        let standalone = paragraph.location == target.id &&
            (end == target.id + 1 || string.character(at: target.id + 1) == 10)
        let source = standalone ? paragraph : NSRange(location: target.id, length: 1)
        guard destination < source.location || destination > NSMaxRange(source) else { return }

        let affected = NSUnionRange(source, NSRange(location: destination, length: 0))
        let edited = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: affected))
        let value = storage.attributedSubstring(from: NSRange(location: target.id, length: 1))
        edited.deleteCharacters(in: NSRange(location: source.location - affected.location, length: source.length))
        let delta = destination > source.location ? source.length : 0
        let index = destination - affected.location - delta
        let newline = NSAttributedString(string: "\n", attributes: [.font: UIFont.systemFont(ofSize: 17)])
        let insertion = NSMutableAttributedString(string: "")
        if destination == string.length && index > 0 && (edited.string as NSString).character(at: index - 1) != 10 {
            insertion.append(newline)
        }
        let moved = affected.location + index + insertion.length
        insertion.append(value)
        if destination < string.length || string.character(at: string.length - 1) == 10 {
            insertion.append(newline)
        }
        edited.insert(insertion, at: index)
        apply(edited, at: affected, selection: NSRange(location: moved + 1, length: 0))
        selectedObject = ObjectTarget(id: moved, model: target.model)
        view.scrollRangeToVisible(NSRange(location: moved, length: 1))
    }
}

// Buttons live above the text view so UIKit's link/attachment preview cannot
// consume a secondary click. Outside their actual glyphs all touches go to text.
@MainActor
final class ObjectInteraction: NSObject, UIGestureRecognizerDelegate {
    weak var surface: EditorSurface?
    private var buttons: [Int: UIButton] = [:]
    private var targets: [Int: ObjectTarget] = [:]
    private var dragging: ObjectTarget?
    private var dragPoint = CGPoint.zero
    private var destination: Int?
    private var ticker: CADisplayLink?
    private let guide = UIView()
    private var layingOut = false
    private var startRect: CGRect?
    private var resizeSide: CGFloat?
    private var floating: FloatingPicture?
    private var cornerDots: [UIView] = []

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    func layout() {
        guard let surface, !layingOut else { return }
        let editor = surface.editor
        guard editor.bounds.width > 0, editor.bounds.height > 0 else { return }
        layingOut = true
        defer { layingOut = false }
        let manager = editor.layoutManager
        let inset = editor.textContainerInset
        let visible = editor.bounds.offsetBy(dx: -inset.left, dy: -inset.top)
        let glyphs = manager.glyphRange(forBoundingRect: visible, in: editor.textContainer)
        let range = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        guard range.location != NSNotFound, NSMaxRange(range) <= editor.textStorage.length else { return }
        var live: Set<Int> = []
        func place(_ block: BlockAttachment, _ index: Int, _ bounds: CGRect) {
            let rect = bounds.offsetBy(dx: inset.left, dy: inset.top)
            guard rect.intersects(editor.bounds) else { return }
            let target = ObjectTarget(id: index, model: block.model)
            if targets[index] != target {
                buttons.removeValue(forKey: index)?.removeFromSuperview()
                let button = makeButton(target)
                surface.addSubview(button)
                buttons[index] = button
                targets[index] = target
            }
            if index != dragging?.id || startRect == nil {
                buttons[index]?.frame = editor.convert(rect, to: surface)
            }
            live.insert(index)
        }
        let pictures = (editor.textContainer as? PaperContainer)?.pictures ?? []
        editor.textStorage.enumerateAttribute(.attachment, in: range) { value, run, _ in
            guard let block = value as? BlockAttachment else { return }
            for index in run.location..<NSMaxRange(run) {
                if block.model.flow != .inline && pictures.contains(where: { $0.index == index }) { continue }
                let glyph = manager.glyphRange(forCharacterRange: NSRange(location: index, length: 1),
                                               actualCharacterRange: nil)
                place(block, index, manager.boundingRect(forGlyphRange: glyph, in: editor.textContainer))
            }
        }
        for item in pictures { place(item.block, item.index, item.rect) }
        for index in Array(buttons.keys) where !live.contains(index) && index != dragging?.id {
            buttons.removeValue(forKey: index)?.removeFromSuperview()
            targets.removeValue(forKey: index)
        }
        updateSelection()
        if dragging != nil { surface.bringSubviewToFront(guide) }
    }

    func updateSelection() {
        cornerDots.forEach { $0.isHidden = true }
        for (index, button) in buttons {
            let selected = surface?.controls.selectedObject == targets[index]
            button.layer.borderWidth = selected ? 2 : 0
            button.layer.borderColor = UIColor.systemBlue.cgColor
            button.isSelected = selected
            if selected, targets[index]?.model.picture != nil {
                while cornerDots.count < 4 {
                    let dot = UIView(frame: CGRect(x: 0, y: 0, width: 13, height: 13))
                    dot.backgroundColor = .systemBlue
                    dot.layer.cornerRadius = 6.5
                    dot.layer.borderColor = UIColor.white.cgColor
                    dot.layer.borderWidth = 2
                    dot.isUserInteractionEnabled = false
                    cornerDots.append(dot)
                }
                for (n, dot) in cornerDots.enumerated() {
                    if dot.superview !== button { button.addSubview(dot) }
                    dot.isHidden = false
                    dot.center = CGPoint(x: n % 2 == 0 ? 5 : button.bounds.maxX - 5, y: n < 2 ? 5 : button.bounds.maxY - 5)
                }
            }
        }
    }

    private func makeButton(_ target: ObjectTarget) -> UIButton {
        let button = UIButton(type: .custom)
        button.accessibilityLabel = target.editTitle
        button.accessibilityValue = target.model.description
        button.accessibilityHint = String(localized: "Select, then activate again to edit.")
        button.accessibilityIdentifier = "document.object.\(target.id)"
        button.addAction(UIAction { [weak self] _ in
            guard let self, let controls = surface?.controls else { return }
            if controls.selectedObject == target || UIAccessibility.isVoiceOverRunning {
                controls.open(target)
            } else {
                controls.selectedObject = target
                updateSelection()
            }
        }, for: .primaryActionTriggered)
        let edit = UIAction(title: target.editTitle, image: UIImage(systemName: "pencil")) { [weak self] _ in
            self?.surface?.controls.open(target)
        }
        let up = UIAction(title: String(localized: "Move up"), image: UIImage(systemName: "arrow.up")) { [weak self] _ in
            self?.surface?.controls.step(target, down: false)
        }
        let down = UIAction(title: String(localized: "Move down"), image: UIImage(systemName: "arrow.down")) { [weak self] _ in
            self?.surface?.controls.step(target, down: true)
        }
        var menu: [UIMenuElement] = [edit, up, down]
        if target.model.picture != nil {
            menu.append(UIAction(title: String(localized: "Copy picture"), image: UIImage(systemName: "doc.on.doc")) { _ in
                if let picture = target.model.renderedPhoto(limit: 1800) { UIPasteboard.general.image = picture }
            })
            menu.append(UIAction(title: String(localized: "Replace picture"), image: UIImage(systemName: "photo")) { [weak self] _ in
                self?.surface?.controls.replaceImage = target
            })
            menu.append(UIMenu(title: String(localized: "Text wrapping"), children: PictureFlow.allCases.map { flow in
                UIAction(title: flow.title, state: flow == target.model.flow ? .on : .off) { [weak self] _ in
                    var next = target.model
                    next.placement = flow
                    self?.replace(next, target)
                }
            }))
        }
        let deleteTitle = target.model.picture != nil ? String(localized: "Delete picture") : String(localized: "Delete table")
        menu.append(UIAction(title: deleteTitle, image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            self?.surface?.controls.deleteObject(target)
        })
        button.menu = UIMenu(children: menu)
        button.showsMenuAsPrimaryAction = false
        let pan = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
        pan.maximumNumberOfTouches = 1
        button.addGestureRecognizer(pan)
        return button
    }

    private func replace(_ model: DocumentObject, _ target: ObjectTarget) {
        guard let surface else { return }
        do {
            try surface.controls.put(model, replacing: target)
            surface.controls.selectedObject = ObjectTarget(id: target.id, model: model)
            surface.editor.layoutIfNeeded()
        } catch {
            UIAccessibility.post(notification: .announcement, argument: DocumentExchange.message(for: error))
        }
    }

    private func previewDrag(_ pan: UIPanGestureRecognizer, surface: EditorSurface, rect: CGRect) {
        let delta = pan.translation(in: surface)
        var frame = rect
        if let side = resizeSide {
            let width = max(24, rect.width + delta.x * side)
            frame.size = CGSize(width: width, height: rect.height * width / max(1, rect.width))
            if side < 0 { frame.origin.x = rect.maxX - width }
        } else {
            frame = rect.offsetBy(dx: delta.x, dy: delta.y)
        }
        guide.frame = frame
    }

    @objc private func drag(_ pan: UIPanGestureRecognizer) {
        guard let surface else { return }
        dragPoint = pan.location(in: surface)
        switch pan.state {
        case .began:
            guard let key = buttons.first(where: { $0.value === pan.view })?.key, let target = targets[key] else { return }
            if target.model.picture != nil, let button = pan.view {
                let p = pan.location(in: button)
                if surface.controls.selectedObject == target,
                   min(p.x, button.bounds.width - p.x) <= 25, min(p.y, button.bounds.height - p.y) <= 25 {
                    resizeSide = p.x < button.bounds.midX ? -1 : 1
                }
                floating = (surface.editor.textContainer as? PaperContainer)?.pictures.first { $0.index == key }
                if resizeSide != nil || floating != nil { startRect = button.frame }
            }
            dragging = target
            surface.controls.selectedObject = target
            guide.backgroundColor = .systemBlue
            guide.isUserInteractionEnabled = false
            surface.addSubview(guide)
            if let rect = startRect {
                guide.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.16)
                guide.layer.borderColor = UIColor.systemBlue.cgColor
                guide.layer.borderWidth = 2
                previewDrag(pan, surface: surface, rect: rect)
                return
            }
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.preferredFramesPerSecond = 30
            link.add(to: .main, forMode: .common)
            ticker = link
            updateGuide()
        case .changed:
            if let rect = startRect { previewDrag(pan, surface: surface, rect: rect) }
            else { updateGuide() }
        case .ended:
            if let rect = startRect, let target = dragging {
                previewDrag(pan, surface: surface, rect: rect)
                var model = target.model
                let editor = surface.editor
                let paper = surface.controls.layout
                let frame = surface.convert(guide.frame, to: editor)
                let size = paper.bodySize
                if resizeSide != nil {
                    model.percent = min(model.flow == .wrap ? 72 : 100, max(10, Int((100 * frame.width / size.width).rounded())))
                } else if let floating {
                    let delta = CGPoint(x: frame.minX - editor.textContainerInset.left - floating.rect.minX,
                                        y: frame.minY - editor.textContainerInset.top - floating.rect.minY)
                    if surface.controls.moveGroup(target, by: delta) { cancelDrag(); return }
                    let x = frame.minX - editor.textContainerInset.left
                    let y = frame.minY - editor.textContainerInset.top - CGFloat(floating.sheet) * paper.pitch
                    model.left = max(0, min(1, x / max(1, size.width - frame.width)))
                    model.top = max(0, min(1, y / max(1, size.height - frame.height)))
                }
                cancelDrag()
                if model != target.model { replace(model, target) }
                return
            }
            updateGuide()
            let target = dragging
            let drop = destination
            cancelDrag()
            if let target, let drop { surface.controls.move(target, to: drop) }
        default: cancelDrag()
        }
    }

    @objc private func tick() {
        guard let surface else { cancelDrag(); return }
        let editor = surface.editor
        let dy = dragPoint.y < 35 ? -10.0 : (dragPoint.y > surface.bounds.height - 35 ? 10.0 : 0.0)
        if dy != 0 {
            editor.contentOffset = editor.bounded(CGPoint(x: editor.contentOffset.x, y: editor.contentOffset.y + CGFloat(dy)))
            updateGuide()
        }
    }

    private func updateGuide() {
        guard let surface, dragging != nil else { return }
        let editor = surface.editor
        let point = surface.convert(dragPoint, to: editor)
        guard let position = editor.closestPosition(to: point) else { return }
        let index = editor.offset(from: editor.beginningOfDocument, to: position)
        let string = editor.textStorage.string as NSString
        let range = string.paragraphRange(for: NSRange(location: min(string.length, max(0, index)), length: 0))
        guard let start = editor.position(from: editor.beginningOfDocument, offset: range.location),
              let end = editor.position(from: editor.beginningOfDocument, offset: NSMaxRange(range)) else { return }
        let top = editor.caretRect(for: start).minY
        let bottom = editor.caretRect(for: end)
        let y = NSMaxRange(range) == string.length ? bottom.maxY : bottom.minY
        let before = point.y < (top + y) / 2
        destination = before ? range.location : NSMaxRange(range)
        let inset = editor.textContainerInset.left
        let rule = CGRect(x: inset, y: before ? top : y, width: editor.textContainer.size.width, height: 2)
        guide.frame = editor.convert(rule, to: surface)
    }

    func cancelDrag() {
        resizeSide = nil
        startRect = nil
        floating = nil
        guide.layer.borderWidth = 0
        ticker?.invalidate()
        ticker = nil
        guide.removeFromSuperview()
        dragging = nil
        destination = nil
    }
}
