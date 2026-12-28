import PencilKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct PencilInput: Identifiable {
    let id = UUID()
    let file: PDFCopy
    let name: String
}

struct PencilPreview: View {
    let file: PDFCopy
    let url: URL?
    @State private var document: PDFDocument?
    @State private var annotating = false
    @State private var start = 0

    var body: some View {
        Group {
            if let document, document.pageCount > 0, !document.isLocked {
                PageCanvas(document: document)
                    .onReceive(NotificationCenter.default.publisher(for: .PDFViewPageChanged)) { event in
                        guard let viewer = event.object as? PDFView, viewer.document === document,
                              let page = viewer.currentPage else { return }
                        start = document.index(for: page)
                    }
            } else {
                ContentUnavailableView("PDF unavailable", systemImage: "doc.badge.ellipsis")
            }
        }
        .onAppear { if document == nil { document = PDFDocument(data: file.data) } }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Apple Pencil", systemImage: "applepencil") { annotating = true }
                    .labelStyle(.titleAndIcon)
                    .disabled(document == nil || document?.isLocked == true)
            }
        }
        .fullScreenCover(isPresented: $annotating) {
            PencilPDF(file: file, name: url?.lastPathComponent ?? "WordCraft.pdf", start: start)
        }
    }
}

enum WritingTip: CaseIterable {
    case graphite, ballpoint, fountain, eraser, marker

    var title: LocalizedStringKey {
        switch self {
        case .graphite: return "Graphite pencil"
        case .ballpoint: return "Ballpoint pen"
        case .fountain: return "Fountain pen"
        case .eraser: return "Stroke eraser"
        case .marker: return "Highlight pen"
        }
    }
    var symbol: String {
        switch self {
        case .graphite: return "pencil"
        case .ballpoint: return "pencil.tip"
        case .fountain: return "pencil.tip.crop.circle"
        case .eraser: return "eraser"
        case .marker: return "highlighter"
        }
    }
    func tool(color: UIColor) -> PKTool {
        switch self {
        case .graphite: return PKInkingTool(.pencil, color: color, width: 3)
        case .ballpoint: return PKInkingTool(.pen, color: color, width: 1.6)
        case .fountain: return PKInkingTool(.fountainPen, color: color, width: 4)
        case .eraser: return PKEraserTool(.vector)
        case .marker: return PKInkingTool(.marker, color: color.withAlphaComponent(0.45), width: 18)
        }
    }
}

// One coordinate system in PDF points for the paper, strokes and printed copy.
// PDFKit applies the crop box and rotation when drawing in a bottom-left context.
enum PencilPaper {
    static func size(_ page: PDFPage) -> CGSize? {
        let bounds = page.bounds(for: .cropBox)
        let size = abs(page.rotation % 180) == 90
            ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        guard size.width.isFinite, size.height.isFinite,
              (1...14400).contains(size.width), (1...14400).contains(size.height) else { return nil }
        return size
    }

    static func draw(_ page: PDFPage, height: CGFloat, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)
        page.draw(with: .cropBox, to: context)
        context.restoreGState()
    }

    static func permitted(_ document: PDFDocument) -> Bool {
        !document.isLocked && !document.isEncrypted && document.allowsCommenting &&
        document.allowsCopying && document.pageCount > 0
    }

    // Only replace annotated pages, on an independent document. Flattening makes
    // the strokes visible outside WordCraft, including in printed copies.
    static func export(_ input: PDFCopy, drawings: [Int: Data]) throws -> PDFCopy {
        guard let doc = PDFDocument(data: input.data), permitted(doc) else { throw CocoaError(.fileReadNoPermission) }
        let count = doc.pageCount
        if drawings.isEmpty { return input }
        for (index, bytes) in drawings {
            try Task.checkCancellation()
            try autoreleasepool {
                guard (0..<count).contains(index), let page = doc.page(at: index), let size = Self.size(page)
                else { throw CocoaError(.fileReadCorruptFile) }
                let drawing = try PKDrawing(data: bytes)
                if drawing.strokes.isEmpty { return }
                let bounds = CGRect(origin: .zero, size: size)
                let scale = min(3, 4096 / max(size.width, size.height))
                let ink = drawing.image(from: bounds, scale: scale)
                let rendered = UIGraphicsPDFRenderer(bounds: bounds).pdfData { renderer in
                    renderer.beginPage()
                    draw(page, height: size.height, in: renderer.cgContext)
                    ink.draw(in: bounds)
                }
                guard let printed = PDFDocument(data: rendered)?.page(at: 0) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                doc.insert(printed, at: index)
                doc.removePage(at: index + 1)
            }
        }
        guard let result = doc.dataRepresentation(), PDFDocument(data: result)?.pageCount == count
        else { throw CocoaError(.fileWriteUnknown) }
        return PDFCopy(data: result)
    }
}

final class InkCanvas: PKCanvasView {
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }
}

@MainActor
final class PencilBook: NSObject, ObservableObject, PKCanvasViewDelegate {
    let source: PDFCopy
    let document: PDFDocument?
    let canvas = InkCanvas()
    @Published private(set) var index: Int
    @Published private(set) var dirty = false
    @Published var active = true { didSet { canvas.isUserInteractionEnabled = active } }
    @Published var tip = WritingTip.ballpoint { didSet { select() } }
    @Published var penColor = UIColor(red: 0.06, green: 0.16, blue: 0.32, alpha: 1) { didSet { select() } }
    @Published var markerColor = UIColor.yellow { didSet { select() } }
    private var pages: [Int: PKDrawing] = [:]
    var page: PDFPage? { document?.page(at: index) }

    init(file: PDFCopy, start: Int) {
        source = file
        let pdf = PDFDocument(data: file.data)
        document = pdf
        index = (0..<(pdf?.pageCount ?? 0)).contains(start) ? start : 0
        super.init()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.drawingPolicy = .pencilOnly
        canvas.isScrollEnabled = false
        canvas.bounces = false
        canvas.undoManager?.levelsOfUndo = 60
        canvas.delegate = self
        canvas.accessibilityLabel = String(localized: "PDF handwriting")
        select()
    }

    private func select() { canvas.tool = tip.tool(color: tip == .marker ? markerColor : penColor) }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { capture() }

    func capture() {
        let latest = canvas.drawing
        guard latest != (pages[index] ?? PKDrawing()) else { return }
        pages[index] = latest.strokes.isEmpty ? nil : latest
        dirty = true
    }

    func move(to next: Int) {
        guard let document, (0..<document.pageCount).contains(next), next != index else { return }
        capture()
        canvas.delegate = nil
        index = next
        canvas.drawing = pages[next] ?? PKDrawing()
        canvas.undoManager?.removeAllActions()
        canvas.delegate = self
    }

    func snapshot() -> [Int: Data] {
        capture()
        return pages.mapValues { $0.dataRepresentation() }
    }

    func saved() { dirty = false }
}

private final class PaperBacking: UIView {
    var page: PDFPage? { didSet { setNeedsDisplay() } }
    override func draw(_ rect: CGRect) {
        guard let page, let context = UIGraphicsGetCurrentContext() else { return }
        PencilPaper.draw(page, height: bounds.height, in: context)
    }
}

// The outer scroll view accepts fingers for navigation. The transparent canvas
// receives Pencil events only. Both layers share every zoom and pan transform.
final class PaperScroll: UIScrollView, UIScrollViewDelegate {
    private let paper = PaperBacking()
    private var viewport = CGSize.zero

    func display(_ page: PDFPage, canvas: InkCanvas, size: CGSize) {
        guard paper.page !== page else { return }
        delegate = self
        backgroundColor = .systemGroupedBackground
        contentInsetAdjustmentBehavior = .never
        panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue),
                                                 NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        minimumZoomScale = 0.01
        maximumZoomScale = 8
        zoomScale = 1
        paper.page = page
        paper.frame = CGRect(origin: .zero, size: size)
        paper.backgroundColor = .white
        paper.clipsToBounds = true
        paper.contentScaleFactor = min(3, 4096 / max(size.width, size.height))
        if paper.superview == nil { addSubview(paper) }
        canvas.frame = paper.bounds
        canvas.contentSize = size
        if canvas.superview !== paper { paper.addSubview(canvas) }
        contentSize = size
        viewport = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, paper.bounds.width > 0, viewport != bounds.size else { return }
        let initial = viewport == .zero
        let ratio = initial ? 1 : zoomScale / minimumZoomScale
        viewport = bounds.size
        let fit = max(0.01, min((bounds.width - 24) / paper.bounds.width, (bounds.height - 24) / paper.bounds.height))
        maximumZoomScale = max(5, fit * 5)
        minimumZoomScale = fit
        zoomScale = min(maximumZoomScale, max(1, ratio) * fit)
        centerPaper()
        if initial { contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top) }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { paper }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerPaper() }
    private func centerPaper() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }
}

private struct PaperSurface: UIViewRepresentable {
    let page: PDFPage
    let size: CGSize
    let canvas: InkCanvas
    func makeUIView(context: Context) -> PaperScroll { PaperScroll() }
    func updateUIView(_ view: PaperScroll, context: Context) {
        view.display(page, canvas: canvas, size: size)
    }
}

@MainActor
struct PencilPDF: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var book: PencilBook
    let name: String
    @State private var output: PDFCopy?
    @State private var exporting = false
    @State private var preparing = false
    @State private var confirmClose = false
    @State private var guide = false
    @State private var error: String?
    private let green = Color(red: 0.19, green: 0.39, blue: 0.17)

    init(file: PDFCopy, name: String, start: Int = 0) {
        _book = StateObject(wrappedValue: PencilBook(file: file, start: start))
        self.name = name
    }

    private var copyName: String {
        let base = (name as NSString).pathExtension.lowercased() == "pdf"
            ? (name as NSString).deletingPathExtension : name
        return base + String(localized: "-Notes")
    }

    private func close() {
        book.capture()
        if book.dirty { confirmClose = true } else { dismiss() }
    }

    private func save() {
        let snapshot = book.snapshot()
        let input = book.source
        preparing = true
        Task {
            defer { preparing = false }
            do {
                output = try await Task.detached(priority: .userInitiated) {
                    try PencilPaper.export(input, drawings: snapshot)
                }.value
                exporting = true
            } catch { self.error = String(localized: "The annotated PDF could not be created.") }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button("Done", action: close)
                .frame(minHeight: 44).keyboardShortcut(.cancelAction)
                .confirmationDialog("Close PDF notes?", isPresented: $confirmClose, titleVisibility: .visible) {
                    Button("Save PDF copy", action: save)
                    Button("Discard unsaved changes", role: .destructive) { dismiss() }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("Save the annotated copy before closing.") }
            Spacer(minLength: 0)
            Button {
                book.active.toggle()
            } label: {
                Label("Apple Pencil", systemImage: book.active ? "checkmark.circle.fill" : "applepencil")
                    .font(.subheadline.bold()).padding(.horizontal, 12).frame(minHeight: 40)
                    .background(book.active ? green : Color.white.opacity(0.13), in: Capsule())
            }
            .accessibilityValue(book.active ? Text("Pencil on") : Text("Pencil off"))
            .keyboardShortcut("d", modifiers: [.command, .shift])
            Spacer(minLength: 0)
            Button("Test checklist 9.0", systemImage: "checklist") { guide = true }
                .labelStyle(.iconOnly).frame(minWidth: 40, minHeight: 44)
            Button("Save PDF copy", systemImage: "square.and.arrow.down", action: save)
                .labelStyle(.titleAndIcon).font(.subheadline.bold()).frame(minHeight: 44)
                .keyboardShortcut("s")
                .disabled(book.document.map(PencilPaper.permitted) != true)
        }
        .lineLimit(1).minimumScaleFactor(0.74)
        .padding(.horizontal, 14).padding(.vertical, 4)
        .foregroundStyle(.white).background(Color(red: 0.10, green: 0.26, blue: 0.49))
    }

    private var palette: some View {
        HStack(spacing: 5) {
            ForEach(WritingTip.allCases, id: \.self) { tip in
                Button {
                    book.tip = tip
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tip.symbol).font(.title3)
                        Text(tip.title).font(.caption.weight(.medium))
                    }
                    .frame(minWidth: 67, minHeight: 52).padding(.horizontal, 3)
                    .background(book.tip == tip ? green : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(book.tip == tip ? Color.white : Color.primary)
                }
                .accessibilityAddTraits(book.tip == tip ? .isSelected : [])
            }
            if book.tip != .eraser {
                ColorPicker("Ink color", selection: Binding(
                    get: { Color(uiColor: book.tip == .marker ? book.markerColor : book.penColor) },
                    set: { if book.tip == .marker { book.markerColor = UIColor($0) } else { book.penColor = UIColor($0) } }
                ), supportsOpacity: false).labelsHidden().frame(width: 44, height: 44)
            }
            Divider().frame(height: 32)
            Button("Undo", systemImage: "arrow.uturn.backward") { book.canvas.undoManager?.undo() }
                .labelStyle(.iconOnly).frame(width: 44, height: 44).keyboardShortcut("z")
            Button("Redo", systemImage: "arrow.uturn.forward") { book.canvas.undoManager?.redo() }
                .labelStyle(.iconOnly).frame(width: 44, height: 44).keyboardShortcut("z", modifiers: [.command, .shift])
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    private func navigation(_ count: Int) -> some View {
        HStack {
            Button("Previous page", systemImage: "chevron.left") { book.move(to: book.index - 1) }
                .labelStyle(.iconOnly).frame(width: 44, height: 44).disabled(book.index == 0)
            Menu {
                ForEach(0..<count, id: \.self) { index in
                    Button { book.move(to: index) } label: { Text(verbatim: String(localized: "Page") + " \(index + 1)") }
                }
            } label: {
                Text(verbatim: "\(book.index + 1) / \(count)").monospacedDigit().frame(minHeight: 44)
            }
            Button("Next page", systemImage: "chevron.right") { book.move(to: book.index + 1) }
                .labelStyle(.iconOnly).frame(width: 44, height: 44).disabled(book.index + 1 >= count)
            Spacer()
            if book.dirty { Label("Unsaved", systemImage: "pencil.circle").font(.caption.bold()) }
            Text(book.active ? LocalizedStringKey("Write with Pencil. Zoom with two fingers.") : LocalizedStringKey("Reading mode. Tap Apple Pencil to write."))
                .font(.caption).foregroundStyle(.secondary)
        }.padding(.horizontal, 12)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let doc = book.document, PencilPaper.permitted(doc) {
                if book.active {
                    ScrollView(.horizontal, showsIndicators: false) { palette }
                        .scrollBounceBehavior(.basedOnSize).fixedSize(horizontal: false, vertical: true)
                    Divider()
                }
                if let page = book.page, let size = PencilPaper.size(page) {
                    PaperSurface(page: page, size: size, canvas: book.canvas)
                } else {
                    ContentUnavailableView("PDF unavailable", systemImage: "doc.badge.ellipsis")
                }
                Divider()
                navigation(doc.pageCount)
            } else {
                ContentUnavailableView("PDF unavailable", systemImage: "lock.doc",
                                       description: Text("Use an unprotected PDF that allows annotations."))
            }
        }
        .disabled(preparing || exporting)
        .overlay {
            if preparing { ProgressView("Preparing copy…").padding(20).background(.regularMaterial, in: Capsule()) }
        }
        .interactiveDismissDisabled()
        .sheet(isPresented: $guide) { TestChecklist(version: .pencil) }
        .fileExporter(isPresented: $exporting, document: output, contentType: .pdf, defaultFilename: copyName) { result in
            switch result {
            case .success: book.saved()
            case .failure(let issue): error = DocumentExchange.message(for: issue)
            }
            output = nil
        }
        .alert("Document Error", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(verbatim: error ?? "") }
    }
}
