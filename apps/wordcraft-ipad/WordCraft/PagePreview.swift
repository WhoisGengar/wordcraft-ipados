import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PagePreview: View {
    let source: RichDocument
    let filename: String
    @Environment(\.dismiss) private var dismiss
    @Binding var layout: PageLayout
    @State private var preview: Preview?
    @State private var failure: String?
    @State private var annotating = false
    @State private var exporting = false
    @State private var actionError: String?

    private struct Preview {
        let layout: PageLayout
        let file: PDFCopy
        let document: PDFDocument
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                options
                Divider()
                if let preview, preview.layout == layout {
                    PageCanvas(document: preview.document)
                        .fullScreenCover(isPresented: $annotating) {
                            PencilPDF(file: preview.file, name: filename)
                        }
                    Divider()
                    HStack {
                        Text(verbatim: String(preview.document.pageCount))
                        Text(verbatim: preview.document.pageCount == 1 ? String(localized: "Page") : String(localized: "Pages"))
                        Spacer()
                        PrintButton(data: preview.file.data, filename: filename, error: $actionError)
                            .fixedSize()
                        Button("Save PDF", systemImage: "square.and.arrow.down") { exporting = true }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut("s")
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                } else if let failure {
                    ContentUnavailableView {
                        Label("Preview unavailable", systemImage: "doc.badge.ellipsis")
                    } description: {
                        Text(verbatim: failure)
                    }
                } else {
                    ProgressView("Preparing pages…").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Print preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Apple Pencil", systemImage: "applepencil") { annotating = true }
                        .labelStyle(.titleAndIcon).disabled(preview == nil)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
            .task(id: layout) { await update(layout) }
            .fileExporter(isPresented: $exporting, document: preview?.file, contentType: .pdf,
                          defaultFilename: filename) { result in
                if case .failure(let error) = result { actionError = DocumentExchange.message(for: error) }
            }
            .alert("Document Error", isPresented: Binding(
                get: { actionError != nil }, set: { if !$0 { actionError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: { Text(actionError ?? "") }
        }
    }

    private var options: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 20) {
                Picker("Paper size", selection: $layout.paper) {
                    ForEach(PageLayout.Paper.allCases, id: \.self) { paper in
                        Text(verbatim: paper.rawValue).tag(paper)
                    }
                }
                Picker("Orientation", selection: $layout.landscape) {
                    Text("Portrait").tag(false)
                    Text("Landscape").tag(true)
                }
                Menu {
                    Picker("Margins", selection: $layout.marginMM) {
                        ForEach([10, 15, 20, 25, 30], id: \.self) { value in
                            Text(verbatim: String(value) + " mm").tag(value)
                        }
                    }
                } label: {
                    HStack {
                        Text("Margins")
                        Text(verbatim: String(layout.marginMM) + " mm")
                        Image(systemName: "chevron.down").font(.caption)
                    }
                }
                Toggle("Page numbers", isOn: $layout.numbered).fixedSize()
                Toggle("Include page total", isOn: $layout.totalEnabled)
                    .disabled(!layout.numbered).fixedSize()
            }
            .pickerStyle(.menu)
            .frame(minHeight: 48)
            .padding(.horizontal)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @MainActor private func update(_ options: PageLayout) async {
        preview = nil
        failure = nil
        let snapshot = source
        let work = Task.detached(priority: .userInitiated) { try options.render(snapshot) }
        do {
            let file = try await withTaskCancellationHandler(operation: {
                try await work.value
            }, onCancel: { work.cancel() })
            try Task.checkCancellation()
            guard let document = PDFDocument(data: file.data), document.pageCount > 0 else {
                throw PageLayout.RenderError.noProgress
            }
            preview = Preview(layout: options, file: file, document: document)
        } catch {
            guard !Task.isCancelled else { return }
            switch error {
            case PageLayout.RenderError.attachment:
                failure = String(localized: "Remove embedded objects from a copy before creating a PDF.")
            case PageLayout.RenderError.notes:
                failure = String(localized: "Shorten the footnotes on this page or convert them to endnotes.")
            case PageLayout.RenderError.tooLong:
                failure = String(localized: "This document exceeds the limit of 1,000 PDF pages.")
            default:
                failure = String(localized: "Text does not fit the page. Try larger paper or narrower margins.")
            }
        }
    }
}

struct PageCanvas: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .systemGroupedBackground
        view.document = document
        view.autoScales = true
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document {
            view.document = document
            view.autoScales = true
        }
    }
}

// Anchor the iPad print popover to the button in the current document window.
private struct PrintButton: UIViewRepresentable {
    let data: Data
    let filename: String
    @Binding var error: String?

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.bordered()
        configuration.image = UIImage(systemName: "printer")
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        button.configuration = configuration
        button.accessibilityLabel = String(localized: "Print")
        button.addInteraction(UIToolTipInteraction(defaultToolTip: String(localized: "Print")))
        button.addTarget(context.coordinator, action: #selector(Coordinator.printPDF(_:)), for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.source = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(source: self) }

    @MainActor final class Coordinator: NSObject {
        var source: PrintButton
        init(source: PrintButton) { self.source = source }

        @objc func printPDF(_ button: UIButton) {
            let message = String(localized: "Printing is unavailable. Save the PDF and try again later.")
            guard UIPrintInteractionController.isPrintingAvailable else {
                source.error = message
                return
            }
            let controller = UIPrintInteractionController.shared
            let info = UIPrintInfo(dictionary: nil)
            info.jobName = source.filename
            info.outputType = .general
            controller.printInfo = info
            controller.printingItem = source.data
            let shown = controller.present(from: button.bounds, in: button, animated: true) { [weak self] _, _, error in
                if error != nil { self?.source.error = message }
            }
            if !shown { source.error = message }
        }
    }
}
