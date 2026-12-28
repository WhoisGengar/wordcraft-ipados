import SwiftUI
import WebKit
import UniformTypeIdentifiers

// The official 0.22.0 distribution shares WordApp with the desktop product.
// Its documented page-host protocol transfers file bytes, never device paths.
struct DesktopInput: Identifiable, Sendable {
    static let extensions = ["docx", "doc", "odt", "rtf", "txt", "html", "htm", "md", "tex"]
    static var types: [UTType] {
        Array(Set(extensions.compactMap { UTType(filenameExtension: $0) }))
    }

    init(file: URL) throws {
        guard Self.extensions.contains(file.pathExtension.lowercased()) else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        name = file.lastPathComponent
        bytes = try DocumentExchange.readBytes(from: file)
    }

    let id = UUID()
    let bytes: Data
    let name: String

    init(copy: DOCXCopy, url: URL?) {
        bytes = copy.data
        name = (url?.deletingPathExtension().lastPathComponent ?? "WordCraft") + ".docx"
    }
}

final class DesktopOutput: Identifiable {
    let id = UUID()
    let url: URL
    private let folder: URL

    init(name: String, data: Data) throws {
        let file = (name as NSString).lastPathComponent
        let ext = (file as NSString).pathExtension.lowercased()
        guard !data.isEmpty, !ext.isEmpty, ext.count <= 12, ext.allSatisfy({ $0.isLetter || $0.isNumber }),
              !file.hasPrefix("."), !file.contains("\\"), !file.contains(":") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let base = String((file as NSString).deletingPathExtension.prefix(48))
        let suffix = String(localized: "-Copy")
        let safe = base.hasSuffix(suffix) ? base : base + suffix
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
        url = folder.appendingPathComponent(safe).appendingPathExtension(ext)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    deinit { try? FileManager.default.removeItem(at: folder) }
}

private struct ExportPicker: UIViewControllerRepresentable {
    let output: DesktopOutput
    let finish: (Bool) -> Void

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let finish: (Bool) -> Void
        init(_ finish: @escaping (Bool) -> Void) { self.finish = finish }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            finish(!urls.isEmpty)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(false) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [output.url], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}
}

// Serve only immutable bundled resources and this session's selected bytes.
// There is no HTTP listener, folder access, remote navigation or user script input.
final class DesktopAssets: NSObject, WKURLSchemeHandler {
    static let scheme = "wordcraft-pc"
    let source: DesktopInput

    init(source: DesktopInput) { self.source = source }

    func resource(_ url: URL) throws -> (Data, String) {
        guard url.scheme == Self.scheme, url.host == "local" else { throw URLError(.badURL) }
        let path = url.path
        if path == "/input" { return (source.bytes, "application/octet-stream") }
        let mime = ["/index.html": "text/html; charset=utf-8",
                    "/wordcraft-web-31334cfd0ac1d6f9.js": "text/javascript",
                    "/snippets/eframe-d31a8450ea12dfc1/inline0.js": "text/javascript",
                    "/wordcraft-web-31334cfd0ac1d6f9_bg.wasm": "application/wasm"]
        guard let type = mime[path], let root = Bundle.main.resourceURL else { throw URLError(.fileDoesNotExist) }
        let file = root.appendingPathComponent("Desktop").appendingPathComponent(String(path.dropFirst()))
        return (try Data(contentsOf: file, options: .mappedIfSafe), type)
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        do {
            guard let url = urlSchemeTask.request.url else { throw URLError(.badURL) }
            let (data, type) = try resource(url)
            let policy = "default-src 'none'; script-src wordcraft-pc: 'unsafe-inline' 'wasm-unsafe-eval'; " +
                "style-src 'unsafe-inline'; connect-src wordcraft-pc:; img-src blob: data:; base-uri 'none'; form-action 'none'"
            let headers = ["Content-Type": type, "Content-Length": String(data.count),
                           "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store",
                           "Content-Security-Policy": policy]
            guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)
            else { throw URLError(.badServerResponse) }
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        } catch { urlSchemeTask.didFailWithError(error) }
    }
    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}

@MainActor
final class DesktopSession: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    @Published var ready = false
    @Published var dirty = false
    @Published var error: String?
    @Published var output: DesktopOutput?
    @Published var annotation: PencilInput?
    private var annotateNextPDF = false
    @Published var exporting = false
    @Published var busy = false
    @Published var stopped = false
    weak var web: WKWebView?
    private var bytes = Data()
    private var expected = 0
    private var name = ""
    private var failedSave = false
    private var pending: DesktopOutput?
    var needsConfirmation: Bool { dirty || busy || failedSave || pending != nil }

    // Only the adapter for the release's documented canvas events lives here.
    // Send small blocks rather than expanding an entire illustrated file into
    // a single cross-process string. The file name is passed as a typed argument.
    static let adapter = """
    (() => {
        const send = payload => window.webkit.messageHandlers.pc.postMessage(payload);
        Object.defineProperties(navigator, {
            language: {value:'de-DE'}, languages: {value:['de-DE','de']}
        });
        document.addEventListener('readystatechange', () => {
            if (document.readyState !== 'interactive') return;
            const canvas = document.getElementById('wordcraft_canvas');
            canvas.addEventListener('wordcraft:ready', () => send({kind:'ready'}));
            canvas.addEventListener('wordcraft:failed', () => send({kind:'failed'}));
            canvas.addEventListener('wordcraft:dirty', e => send({kind:'dirty', value:e.detail.dirty}));
            canvas.addEventListener('wordcraft:save', e => {
                try {
                    const bytes = new Uint8Array(e.detail.bytes);
                    send({kind:'start', name:e.detail.name, size:bytes.length});
                    for(let i=0; i<bytes.length; i+=24576)
                        send({kind:'chunk', data:btoa(String.fromCharCode(...bytes.subarray(i,i+24576)))});
                    send({kind:'finish'});
                } catch { send({kind:'writeError'}); }
            });
        });
    })();
    """

    func makeWebView(input: DesktopInput) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.setURLSchemeHandler(DesktopAssets(source: input), forURLScheme: DesktopAssets.scheme)
        config.userContentController.addUserScript(WKUserScript(source: Self.adapter, injectionTime: .atDocumentStart,
                                                                 forMainFrameOnly: true))
        config.userContentController.add(self, name: "pc")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self
        view.scrollView.isScrollEnabled = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        web = view
        name = input.name
        if let url = URL(string: "wordcraft-pc://local/index.html") {
            view.load(URLRequest(url: url))
        }
        return view
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.request.url?.absoluteString == "wordcraft-pc://local/index.html"
                        && navigationAction.targetFrame?.isMainFrame == true ? .allow : .cancel)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { stop() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { stop() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { stop() }

    func stop() {
        ready = false
        stopped = true
        annotateNextPDF = false
        busy = false
        error = String(localized: "PC mode unavailable. The original is unchanged. Unsaved changes may be lost.")
    }

    private func receiveDocument() async {
        guard let web, !stopped else { return }
        do {
            _ = try await web.callAsyncJavaScript("""
                const response = await fetch('wordcraft-pc://local/input');
                if(!response.ok) throw new Error();
                const bytes = await response.arrayBuffer();
                const canvas = document.getElementById('wordcraft_canvas');
                canvas.dispatchEvent(new CustomEvent('wordcraft:open', {detail:{name,bytes}}));
                """, arguments: ["name": name], in: nil, contentWorld: .page)
            ready = !stopped
        } catch { stop() }
    }

    func save(pdf: Bool, annotate: Bool = false) async {
        guard let web, ready, !busy, !exporting, annotation == nil else { return }
        annotateNextPDF = pdf && annotate
        busy = true
        do {
            _ = try await web.callAsyncJavaScript("await window.wordcraft.execute(command, {});",
                arguments: ["command": pdf ? "file.exportPdf" : "file.save"], in: nil, contentWorld: .page)
            if busy && expected == 0 { try await Task.sleep(for: .seconds(2)) }
            if busy && expected == 0 { writeError() }
        } catch { writeError() }
    }

    private func writeError() {
        annotateNextPDF = false
        bytes = Data()
        expected = 0
        busy = false
        failedSave = true
        error = String(localized: "The copy could not be saved. Try again before closing.")
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.webView === web, message.frameInfo.request.url?.host == "local",
              let fields = message.body as? [String: Any], let kind = fields["kind"] as? String else { return }
        switch kind {
        case "ready": Task { await receiveDocument() }
        case "dirty": dirty = fields["value"] as? Bool ?? true
        case "failed": stop()
        case "writeError": writeError()
        case "start":
            guard let size = fields["size"] as? Int, (1...536_870_912).contains(size),
                  let file = fields["name"] as? String, !exporting else { writeError(); return }
            bytes = Data()
            name = file
            expected = size
            busy = true
        case "chunk":
            guard expected > 0 else { return }
            guard let encoded = fields["data"] as? String, let part = Data(base64Encoded: encoded),
                  part.count <= expected - bytes.count else { writeError(); return }
            bytes.append(part)
        case "finish":
            guard expected > 0, bytes.count == expected else { writeError(); return }
            do {
                if annotateNextPDF {
                    annotateNextPDF = false
                    guard (name as NSString).pathExtension.lowercased() == "pdf" else { writeError(); return }
                    annotation = PencilInput(file: PDFCopy(data: bytes), name: name)
                    bytes = Data()
                    expected = 0
                    busy = false
                    return
                }
                let file = try DesktopOutput(name: name, data: bytes)
                pending = file
                output = file
                bytes = Data()
                expected = 0
                busy = false
                exporting = true
            } catch { writeError() }
        default: break
        }
    }

    func finish(_ saved: Bool) {
        exporting = false
        if saved {
            pending = nil
            failedSave = false
            output = nil
        }
    }

    func retry() { if pending != nil { exporting = true } }
    var canRetry: Bool { pending != nil }
}

struct DesktopSurface: UIViewRepresentable {
    @ObservedObject var session: DesktopSession
    let input: DesktopInput

    func makeUIView(context: Context) -> WKWebView { session.makeWebView(input: input) }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: ()) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "pc")
        uiView.stopLoading()
    }
}

struct DesktopEditor: View {
    let input: DesktopInput
    @Environment(\.dismiss) private var dismiss
    @StateObject private var session = DesktopSession()
    @State private var confirmClose = false
    @State private var showGuide = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button("Close PC mode", systemImage: "xmark") {
                    if session.needsConfirmation { confirmClose = true } else { dismiss() }
                }.labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                .confirmationDialog("Close PC mode?", isPresented: $confirmClose, titleVisibility: .visible) {
                    Button("Discard unsaved changes", role: .destructive) { dismiss() }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("Save your changes as a separate file before closing.") }
                if session.dirty || session.canRetry {
                    Label("Unsaved", systemImage: "pencil.circle").font(.caption.bold()).lineLimit(1)
                } else {
                    Text("PC mode").font(.subheadline.bold()).lineLimit(1)
                }
                Spacer()
                Button("Test checklist 9.0", systemImage: "checklist") { showGuide = true }
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                Button("Apple Pencil", systemImage: "applepencil") {
                    Task { await session.save(pdf: true, annotate: true) }
                }
                .labelStyle(.titleAndIcon).fixedSize()
                .frame(minHeight: 44)
                .disabled(!session.ready || session.busy || session.canRetry)
                Button("PDF") { Task { await session.save(pdf: true) } }
                    .disabled(!session.ready || session.busy || session.canRetry)
                    .frame(minWidth: 44, minHeight: 44)
                if session.canRetry {
                    Menu {
                        Button("Save current version") { Task { await session.save(pdf: false) } }
                            .disabled(!session.ready)
                        Button("Retry last export") { session.retry() }
                    } label: {
                        Label("Retry saving", systemImage: "arrow.clockwise")
                    }
                    .disabled(session.busy)
                } else {
                    Button("Save a copy") { Task { await session.save(pdf: false) } }
                        .buttonStyle(.borderedProminent).tint(.white)
                        .foregroundStyle(Color(red: 0.1, green: 0.26, blue: 0.49))
                        .disabled(!session.ready || session.busy)
                }
            }.padding(.horizontal, 12).foregroundStyle(.white)
            .background(Color(red: 0.1, green: 0.26, blue: 0.49))
            DesktopSurface(session: session, input: input)
                .overlay {
                    if session.stopped {
                        ContentUnavailableView("PC mode unavailable", systemImage: "exclamationmark.triangle")
                            .background(.regularMaterial)
                    } else if !session.ready || session.busy {
                        ProgressView(session.busy ? LocalizedStringKey("Preparing copy…") : LocalizedStringKey("Opening PC mode…"))
                            .padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
        }
        .interactiveDismissDisabled()
        .sheet(isPresented: $showGuide) { TestChecklist(version: .pencil) }
        .fullScreenCover(item: $session.annotation) { PencilPDF(file: $0.file, name: $0.name) }
        .sheet(isPresented: $session.exporting) {
            if let file = session.output {
                ExportPicker(output: file) { session.finish($0) }
            }
        }
        .alert("Document Error", isPresented: Binding(get: { session.error != nil },
                set: { if !$0 { session.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(verbatim: session.error ?? "") }
        .task {
            try? await Task.sleep(for: .seconds(90))
            if !Task.isCancelled && !session.ready && !session.stopped { session.stop() }
        }
    }
}
