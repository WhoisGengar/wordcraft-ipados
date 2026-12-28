import PencilKit
import WebKit
import QuickLook
import UniformTypeIdentifiers
import SwiftUI
import PDFKit
import UIKit
import XCTest
@testable import WordCraft

private final class TestTextView: UITextView {
    let history = UndoManager()
    override var undoManager: UndoManager? { history }
}

final class WordCraftTests: XCTestCase {
    @MainActor
    func testTypingFlowsAcrossSheetsAndDeletionRemovesEmptySheets() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let editor = NavigationStack {
            DocumentEditor(document: .constant(RichDocument()), fileURL: nil)
                .navigationTitle("Seitenwechsel")
                .navigationBarTitleDisplayMode(.inline)
        }
        window.rootViewController = UIHostingController(rootView: editor)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(10)
        while descendant(PaperTextView.self, in: window) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let view = try XCTUnwrap(descendant(PaperTextView.self, in: window))
        view.becomeFirstResponder()
        view.insertText("Erste Zeile")
        view.layoutIfNeeded()
        XCTAssertEqual(view.sheetCount, 1)
        let lines = (1...90).map { "Absatz \($0) auf der Reise durch die Alpen." }.joined(separator: "\n")
        view.insertText("\n" + lines)
        view.layoutIfNeeded()
        let layout = PageLayout()
        XCTAssertGreaterThan(view.sheetCount, 1)
        let manager = view.layoutManager
        let glyphs = manager.glyphRange(for: view.textContainer)
        var firstLines: [Int: String] = [:]
        manager.enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, range, _ in
            let sheet = layout.pageIndex(at: line.minY)
            let top = CGFloat(sheet) * layout.pitch
            XCTAssertGreaterThanOrEqual(line.minY, top - 0.1)
            XCTAssertLessThanOrEqual(line.maxY, top + layout.bodySize.height + 0.1)
            if firstLines[sheet] == nil {
                let chars = manager.characterRange(forGlyphRange: range, actualGlyphRange: nil)
                firstLines[sheet] = view.textStorage.attributedSubstring(from: chars).string.trimmingCharacters(in: .newlines)
            }
        }
        XCTAssertEqual(firstLines.count, view.sheetCount)
        let pdf = try XCTUnwrap(PDFDocument(data: layout.render(RichDocument(text: view.attributedText)).data))
        XCTAssertEqual(pdf.pageCount, view.sheetCount)
        for (index, line) in firstLines {
            XCTAssertTrue(pdf.page(at: index)?.string?.contains(line) == true, line)
        }
        view.selectedRange = NSRange(location: 0, length: view.textStorage.length)
        view.insertText("Ein kurzer Absatz")
        view.layoutIfNeeded()
        XCTAssertEqual(view.sheetCount, 1)
        XCTAssertEqual(view.text, "Ein kurzer Absatz")
    }

    @MainActor
    func testScrollAcrossPageBoundary() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let text = NSMutableAttributedString(string: "Entlang der Küste\n\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 26)])
        let body = "Der Weg vom Hafen führt über die Dünen zum Leuchtturm. Auf der anderen Seite der Bucht zieht ein Segelboot vorbei."
        for day in 1...14 {
            text.append(NSAttributedString(string: "Etappe \(day)\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 18)]))
            text.append(NSAttributedString(string: body + "\n\n", attributes: [.font: UIFont.systemFont(ofSize: 16)]))
        }
        let editor = NavigationStack {
            DocumentEditor(document: .constant(RichDocument(text: text)), fileURL: nil)
                .navigationTitle("Küstenwanderung")
                .navigationBarTitleDisplayMode(.inline)
        }
        window.rootViewController = UIHostingController(rootView: editor)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(10)
        while (descendant(PaperTextView.self, in: window)?.sheetCount ?? 0) < 2 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let view = try XCTUnwrap(descendant(PaperTextView.self, in: window))
        XCTAssertGreaterThan(view.sheetCount, 1)
        view.setContentOffset(CGPoint(x: 0, y: PageLayout().pitch - view.bounds.height * 0.42), animated: false)
        view.layoutIfNeeded()
        await Task.yield()
        // Capture the settled document, after the navigation bar switches from its
        // initial large title height to the editor's inline title.
        try await settleEditor(in: window)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Seitenwechsel"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(view.text, text.string)
    }

    func testSelectableTextAcrossPDFPages() throws {
        let lines = (1...145).map { "Absatz \($0) am Meer" }
        let text = NSAttributedString(string: lines.joined(separator: "\n"), attributes: [.font: UIFont.systemFont(ofSize: 15)])
        let source = RichDocument(text: text)
        var layout = PageLayout()
        layout.numbered = false
        let output = try layout.render(source)
        let pdf = try XCTUnwrap(PDFDocument(data: output.data))
        XCTAssertGreaterThan(pdf.pageCount, 1)
        let extracted = try (0..<pdf.pageCount).map { try XCTUnwrap(pdf.page(at: $0)?.string) }.joined(separator: "\n")
        XCTAssertEqual(extracted.filter { !$0.isWhitespace }, text.string.filter { !$0.isWhitespace })
        let first = try XCTUnwrap(pdf.page(at: 0)).bounds(for: .mediaBox)
        XCTAssertGreaterThan(first.height, first.width)
        layout.landscape = true
        layout.paper = .a5
        layout.marginMM = 25
        let small = try XCTUnwrap(PDFDocument(data: layout.render(source).data))
        let rotated = try XCTUnwrap(small.page(at: 0)).bounds(for: .mediaBox)
        XCTAssertGreaterThan(rotated.width, rotated.height)
        XCTAssertGreaterThan(small.pageCount, pdf.pageCount)
        XCTAssertEqual(source.text.string, text.string)
    }

    func testBlankPageAndOptionalFooter() throws {
        var layout = PageLayout()
        let blank = RichDocument()
        let numbered = try XCTUnwrap(PDFDocument(data: layout.render(blank).data))
        XCTAssertEqual(numbered.pageCount, 1)
        XCTAssertTrue(numbered.page(at: 0)?.string?.contains("1") == true)
        layout.numbered = false
        let plain = try XCTUnwrap(PDFDocument(data: layout.render(blank).data))
        XCTAssertEqual(plain.pageCount, numbered.pageCount)
        XCTAssertTrue((plain.page(at: 0)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    @MainActor
    func testPreviewDisplaysTheGeneratedDocument() async throws {
        // Original example for the iPad preview, with a styled heading and German text.
        let text = NSMutableAttributedString(string: "Ein Tag am Meer\n\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 28)])
        let body = "Am Samstag nehmen wir den ersten Zug zur Küste. Vom Bahnhof aus gehen wir am Hafen entlang bis zum Leuchtturm.\n\n"
        text.append(NSAttributedString(string: body, attributes: [.font: UIFont.systemFont(ofSize: 16)]))
        text.append(NSAttributedString(string: "Was wir mitnehmen\n\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 20)]))
        text.append(NSAttributedString(string: "Fahrkarten, eine leichte Jacke und ein Fernglas für die Vögel am Deich.",
                                       attributes: [.font: UIFont.systemFont(ofSize: 16)]))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: PagePreview(source: RichDocument(text: text), filename: "Ausflug",
                                                                           layout: .constant(PageLayout())))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(15)
        while descendant(PDFView.self, in: window)?.currentPage == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let view = try XCTUnwrap(descendant(PDFView.self, in: window))
        let page = try XCTUnwrap(view.currentPage)
        XCTAssertTrue(page.string?.contains("Küste") == true)
        XCTAssertGreaterThan(view.bounds.height, window.bounds.height / 2)
        let pdf = try XCTUnwrap(view.document?.dataRepresentation())
        let file = XCTAttachment(data: pdf, uniformTypeIdentifier: "com.adobe.pdf")
        file.name = "Ausflug.pdf"
        file.lifetime = .keepAlways
        add(file)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Druckvorschau"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCountsAcrossTheSwiftBridge() {
        let counts = document_counts("Grüße 🌍\n東京")
        XCTAssertEqual(counts.words, 3)
        XCTAssertEqual(counts.characters, 9)
        XCTAssertEqual(counts.nonspace, 8)
    }

    @MainActor
    func testRibbonPreservesSelectionStylesAndUndo() async throws {
        let controls = EditingControls()
        let view = TestTextView()
        view.allowsEditingTextAttributes = true
        let text = NSMutableAttributedString(string: "🌊 Meer\nLand", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        let word = (text.string as NSString).range(of: "Meer")
        let land = (text.string as NSString).range(of: "Land")
        text.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 16), range: word)
        view.attributedText = text
        controls.view = view
        let selection = NSRange(location: 0, length: NSMaxRange(word))
        view.selectedRange = selection
        let undo = try XCTUnwrap(view.undoManager)
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        controls.setSize(24)
        undo.endUndoGrouping()
        func font(_ index: Int) throws -> UIFont {
            try XCTUnwrap(view.textStorage.attribute(.font, at: index, effectiveRange: nil) as? UIFont)
        }
        XCTAssertEqual(view.selectedRange, selection)
        XCTAssertGreaterThan(try font(word.location).pointSize, try font(land.location).pointSize)
        XCTAssertTrue(try font(word.location).fontDescriptor.symbolicTraits.contains(.traitBold))
        XCTAssertFalse(try font(0).fontDescriptor.symbolicTraits.contains(.traitBold))
        controls.undo()
        XCTAssertEqual(try font(word.location).pointSize, try font(land.location).pointSize)
        controls.redo()
        XCTAssertGreaterThan(try font(0).pointSize, try font(land.location).pointSize)
        view.selectedRange = word
        undo.beginUndoGrouping()
        controls.paragraph { $0.alignment = .center }
        undo.endUndoGrouping()
        let first = view.textStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        let last = view.textStorage.attribute(.paragraphStyle, at: land.location, effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(first?.alignment, .center)
        XCTAssertNotEqual(last?.alignment, .center)
    }

    private func temporaryCopy(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("docx")
        try data.write(to: url)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    func testInvalidDOCXExplainsFailureInGerman() throws {
        let url = try temporaryCopy(Data("kaputt".utf8))
        XCTAssertThrowsError(try DocumentExchange.readCopy(from: url)) { error in
            let message = DocumentExchange.message(for: error)
            XCTAssertTrue(message?.contains("lässt sich nicht lesen") == true, message ?? "Keine Meldung")
        }
    }

    @MainActor
    func testFormattedDocumentInEditor() async throws {
        // Original example written for this test. Use UIKit's RTF writer, like a real edit.
        let title = "Ausflug an die Küste"
        let text = NSMutableAttributedString(string: title, attributes: [.font: UIFont.boldSystemFont(ofSize: 28)])
        text.append(NSAttributedString(
            string: "\n\nAm Samstag fahren wir mit dem Zug ans Meer. Wir treffen uns um neun Uhr am Bahnhof.\n\nFür die Fähre brauchen wir noch Fahrkarten.",
            attributes: [.font: UIFont.systemFont(ofSize: 18)]
        ))
        let original = try RichDocument(rtf: RichDocument(text: text).rtf())
        let copy = try await Task.detached { try DocumentExchange.export(original) }.value
        let url = try temporaryCopy(copy.data)
        let opened = try await Task.detached { try DocumentExchange.readCopy(from: url) }.value
        XCTAssertEqual(try Data(contentsOf: url), copy.data)

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let editor = NavigationStack {
            DocumentEditor(document: .constant(opened), fileURL: nil)
                .navigationTitle("Reiseplanung")
                .navigationBarTitleDisplayMode(.inline)
        }
        window.rootViewController = UIHostingController(rootView: editor)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(10)
        while descendant(UITextView.self, in: window) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let view = try XCTUnwrap(descendant(UITextView.self, in: window))
        XCTAssertTrue(view.isEditable)
        XCTAssertEqual(view.accessibilityLabel, "Dokumenttext")
        XCTAssertEqual(view.text.trimmingCharacters(in: .newlines), text.string)
        let rendered = try XCTUnwrap(view.attributedText)
        // Capture the settled document, after the navigation bar switches from its
        // initial large title height to the editor's inline title.
        try await settleEditor(in: window)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Editor"
        attachment.lifetime = .keepAlways
        add(attachment)

        // The toolbar must size itself to its controls, leaving most of this iPad to the document.
        XCTAssertGreaterThan(view.bounds.height, window.bounds.height / 2)

        let body = (rendered.string as NSString).range(of: "Samstag")
        guard body.location != NSNotFound else { return XCTFail("Absatz fehlt") }
        let headingFont = try XCTUnwrap(rendered.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let bodyFont = try XCTUnwrap(rendered.attribute(.font, at: body.location, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(headingFont.fontDescriptor.symbolicTraits.contains(.traitBold))
        XCTAssertFalse(bodyFont.fontDescriptor.symbolicTraits.contains(.traitBold))
        XCTAssertGreaterThan(headingFont.pointSize, bodyFont.pointSize)
    }

    @MainActor
    private func settleEditor(in window: UIWindow) async throws {
        // Wait for UIKit's first navigation transaction, without blocking the main actor.
        try await Task.sleep(for: .milliseconds(650))
        window.layoutIfNeeded()
        if let text = descendant(PaperTextView.self, in: window),
           let navigation = descendant(UINavigationBar.self, in: window) {
            let paperTop = text.convert(text.bounds, to: window).minY
            let toolbarBottom = navigation.convert(navigation.bounds, to: window).maxY
            XCTAssertGreaterThan(paperTop - toolbarBottom, 88, "Platz für Reiter und Befehle")
        }
    }

    @MainActor
    private func descendant<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let match = view as? T { return match }
        for child in view.subviews {
            if let match = descendant(type, in: child) { return match }
        }
        return nil
    }
}

extension WordCraftTests {
    @MainActor
    func testParagraphPresetAndMarkerKeepSeparateScopes() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.attributedText = NSAttributedString(string: "Am Rhein\nAm Meer", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        let word = (view.text as NSString).range(of: "Rhein")
        let next = (view.text as NSString).range(of: "Meer")
        view.selectedRange = word
        controls.style(size: 24, bold: true, color: .blue, spacing: 8)
        controls.highlight(.yellow)
        let text = view.textStorage
        let first = try XCTUnwrap(text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let second = try XCTUnwrap(text.attribute(.font, at: next.location, effectiveRange: nil) as? UIFont)
        XCTAssertGreaterThan(first.pointSize, second.pointSize)
        XCTAssertTrue(first.fontDescriptor.symbolicTraits.contains(.traitBold))
        XCTAssertNil(text.attribute(.backgroundColor, at: 0, effectiveRange: nil))
        XCTAssertNotNil(text.attribute(.backgroundColor, at: word.location, effectiveRange: nil))
        XCTAssertNil(text.attribute(.backgroundColor, at: next.location, effectiveRange: nil))
    }

    @MainActor
    func testTableEditAndUndoAcrossUnicodeText() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.text = "Zug 🚆 nach Köln"
        let selection = (view.text as NSString).range(of: "nach")
        view.selectedRange = selection
        let history = view.history
        history.groupsByEvent = false
        history.beginUndoGrouping()
        try controls.put(.newTable, replacing: nil)
        history.endUndoGrouping()
        let target = try XCTUnwrap(controls.objects().first)
        var revised = target.model
        revised.cells?[1][0] = "Ankunft"
        history.beginUndoGrouping()
        try controls.put(revised, replacing: target)
        history.endUndoGrouping()
        XCTAssertEqual(controls.objects().first?.model.cells?[1][0], "Ankunft")
        controls.undo()
        XCTAssertEqual(controls.objects().first, target)
        controls.undo()
        XCTAssertEqual(view.text, "Zug 🚆 nach Köln")
        XCTAssertEqual(view.selectedRange, selection)
        controls.redo()
        XCTAssertEqual(controls.objects().count, 1)
    }

    @MainActor
    func testObjectsReopenInRTFAndDOCXAndPrint() async throws {
        // Original test artwork drawn here, no photo library or external assets.
        let art = UIGraphicsImageRenderer(size: CGSize(width: 440, height: 190)).image { context in
            UIColor(red: 0.77, green: 0.91, blue: 1, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 440, height: 190))
            UIColor.systemOrange.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 312, y: 26, width: 54, height: 54))
            for (x, y, color) in [(0, 40, UIColor.systemTeal), (165, 75, UIColor.systemBlue)] {
                color.setFill()
                let path = UIBezierPath()
                path.move(to: CGPoint(x: x - 76, y: 190))
                path.addLine(to: CGPoint(x: x + 141, y: y))
                path.addLine(to: CGPoint(x: x + 321, y: 190))
                path.fill()
            }
        }
        let picture = try DocumentObject.photo(XCTUnwrap(art.pngData()))
        let table = DocumentObject(cells: [["Tag", "Ziel", "Abfahrt"], ["Freitag", "Köln", "09:30"], ["Samstag", "Bonn", "10:15"]])
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.attributedText = NSAttributedString(string: "Ein Wochenende am Rhein\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 26)])
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        try controls.put(table, replacing: nil)
        try controls.put(picture, replacing: nil)
        var layout = PageLayout()
        layout.header = "Reiseplan"
        layout.footer = "Entwurf"
        layout.marginMM = 25
        let source = RichDocument(text: view.attributedText, layout: layout)
        let rtf = try source.rtf()
        let opened = try RichDocument(rtf: rtf)
        XCTAssertEqual(opened.layout, layout)
        let url = try temporaryCopy(DocumentExchange.export(opened).data)
        let imported = try DocumentExchange.readCopy(from: url)
        for copy in [opened, imported] {
            view.attributedText = copy.text
            let objects = controls.objects()
            XCTAssertEqual(objects.count, 2)
            XCTAssertEqual(objects.first?.model.cells, table.cells)
            XCTAssertEqual(objects.last?.model.picture, picture.picture)
            XCTAssertEqual(copy.layout.header, layout.header)
            XCTAssertEqual(copy.layout.footer, layout.footer)
            XCTAssertEqual(copy.layout.numbered, layout.numbered)
        }
        let pdf = try layout.render(opened)
        let page = try XCTUnwrap(PDFDocument(data: pdf.data)?.page(at: 0))
        XCTAssertTrue(page.string?.contains(layout.header) == true)
        XCTAssertTrue(page.string?.contains(layout.footer) == true)
        let output = XCTAttachment(data: pdf.data, uniformTypeIdentifier: "com.adobe.pdf")
        output.name = "Reiseplan"
        output.lifetime = .keepAlways
        add(output)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let editor = NavigationStack {
            DocumentEditor(document: .constant(opened), fileURL: nil)
                .navigationTitle("Wochenende").navigationBarTitleDisplayMode(.inline)
        }
        window.rootViewController = UIHostingController(rootView: editor)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(10)
        while descendant(PaperTextView.self, in: window) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let paper = try XCTUnwrap(descendant(PaperTextView.self, in: window))
        paper.layoutIfNeeded()
        XCTAssertEqual(paper.accessibilityLabel, "Dokumenttext")
        // Capture the settled document, after the navigation bar switches from its
        // initial large title height to the editor's inline title.
        try await settleEditor(in: window)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Wochenende"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private struct WritingSample: View {
    @State private var document = RichDocument()

    var body: some View {
        DocumentEditor(document: $document, fileURL: nil)
    }
}

extension WordCraftTests {
    @MainActor
    func testVisibleCaretStaysStillWhileTypingWithShortViewport() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: WritingSample().frame(height: 470))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(10)
        while descendant(PaperTextView.self, in: window) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let editor = try XCTUnwrap(descendant(PaperTextView.self, in: window))
        editor.becomeFirstResponder()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertLessThan(editor.bounds.height, PageLayout().bodySize.height)
        let top = editor.contentOffset.y
        for char in "Guten Morgen! Hier beginnt die Reise." {
            editor.insertText(String(char))
            editor.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
            XCTAssertEqual(editor.contentOffset.y, top, accuracy: 1)
            XCTAssertTrue(editor.bounds.intersects(editor.caretRect(for: editor.endOfDocument)))
        }
        XCTAssertEqual(editor.contentInset.bottom, 0)
        XCTAssertGreaterThanOrEqual(editor.contentSize.height, PageLayout().bounds.height)
        for i in 1...55 {
            editor.insertText("\nAbsatz \(i)")
            editor.layoutIfNeeded()
        }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertGreaterThan(editor.sheetCount, 1)
        XCTAssertTrue(editor.bounds.intersects(editor.caretRect(for: editor.endOfDocument)))
        editor.selectedRange = NSRange(location: 0, length: 0)
        editor.setContentOffset(.zero, animated: false)
        try await Task.sleep(for: .milliseconds(350))
        for char in "Start " {
            editor.insertText(String(char))
            editor.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            XCTAssertEqual(editor.contentOffset.y, 0, accuracy: 1)
        }
        XCTAssertTrue(editor.text.hasPrefix("Start Guten Morgen!"))
    }

    @MainActor
    func testZoomKeepsTheSamePaperAndAllowsHorizontalScrolling() throws {
        let controls = EditingControls()
        let view = PaperTextView.make()
        controls.view = view
        let surface = EditorSurface(editor: view, controls: controls)
        surface.frame = CGRect(x: 0, y: 0, width: 660, height: 480)
        view.text = String(repeating: "Wanderung am Rhein\n", count: 100)
        view.invalidatePages()
        surface.layoutIfNeeded()
        let lines = view.layoutManager.numberOfGlyphs
        let count = view.sheetCount
        let width = view.textContainer.size.width
        let initialHeight = view.bounds.height
        surface.configure(paper: PageLayout(), zoom: 2)
        surface.layoutIfNeeded()
        XCTAssertLessThan(view.bounds.height, initialHeight)
        XCTAssertGreaterThan(view.contentSize.width, view.bounds.width)
        XCTAssertEqual(view.textContainer.size.width, width, accuracy: 0.1)
        XCTAssertEqual(view.sheetCount, count)
        XCTAssertEqual(view.layoutManager.numberOfGlyphs, lines)
        surface.configure(paper: PageLayout(), zoom: 0.5)
        surface.layoutIfNeeded()
        XCTAssertGreaterThan(view.bounds.height, initialHeight)
        XCTAssertEqual(view.contentOffset.x, 0, accuracy: 1)
        surface.configure(paper: PageLayout(), zoom: 1)
        surface.layoutIfNeeded()
        XCTAssertEqual(view.bounds.height, initialHeight, accuracy: 1)
    }

    @MainActor
    func testSelectingTableOpensItAgainAndSupportsSecondaryMenu() throws {
        let controls = EditingControls()
        let view = PaperTextView.make()
        controls.view = view
        let surface = EditorSurface(editor: view, controls: controls)
        surface.frame = CGRect(x: 0, y: 0, width: 660, height: 610)
        try controls.put(.newTable, replacing: nil)
        view.invalidatePages()
        surface.layoutIfNeeded()
        let button = try XCTUnwrap(surface.subviews.compactMap { $0 as? UIButton }.first)
        XCTAssertEqual(button.accessibilityLabel, "Tabelle bearbeiten")
        XCTAssertTrue(button.menu?.children.contains { $0.title == "Tabelle bearbeiten" } == true)
        let center = CGPoint(x: button.frame.midX, y: button.frame.midY)
        XCTAssertTrue(surface.hitTest(center, with: nil) === button)
        button.sendActions(for: .primaryActionTriggered)
        XCTAssertTrue(button.isSelected)
        button.sendActions(for: .primaryActionTriggered)
        let draft = try XCTUnwrap(controls.objectDraft)
        var model = draft.model
        model.cells?[1][0] = "Köln"
        try controls.put(model, replacing: draft.target)
        XCTAssertEqual(controls.objects().count, 1)
        XCTAssertEqual(controls.objects().first?.model.cells?[1][0], "Köln")
    }

    @MainActor
    func testMovingAnImageByParagraphPreservesFormattedTextAndUndo() throws {
        let controls = EditingControls()
        let view = TestTextView()
        controls.view = view
        let text = NSMutableAttributedString(string: "Fähre 🚢\nHafen\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 21)])
        // An original solid-color test swatch, created in memory.
        let swatch = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 10)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 10))
        }
        let photo = try DocumentObject.photo(XCTUnwrap(swatch.pngData()))
        text.append(NSAttributedString(attachment: try BlockAttachment(photo)))
        text.append(NSAttributedString(string: "\nZiel"))
        view.attributedText = text
        let target = try XCTUnwrap(controls.objects().first)
        view.history.groupsByEvent = false
        view.history.beginUndoGrouping()
        controls.move(target, to: 0)
        view.history.endUndoGrouping()
        XCTAssertEqual(view.text, "\u{fffc}\nFähre 🚢\nHafen\nZiel")
        XCTAssertEqual(controls.objects().first?.model.picture, photo.picture)
        let font = try XCTUnwrap(view.textStorage.attribute(.font, at: 2, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitBold))
        let moved = try XCTUnwrap(controls.selectedObject)
        view.history.beginUndoGrouping()
        controls.step(moved, down: true)
        view.history.endUndoGrouping()
        XCTAssertEqual(view.text, "Fähre 🚢\n\u{fffc}\nHafen\nZiel")
        controls.undo()
        controls.undo()
        XCTAssertEqual(view.text, text.string)
        XCTAssertEqual(controls.objects().count, 1)
    }
}

extension WordCraftTests {
    @MainActor
    func testReviewKeepsCommentsInWorkingAndDOCXCopiesButExcludesThemFromCleanCopies() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.attributedText = NSAttributedString(string: "Zug 🚆 und Zug nach Köln", attributes: [.font: UIFont.systemFont(ofSize: 17)])
        let location = (view.text as NSString).range(of: "Zug", options: .backwards)
        let note = ReviewNote(body: "Gleis prüfen")
        XCTAssertTrue(controls.annotate(location, quote: "Zug", note: note))
        let part = (view.text as NSString).range(of: "Köln")
        XCTAssertTrue(controls.annotate(part, quote: "Köln", note: ReviewNote(body: "Ankunft ändern")))
        let source = RichDocument(text: view.attributedText)
        let rtf = try RichDocument(rtf: WorkingCopy(source: source, format: .original).bytes())
        let docx = try temporaryCopy(DocumentExchange.export(rtf).data)
        let imported = try DocumentExchange.readCopy(from: docx)
        for document in [rtf, imported] {
            let items = Annotation.all(in: document.text)
            XCTAssertEqual(items.count, 2)
            XCTAssertEqual(items.first?.note.body, note.body)
            XCTAssertEqual(items.first?.range, location)
            XCTAssertEqual(items.last?.quote, "Köln")
            XCTAssertEqual(items.last?.note.body, "Ankunft ändern")
        }
        let clean = try RichDocument(rtf: WorkingCopy(source: source, format: .clean).bytes())
        XCTAssertTrue(Annotation.all(in: clean.text).isEmpty)
        XCTAssertEqual(Annotation.all(in: source.text).count, 2)
        XCTAssertEqual(clean.text.string, source.text.string)
        let pdf = try XCTUnwrap(PDFDocument(data: source.layout.render(source).data))
        XCTAssertFalse(pdf.string?.contains(note.body) == true)
        let copy = XCTAttachment(data: try Data(contentsOf: docx), uniformTypeIdentifier: "org.openxmlformats.wordprocessingml.document")
        copy.name = "Kommentare"
        copy.lifetime = .keepAlways
        add(copy)
    }

    @MainActor
    func testOpenCommentOnlyTintsEditorAndNotPrintedPage() throws {
        let view = PaperTextView.make()
        view.frame = CGRect(x: 0, y: 0, width: 650, height: 640)
        view.attributedText = NSAttributedString(string: "Am Meer", attributes: [.font: UIFont.systemFont(ofSize: 17)])
        let controls = EditingControls()
        controls.view = view
        func background() throws -> Data {
            let manager = view.layoutManager
            manager.ensureLayout(for: view.textContainer)
            let glyphs = manager.glyphRange(for: view.textContainer)
            return try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 200, height: 80)).image { _ in
                manager.drawBackground(forGlyphRange: glyphs, at: .zero)
            }.pngData())
        }
        func printed() throws -> Data {
            let source = RichDocument(text: view.attributedText)
            let pdf = try XCTUnwrap(PDFDocument(data: source.layout.render(source).data))
            let page = try XCTUnwrap(pdf.page(at: 0))
            return try XCTUnwrap(page.thumbnail(of: source.layout.bounds.size, for: .mediaBox).pngData())
        }
        let plain = try background()
        let paper = try printed()
        var note = ReviewNote(body: "Zeit ergänzen")
        let anchor = (view.text as NSString).range(of: "Meer")
        XCTAssertTrue(controls.annotate(anchor, quote: "Meer", note: note))
        XCTAssertNotEqual(try background(), plain)
        XCTAssertEqual(try printed(), paper)
        note.resolved = true
        XCTAssertTrue(controls.annotate(anchor, quote: "Meer", note: note))
        XCTAssertEqual(try background(), plain)
    }

    @MainActor
    func testCommentMovesWithTextAndUndoRestoresIt() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.text = "Heute am Meer"
        let note = ReviewNote(body: "Genauer beschreiben")
        let anchor = (view.text as NSString).range(of: "Meer")
        XCTAssertTrue(controls.annotate(anchor, quote: "Meer", note: note))
        view.textStorage.insert(NSAttributedString(string: "🌊 "), at: 0)
        let moved = try XCTUnwrap(Annotation.all(in: view.textStorage).first)
        XCTAssertGreaterThan(moved.range.location, anchor.location)
        XCTAssertEqual(moved.quote, "Meer")
        XCTAssertFalse(controls.annotate(anchor, quote: "Meer", note: nil))
        var done = note
        done.resolved = true
        XCTAssertTrue(controls.annotate(moved.range, quote: moved.quote, note: done))
        view.history.removeAllActions()
        view.history.groupsByEvent = false
        view.history.beginUndoGrouping()
        XCTAssertTrue(controls.annotate(moved.range, quote: moved.quote, note: nil))
        view.history.endUndoGrouping()
        XCTAssertTrue(Annotation.all(in: view.textStorage).isEmpty)
        controls.undo()
        XCTAssertEqual(Annotation.all(in: view.textStorage).first?.note.resolved, true)
    }

    @MainActor
    func testCorrectionPreservesFormattingAndRefusesStaleSuggestions() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.attributedText = NSAttributedString(string: "🚆 Am Bahnhhof in Köln", attributes: [.font: UIFont.boldSystemFont(ofSize: 17)])
        let target = (view.text as NSString).range(of: "Bahnhhof")
        let issue = SpellingIssue(word: "Bahnhhof", range: target, suggestions: ["Bahnhof"])
        view.history.groupsByEvent = false
        view.history.beginUndoGrouping()
        XCTAssertTrue(controls.correct(issue, to: "Bahnhof"))
        view.history.endUndoGrouping()
        XCTAssertEqual(view.text, "🚆 Am Bahnhof in Köln")
        XCTAssertFalse(controls.correct(issue, to: "Bahn"))
        let font = try XCTUnwrap(view.textStorage.attribute(.font, at: target.location, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitBold))
        controls.undo()
        XCTAssertEqual(view.text, "🚆 Am Bahnhhof in Köln")
    }

    @MainActor
    func testSpellingDoesNotRepeatSkippedWords() {
        let checker = GermanSpelling()
        let text = "Bahnhhof Fahhrkarte"
        let found = checker.next(in: text, from: 0)
        print("Deutsches Wörterbuch verfügbar", checker.available, "Erster Treffer", found?.word ?? "–")
        if let found {
            let next = checker.next(in: text, from: NSMaxRange(found.range))
            if let next { XCTAssertGreaterThan(next.range.location, found.range.location) }
        }
        XCTAssertNil(checker.next(in: text, from: text.utf16.count))
    }

    func testTextExportIncludesCellsAndOmitsReviewText() throws {
        let table = DocumentObject(cells: [["Ziel","Tag"],["Köln","Freitag"]])
        let source = RichDocument(text: NSAttributedString(attachment: try BlockAttachment(table)))
        let data = try WorkingCopy(source: source, format: .plain).bytes()
        XCTAssertEqual(String(data: data, encoding: .utf8), "Ziel\tTag\nKöln\tFreitag")
    }

    func testChecklistKeepsOneResultPerStepAndNotesInReport() throws {
        var progress = TestProgress()
        progress.mark(1, .passed)
        progress.mark(1, .failed)
        progress.mark(2, .passed)
        progress.mark(2, .passed)
        progress.notes = "Im Querformat"
        let copy = try JSONDecoder().decode(TestProgress.self, from: JSONEncoder().encode(progress))
        XCTAssertEqual(copy.results.count, 1)
        XCTAssertEqual(copy.passed, 0)
        XCTAssertTrue(copy.report.contains("✗ 1."))
        XCTAssertTrue(copy.report.contains(progress.notes))
        XCTAssertFalse(copy.report.contains("✓ 2."))
    }

    @MainActor
    func testListSwitchPreservesCommentsAndSkipsObjects() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        let text = NSMutableAttributedString(string: "Brot 🥖\n")
        text.append(NSAttributedString(attachment: try BlockAttachment(.newTable)))
        text.append(NSAttributedString(string: "\nÄpfel"))
        view.attributedText = text
        XCTAssertTrue(controls.annotate(NSRange(location: 0, length: 4), quote: "Brot", note: ReviewNote(body: "Zwei")))
        view.selectedRange = NSRange(location: 0, length: text.length)
        controls.list(.bullet)
        XCTAssertEqual(view.text, "• Brot 🥖\n\u{fffc}\n• Äpfel")
        controls.list(.number)
        XCTAssertEqual(view.text, "1.\tBrot 🥖\n\u{fffc}\n2.\tÄpfel")
        XCTAssertEqual(Annotation.all(in: view.textStorage).first?.quote, "Brot")
        controls.list(.none)
        XCTAssertEqual(view.text, text.string)
        XCTAssertEqual(controls.objects().first?.model.cells, DocumentObject.newTable.cells)
    }

    @MainActor
    func testListContinuationExitAndUndo() {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.text = "1. Januar"
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        XCTAssertFalse(controls.continueList(at: view.selectedRange))
        view.text = "9.\tÄpfel"
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        view.history.groupsByEvent = false
        view.history.beginUndoGrouping()
        XCTAssertTrue(controls.continueList(at: view.selectedRange))
        view.history.endUndoGrouping()
        XCTAssertEqual(view.text, "9.\tÄpfel\n10.\t")
        view.history.beginUndoGrouping()
        XCTAssertTrue(controls.continueList(at: view.selectedRange))
        view.history.endUndoGrouping()
        XCTAssertEqual(view.text, "9.\tÄpfel\n")
        controls.undo()
        XCTAssertEqual(view.text, "9.\tÄpfel\n10.\t")
    }

    @MainActor
    func testListStartsOnEmptyParagraphAndKeepsCaretAfterMarker() {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.text = "Vorher\n"
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        controls.list(.bullet)
        XCTAssertEqual(view.text, "Vorher\n• ")
        XCTAssertEqual(view.selectedRange.location, view.textStorage.length)
        controls.list(.none)
        XCTAssertEqual(view.text, "Vorher\n")
    }

    @MainActor
    func testListTextInRTFAndDOCX() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.attributedText = NSAttributedString(string: "Brot\nÄpfel", attributes: [.font: UIFont.systemFont(ofSize: 17)])
        view.selectedRange = NSRange(location: 0, length: view.textStorage.length)
        controls.list(.number)
        let source = RichDocument(text: view.attributedText)
        let rtf = try RichDocument(rtf: source.rtf())
        XCTAssertEqual(rtf.text.string, view.text)
        let file = try temporaryCopy(DocumentExchange.export(rtf).data)
        let copy = try DocumentExchange.readCopy(from: file)
        XCTAssertEqual(copy.text.string.filter { !$0.isWhitespace }, "1.Brot2.Äpfel")
    }

    @MainActor
    func testCaseExpansionDoesNotMoveCommentOntoAdjacentWord() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        view.attributedText = NSAttributedString(string: "Straße 🚲", attributes: [
            .paragraphStyle: style, .font: UIFont.boldSystemFont(ofSize: 22), .backgroundColor: UIColor.yellow
        ])
        let anchor = (view.text as NSString).range(of: "Straße")
        XCTAssertTrue(controls.annotate(anchor, quote: "Straße", note: ReviewNote(body: "Ort")))
        controls.changeCase(upper: true)
        XCTAssertEqual(view.text, "STRASSE 🚲")
        XCTAssertEqual(view.selectedRange.length, "STRASSE".utf16.count)
        controls.stepSize(1)
        let font = view.textStorage.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        XCTAssertEqual(font?.pointSize, 23)
        controls.clearCharacterStyle()
        XCTAssertNil(view.textStorage.attribute(.backgroundColor, at: 0, effectiveRange: nil))
        XCTAssertNotNil(view.textStorage.attribute(.backgroundColor, at: 8, effectiveRange: nil))
        XCTAssertEqual(Annotation.all(in: view.textStorage).first?.quote, "STRASSE")
        let kept = view.textStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(kept?.alignment, .center)
    }

    func testEditsInMiddleOfTableKeepAdjacentCellsAndRespectLimits() {
        var table = DocumentObject(cells: [["A","B"],["1","2"]])
        let old = table
        XCTAssertTrue(table.editTable(.insertColumn(1)))
        XCTAssertTrue(table.editTable(.insertRow(1)))
        XCTAssertEqual(table.cells, [["A","","B"],["","",""],["1","","2"]])
        XCTAssertTrue(table.editTable(.removeRow(1)))
        XCTAssertTrue(table.editTable(.removeColumn(1)))
        XCTAssertEqual(table, old)
        var small = DocumentObject(cells: [["A"]])
        XCTAssertFalse(small.editTable(.removeColumn(0)))
        XCTAssertFalse(small.editTable(.removeRow(0)))
        var full = DocumentObject(cells: Array(repeating: Array(repeating: "Wert", count: 6), count: 10))
        XCTAssertFalse(full.editTable(.insertRow(2)))
        XCTAssertFalse(full.editTable(.insertColumn(1)))
        XCTAssertTrue(full.valid)
    }

    func testTableSortMovesRowsTogetherAndLeavesBlanksLast() {
        var table = DocumentObject(cells: [["Nr","Ort"],["10","Bonn"],["","Köln"],["2","Kiel"],["2","Ulm"]])
        XCTAssertTrue(table.editTable(.sort(column: 0, ascending: true)))
        XCTAssertEqual(table.cells?.map { $0[1] }, ["Ort","Kiel","Ulm","Bonn","Köln"])
        XCTAssertTrue(table.editTable(.sort(column: 0, ascending: false)))
        XCTAssertEqual(table.cells?.map { $0[1] }, ["Ort","Bonn","Kiel","Ulm","Köln"])
        table.head = false
        XCTAssertTrue(table.editTable(.sort(column: 1, ascending: true)))
        XCTAssertEqual(table.cells?.first, ["10","Bonn"])
    }

    @MainActor
    func testTableGridAppearsInEditor() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let table = DocumentObject(cells: [["Station","Uhrzeit","Treffpunkt"],["Bahnhof","07:00","Gleis 1"],
                                            ["Fähre","09:15","Am Kai"],["Strand","12:00","Alter Steg"]])
        let editor = ObjectEditor(controls: EditingControls(), target: nil, model: table)
        window.rootViewController = UIHostingController(rootView: editor)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(650))
        let field = try XCTUnwrap(descendant(UITextField.self, in: window))
        XCTAssertFalse(field.bounds.isEmpty)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Tabelle"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testTemplateInsertsOnceWithoutOverwritingTextAndUndoesAsOneAction() throws {
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.history.groupsByEvent = false
        view.history.beginUndoGrouping()
        XCTAssertTrue(try controls.startTemplate(.minutes))
        view.history.endUndoGrouping()
        let original = try XCTUnwrap(view.attributedText)
        XCTAssertEqual((view.text as NSString).substring(with: view.selectedRange), "[Datum]")
        XCTAssertEqual(controls.objects().first?.model.cells?.first, ["Aufgabe", "Zuständig", "Termin"])
        XCTAssertFalse(try controls.startTemplate(.letter))
        XCTAssertTrue(view.attributedText.isEqual(to: original))
        controls.undo()
        XCTAssertTrue(view.text.isEmpty)
        controls.redo()
        XCTAssertEqual(view.text, original.string)
    }

    @MainActor
    func testTemplateDocumentsHaveEditableContentAndPrintablePages() throws {
        for template in WritingTemplate.allCases {
            let source = RichDocument(text: try template.content())
            let copy = try RichDocument(rtf: source.rtf())
            XCTAssertTrue(copy.text.string.contains("["))
            let pdf = try XCTUnwrap(PDFDocument(data: copy.layout.render(copy).data))
            XCTAssertGreaterThan(pdf.pageCount, 0)
            if template == .schedule || template == .minutes {
                let url = try temporaryCopy(DocumentExchange.export(copy).data)
                let imported = try DocumentExchange.readCopy(from: url)
                let view = TestTextView()
                view.attributedText = imported.text
                let controls = EditingControls()
                controls.view = view
                let grid = try XCTUnwrap(controls.objects().first?.model.cells)
                XCTAssertEqual(grid.first?.count, 3)
                if template == .schedule { XCTAssertEqual(grid.last?.first, "Freitag") }
            }
        }
    }

    @MainActor
    func testNavigationUsesSheetPositionsAndFindsRepeatedHeadingsAfterEmoji() throws {
        let page = PageLayout()
        let view = PaperTextView.make()
        view.frame = CGRect(x: 0, y: 0, width: 650, height: 530)
        let text = NSMutableAttributedString(string: "Anreise 🚌\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 24)])
        text.append(NSAttributedString(string: String(repeating: "Weg am Meer\n", count: 93),
                                       attributes: [.font: UIFont.systemFont(ofSize: 17)]))
        text.append(NSAttributedString(string: "Anreise 🚌", attributes: [.font: UIFont.boldSystemFont(ofSize: 19)]))
        view.attributedText = text
        view.invalidatePages()
        view.layoutIfNeeded()
        let index = NavigationIndex(view: view, paper: page)
        XCTAssertEqual(index.headings.map(\.title), ["Anreise 🚌", "Anreise 🚌"])
        XCTAssertEqual(index.headings.map(\.level), [1, 2])
        XCTAssertGreaterThan(index.pages.count, 1)
        XCTAssertEqual(index.pages.count, view.sheetCount)
        let last = try XCTUnwrap(index.headings.last)
        XCTAssertEqual(last.page, view.sheetCount)
        let controls = EditingControls()
        controls.view = view
        controls.jump(to: last)
        XCTAssertEqual(view.selectedRange.location, (text.string as NSString).range(of: last.title, options: .backwards).location)
        let draft = NavigationIndex(view: view, paper: nil)
        XCTAssertTrue(draft.pages.isEmpty)
        XCTAssertNil(draft.headings.last?.page)
    }

    @MainActor
    func testFittingPageKeepsLineBreaksAndNumberOfPages() {
        let controls = EditingControls()
        let view = PaperTextView.make()
        controls.view = view
        let surface = EditorSurface(editor: view, controls: controls)
        surface.frame = CGRect(x: 0, y: 0, width: 820, height: 510)
        view.text = String(repeating: "Früh am Hafen\n", count: 100)
        view.invalidatePages()
        surface.layoutIfNeeded()
        let count = view.sheetCount
        let width = view.textContainer.size.width
        controls.fitPaper(wholePage: true)
        XCTAssertGreaterThanOrEqual(view.bounds.height, controls.layout.bounds.height)
        let small = controls.zoom
        controls.fitPaper(wholePage: false)
        XCTAssertGreaterThan(controls.zoom, small)
        XCTAssertEqual(view.frame.width, surface.bounds.width, accuracy: 1)
        XCTAssertEqual(view.textContainer.size.width, width, accuracy: 0.1)
        XCTAssertEqual(view.sheetCount, count)
    }

    func testTotalOnAllPDFPagesAndInRTFAndDOCX() throws {
        var paper = PageLayout()
        paper.footer = "Küstentour"
        let text = NSAttributedString(string: String(repeating: "Am Meer\n", count: 106),
                                      attributes: [.font: UIFont.systemFont(ofSize: 17)])
        let legacy = try RichDocument(rtf: RichDocument(text: text, layout: paper).rtf())
        XCTAssertFalse(legacy.layout.totalEnabled)
        paper.totalEnabled = true
        let source = RichDocument(text: text, layout: paper)
        let saved = try RichDocument(rtf: source.rtf())
        XCTAssertEqual(saved.layout, paper)
        let bytes = try DocumentExchange.export(saved).data
        let imported = try DocumentExchange.readCopy(from: temporaryCopy(bytes))
        XCTAssertTrue(imported.layout.totalEnabled)
        XCTAssertEqual(imported.layout.footer, paper.footer)
        let data = try paper.render(source).data
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertGreaterThan(pdf.pageCount, 1)
        for index in 0..<pdf.pageCount {
            let page = try XCTUnwrap(pdf.page(at: index)?.string)
            XCTAssertTrue(page.contains("Seite \(index + 1) von \(pdf.pageCount)"))
            XCTAssertTrue(page.contains(paper.footer))
        }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "com.adobe.pdf")
        attachment.name = "Gesamtseiten"
        attachment.lifetime = .keepAlways
        add(attachment)
        let docx = XCTAttachment(data: bytes, uniformTypeIdentifier: "org.openxmlformats.wordprocessingml.document")
        docx.name = "Seitenfelder"
        docx.lifetime = .keepAlways
        add(docx)
    }

    @MainActor
    func testTemplateGalleryAndNavigationOnIPad() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let controls = EditingControls()
        let view = PaperTextView.make()
        view.frame = window.bounds
        view.attributedText = try WritingTemplate.report.content()
        controls.view = view
        for template in [true, false] {
            let controller: UIViewController
            if template {
                controller = UIHostingController(rootView: TemplateGallery(controls: controls))
            } else {
                controller = UIHostingController(rootView: DocumentNavigation(controls: controls))
            }
            window.rootViewController = controller
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(850))
            let navigation = try XCTUnwrap(descendant(UINavigationBar.self, in: window))
            let title = template ? "Vorlagen" : "Navigation"
            XCTAssertEqual(navigation.topItem?.title, title)
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = title
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    func testGermanChecklistIsVisibleOnIPad() async throws {
        try await checkListScreen(version: .review, expected: "Testliste 1.2")
    }

    @MainActor
    func testCurrentChecklistIsVisibleOnIPad() async throws {
        try await checkListScreen(version: .writing, expected: "Testliste 1.6")
    }

    @MainActor
    func testCombinedChecklistIsVisibleOnIPad() async throws {
        try await checkListScreen(version: .tour, expected: "Testliste 2.0")
    }

    @MainActor
    private func checkListScreen(version: ChecklistVersion, expected: String) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: TestChecklist(version: version))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(650))
        let navigation = try XCTUnwrap(descendant(UINavigationBar.self, in: window))
        XCTAssertEqual(navigation.topItem?.title, expected)
        XCTAssertTrue(TestProgress().report(version: .review).contains("WordCraft 1.2"))
        XCTAssertTrue(TestProgress().report(version: .writing).contains("WordCraft 1.6"))
        XCTAssertTrue(TestProgress().report(version: .tour).contains("WordCraft 2.0"))
        XCTAssertTrue(TestProgress().report(version: .gestures).contains("WordCraft 3.0"))
        XCTAssertTrue(TestProgress().report(version: .studio).contains("WordCraft 4.0"))
        XCTAssertTrue(TestProgress().report.contains("WordCraft 5.0"))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = version == .colors ? "Testliste" : "Liste" + version.rawValue
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    @MainActor
    func testGestureChecklistIsVisibleOnIPad() async throws {
        try await checkListScreen(version: .gestures, expected: "Testliste 3.0")
    }

    func testPullOnlyCountsDistanceAfterBottomAndCanBeReversed() {
        var pull = SheetPull()
        pull.begin(translation: 0, atBottom: false)
        XCTAssertFalse(pull.update(translation: -420, atBottom: false))
        XCTAssertFalse(pull.update(translation: -440, atBottom: true))
        XCTAssertEqual(pull.progress, 0)
        XCTAssertFalse(pull.update(translation: -440 - SheetPull.distance / 2, atBottom: true))
        XCTAssertEqual(pull.progress, 0.5, accuracy: 0.001)
        XCTAssertFalse(pull.update(translation: -440, atBottom: true))
        XCTAssertEqual(pull.progress, 0)
        XCTAssertTrue(pull.update(translation: -440 - SheetPull.distance, atBottom: true))
        XCTAssertFalse(pull.update(translation: -1000, atBottom: true))
        pull.begin(translation: 0, atBottom: true)
        XCTAssertFalse(pull.completed)
        XCTAssertTrue(pull.update(translation: -SheetPull.distance, atBottom: true))
    }

    @MainActor
    func testWheelZoomIsOptInAndTouchScrollingRemainsSeparate() throws {
        let view = PaperTextView.make()
        let controls = EditingControls()
        controls.view = view
        let surface = EditorSurface(editor: view, controls: controls)
        let zoom = try XCTUnwrap(surface.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
        XCTAssertTrue(zoom.allowedTouchTypes.isEmpty)
        XCTAssertTrue(zoom.allowedScrollTypesMask.contains(.continuous))
        XCTAssertTrue(zoom.allowedScrollTypesMask.contains(.discrete))
        XCTAssertFalse(MouseMagnification.accepts(enabled: false, modifiers: []))
        XCTAssertTrue(MouseMagnification.accepts(enabled: false, modifiers: [.command]))
        XCTAssertTrue(MouseMagnification.accepts(enabled: true, modifiers: []))
        let factor = MouseMagnification.factor(from: 1, translation: 120)
        XCTAssertGreaterThan(factor, 1)
        XCTAssertEqual(MouseMagnification.factor(from: factor, translation: -120), 1, accuracy: 0.001)
        controls.setZoom(.infinity)
        XCTAssertEqual(controls.zoom, 1)
        controls.setZoom(6)
        XCTAssertEqual(controls.zoom, 5)
    }

    @MainActor
    func testPullCancelsOrAddsExactlyOneBlankSheetAndPreservesSelectionOnUndo() throws {
        let view = PaperTextView.make()
        let controls = EditingControls()
        controls.view = view
        let surface = EditorSurface(editor: view, controls: controls)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let controller = UIViewController()
        window.rootViewController = controller
        controller.view.addSubview(surface)
        window.makeKeyAndVisible()
        surface.frame = CGRect(x: 0, y: 0, width: 720, height: 610)
        view.text = "Erste Seite 🚲"
        let old = try XCTUnwrap(view.text)
        view.selectedRange = NSRange(location: 0, length: 5)
        view.invalidatePages()
        surface.layoutIfNeeded()
        let undo = try XCTUnwrap(view.undoManager)
        undo.removeAllActions()
        surface.handlePull(state: .began, translation: 0, atBottom: true)
        surface.handlePull(state: .changed, translation: -70, atBottom: true)
        let indicator = try XCTUnwrap(descendant(SheetIndicator.self, in: surface))
        XCTAssertFalse(indicator.isHidden)
        XCTAssertNotNil(indicator.accessibilityValue)
        surface.handlePull(state: .ended, translation: -75, atBottom: true)
        XCTAssertTrue(indicator.isHidden)
        XCTAssertEqual(view.text, old)
        surface.handlePull(state: .began, translation: 0, atBottom: true)
        surface.handlePull(state: .changed, translation: -130, atBottom: true)
        XCTAssertEqual(view.text, old)
        surface.handlePull(state: .changed, translation: -SheetPull.distance, atBottom: true)
        XCTAssertEqual(view.text, old + PageBreak.separator)
        surface.handlePull(state: .changed, translation: -390, atBottom: true)
        surface.handlePull(state: .ended, translation: -400, atBottom: true)
        XCTAssertEqual(view.text, old + PageBreak.separator)
        XCTAssertEqual(view.sheetCount, 2)
        XCTAssertEqual(view.selectedRange.location, view.textStorage.length)
        controls.undo()
        view.layoutIfNeeded()
        XCTAssertEqual(view.text, old)
        XCTAssertEqual(view.sheetCount, 1)
        XCTAssertEqual(view.selectedRange, NSRange(location: 0, length: 5))
        controls.redo()
        view.layoutIfNeeded()
        XCTAssertEqual(view.sheetCount, 2)
        controls.paged = false
        XCTAssertFalse(controls.appendSheet())
        XCTAssertEqual(view.text, old + PageBreak.separator)
    }

    @MainActor
    func testConsecutiveBreaksTypingReopeningAndPrinting() throws {
        let view = PaperTextView.make()
        let controls = EditingControls()
        controls.view = view
        view.frame = CGRect(x: 0, y: 0, width: 700, height: 520)
        view.text = "Küste 🚆"
        view.invalidatePages()
        view.layoutIfNeeded()
        XCTAssertTrue(controls.appendSheet())
        XCTAssertTrue(controls.appendSheet())
        XCTAssertEqual(view.sheetCount, 3)
        view.insertText("Dritte Seite")
        view.invalidatePages()
        view.layoutIfNeeded()
        let manager = view.layoutManager
        let glyph = manager.glyphIndexForCharacter(at: view.textStorage.length - 1)
        let frame = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        XCTAssertEqual(controls.layout.pageIndex(at: frame.minY), 2)
        XCTAssertTrue(controls.appendSheet())
        XCTAssertEqual(view.sheetCount, 4)
        let index = NavigationIndex(view: view, paper: controls.layout)
        XCTAssertEqual(index.pages.count, 4)
        let source = RichDocument(text: view.attributedText)
        let saved = try RichDocument(rtf: source.rtf())
        XCTAssertEqual(saved.text.string, source.text.string)
        let bytes = try DocumentExchange.export(saved).data
        let imported = try DocumentExchange.readCopy(from: temporaryCopy(bytes))
        XCTAssertEqual(imported.text.string, source.text.string)
        let docx = XCTAttachment(data: bytes, uniformTypeIdentifier: "org.openxmlformats.wordprocessingml.document")
        docx.name = "Umbrueche"
        docx.lifetime = .keepAlways
        add(docx)
        for doc in [saved, imported] {
            var paper = PageLayout()
            paper.totalEnabled = true
            let data = try paper.render(doc).data
            let pdf = try XCTUnwrap(PDFDocument(data: data))
            XCTAssertEqual(pdf.pageCount, 4)
            XCTAssertTrue(pdf.page(at: 0)?.string?.contains("Küste") == true)
            XCTAssertTrue(pdf.page(at: 2)?.string?.contains("Dritte Seite") == true)
            XCTAssertTrue(pdf.page(at: 3)?.string?.contains("Seite 4 von 4") == true)
            if doc.text === saved.text {
                let proof = XCTAttachment(data: data, uniformTypeIdentifier: "com.adobe.pdf")
                proof.name = "UmbruechePDF"
                proof.lifetime = .keepAlways
                add(proof)
            }
        }
    }

    @MainActor
    func testDOCXRemovesOnlyTheSyntheticParagraphTerminator() throws {
        for original in ["Ende", "Ende\n\n", "A\n\nB" + PageBreak.separator + "\n"] {
            var copy = RichDocument(text: NSAttributedString(string: original))
            for _ in 0..<2 {
                let bytes = try DocumentExchange.export(copy).data
                copy = try DocumentExchange.readCopy(from: temporaryCopy(bytes))
                XCTAssertEqual(copy.text.string, original)
            }
        }
    }

    @MainActor
    func testBlankDocumentCanStartWithABlankPageAndDeleteIt() throws {
        let view = PaperTextView.make()
        let controls = EditingControls()
        controls.view = view
        view.frame = CGRect(x: 0, y: 0, width: 620, height: 450)
        view.layoutIfNeeded()
        XCTAssertTrue(controls.appendSheet())
        XCTAssertEqual(view.sheetCount, 2)
        let saved = try RichDocument(rtf: RichDocument(text: view.attributedText).rtf())
        XCTAssertEqual(saved.text.string, PageBreak.separator)
        let pdf = try XCTUnwrap(PDFDocument(data: saved.layout.render(saved).data))
        XCTAssertEqual(pdf.pageCount, 2)
        view.deleteBackward()
        view.invalidatePages()
        view.layoutIfNeeded()
        XCTAssertEqual(view.sheetCount, 1)
        XCTAssertTrue(view.text.isEmpty)
    }

    @MainActor
    func testProgressRingInEditor() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let title = NSAttributedString(string: "Am Hafen", attributes: [.font: UIFont.boldSystemFont(ofSize: 24)])
        let editor = NavigationStack {
            DocumentEditor(document: .constant(RichDocument(text: title)), fileURL: nil)
                .navigationTitle("Ausflug").navigationBarTitleDisplayMode(.inline)
        }
        window.rootViewController = UIHostingController(rootView: editor)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        try await settleEditor(in: window)
        let surface = try XCTUnwrap(descendant(EditorSurface.self, in: window))
        let view = surface.editor
        view.contentOffset = view.bounded(CGPoint(x: 0, y: view.contentSize.height))
        surface.handlePull(state: .began, translation: 0, atBottom: true)
        surface.handlePull(state: .changed, translation: -SheetPull.distance * 0.75, atBottom: true)
        let ring = try XCTUnwrap(descendant(SheetIndicator.self, in: surface))
        XCTAssertEqual(ring.accessibilityValue, "75%")
        XCTAssertTrue(surface.bounds.contains(ring.frame))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Seitenring"
        attachment.lifetime = .keepAlways
        add(attachment)
        surface.handlePull(state: .cancelled, translation: 0, atBottom: true)
        XCTAssertTrue(ring.isHidden)
    }
}

extension WordCraftTests {
    @MainActor
    func testStudioChecklist() async throws {
        try await checkListScreen(version: .studio, expected: "Testliste 4.0")
        XCTAssertEqual(ChecklistVersion.studio.total, 20)
    }

    @MainActor
    func testPageActionsKeepUnicodeFormattingObjectsAndUndo() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let controller = UIViewController()
        window.rootViewController = controller
        let view = PaperTextView.make()
        controller.view.addSubview(view)
        window.makeKeyAndVisible()
        view.frame = CGRect(x: 0, y: 0, width: 720, height: 610)
        let controls = EditingControls()
        controls.view = view
        let s = PageBreak.separator
        let source = NSMutableAttributedString(string: "Zug 🚆" + s, attributes: [.foregroundColor: Ink.ui("156082")])
        source.append(NSAttributedString(attachment: try BlockAttachment(.newTable)))
        source.append(NSAttributedString(string: s + "Küste"))
        view.attributedText = source
        view.invalidatePages()
        view.layoutIfNeeded()
        let undo = try XCTUnwrap(view.undoManager)
        undo.removeAllActions()
        let first = NavigationIndex(view: view, paper: controls.layout)
        XCTAssertEqual(first.pages.count, 3)
        XCTAssertTrue(controls.changePage(2, action: .remove, expecting: first))
        XCTAssertEqual(view.text, "Zug 🚆" + s + "Küste")
        XCTAssertTrue(controls.objects().isEmpty)
        XCTAssertFalse(controls.changePage(2, action: .remove, expecting: first))
        controls.undo()
        view.layoutIfNeeded()
        XCTAssertEqual(view.text, source.string)
        XCTAssertEqual(controls.objects().count, 1)
        func change(_ n: Int, _ action: PageAction) {
            let index = NavigationIndex(view: view, paper: controls.layout)
            XCTAssertTrue(controls.changePage(n, action: action, expecting: index))
        }
        change(2, .duplicate)
        XCTAssertEqual(controls.objects().count, 2)
        change(1, .move(4))
        XCTAssertTrue(view.text.hasSuffix("Küste" + s + "Zug 🚆"))
        let color = try XCTUnwrap(view.textStorage.attribute(.foregroundColor, at: view.textStorage.length - 1, effectiveRange: nil) as? UIColor)
        XCTAssertEqual(Ink.hex(color), "156082")
        change(4, .blank)
        XCTAssertEqual(view.sheetCount, 5)
        change(5, .remove)
        XCTAssertEqual(view.sheetCount, 4)
        change(1, .blank)
        XCTAssertTrue(view.text.contains(s + s))
        change(2, .remove)
        XCTAssertEqual(view.sheetCount, 4)
        change(1, .remove)
        XCTAssertEqual(controls.objects().count, 1)
        XCTAssertEqual(view.sheetCount, 3)
    }

    @MainActor
    func testAutomaticPageDeletionRemovesOnlyItsOriginalCharacters() throws {
        let view = PaperTextView.make()
        let controls = EditingControls()
        controls.view = view
        view.frame = CGRect(x: 0, y: 0, width: 640, height: 600)
        view.attributedText = NSAttributedString(string: (1...240).map { "Zeile \($0) 🚲" }.joined(separator: "\n"),
                                                 attributes: [.font: UIFont.systemFont(ofSize: 17)])
        view.invalidatePages()
        view.layoutIfNeeded()
        let index = NavigationIndex(view: view, paper: controls.layout)
        guard index.pages.count > 2 else { XCTFail("Missing pages"); return }
        let text = view.text as NSString
        let expected = text.substring(to: index.pages[1].range.location) + text.substring(from: index.pages[2].range.location)
        XCTAssertTrue(controls.changePage(2, action: .remove, expecting: index))
        XCTAssertEqual(view.text, expected)
    }

    @MainActor
    func testColorRangeAndMixedStylesAfterSaving() throws {
        XCTAssertEqual(Ink.parse(" #04a58d "), "04A58D")
        XCTAssertNil(Ink.parse("xyz123"))
        XCTAssertNil(Ink.parse("FF00"))
        for palette in [Ink.classic, Ink.modern] {
            XCTAssertEqual(Set(palette).count, 60)
            for entry in palette { XCTAssertEqual(Ink.hex(Ink.ui(entry)), entry) }
        }
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.attributedText = NSAttributedString(string: "🌊 Meer", attributes: [.font: UIFont.boldSystemFont(ofSize: 18)])
        view.selectedRange = NSRange(location: 3, length: 4)
        controls.setColor(Ink.ui("156082"))
        controls.highlight(Ink.ui("FFF2CC"))
        let copy = try RichDocument(rtf: RichDocument(text: view.attributedText).rtf())
        let attrs = copy.text.attributes(at: 3, effectiveRange: nil)
        let color = try XCTUnwrap(attrs[.foregroundColor] as? UIColor)
        XCTAssertEqual(Ink.hex(color), "156082")
        XCTAssertTrue((attrs[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) == true)
        XCTAssertNotNil(view.textStorage.attribute(.backgroundColor, at: 4, effectiveRange: nil))
        XCTAssertNil(view.textStorage.attribute(.backgroundColor, at: 0, effectiveRange: nil))
    }

    @MainActor
    func testTableGeometryColorMergeAndSplit() throws {
        var table = DocumentObject(cells: [["Tag", "Ort"], ["Fr", "Köln"]])
        table.widths = [100, 230]
        table.heights = [44, 80]
        table.fills = ["1:0": "00B050"]
        XCTAssertTrue(table.editTable(.merge(1, 0)))
        XCTAssertEqual(table.cells?[1], ["Fr Köln", ""])
        XCTAssertTrue(table.editTable(.swapRows(1, 0)))
        XCTAssertTrue(table.merged(0, 0))
        XCTAssertEqual(table.fills?["0:0"], "00B050")
        XCTAssertEqual(table.rowHeight(0), 80)
        let attachment = try BlockAttachment(table)
        let saved = try RichDocument(text: NSAttributedString(attachment: attachment)).rtf()
        let read = try RichDocument(rtf: saved)
        let block = try XCTUnwrap(read.text.attribute(.attachment, at: 0, effectiveRange: nil) as? BlockAttachment)
        XCTAssertTrue(block.model.merged(0,0))
        XCTAssertTrue(table.editTable(.split(0,0)))
        XCTAssertTrue(table.editTable(.swapColumns(0,1)))
        XCTAssertEqual(table.columnWidth(0), 230)
        XCTAssertEqual(table.fills?["0:1"], "00B050")
        XCTAssertEqual(table.cells?[0][1], "Fr Köln")
    }

    @MainActor
    func testPictureCropRotationWrapAndLayers() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 80), format: format).image { c in
            UIColor.blue.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 200, height: 80))
        }
        var photo = try DocumentObject.photo(XCTUnwrap(image.pngData()))
        photo.cropX = 25
        photo.rotation = 1
        photo.left = 1
        photo.top = 0
        XCTAssertEqual(photo.renderedPhoto(limit: 600)?.size, CGSize(width: 80, height: 100))
        let view = PaperTextView.make()
        view.frame = CGRect(x: 0, y: 0, width: 700, height: 500)
        for flow in [PictureFlow.wrap, .behind, .front, .inline] {
            photo.placement = flow
            let part = NSMutableAttributedString(attachment: try BlockAttachment(photo))
            part.append(NSAttributedString(string: "\nWasser und Sonne"))
            view.attributedText = part
            view.invalidatePages()
            view.layoutIfNeeded()
            let container = try XCTUnwrap(view.textContainer as? PaperContainer)
            XCTAssertEqual(container.pictures.count, flow == .inline ? 0 : 1)
            XCTAssertEqual(container.exclusionPaths.isEmpty, flow != .wrap)
            let data = try PageLayout().render(RichDocument(text: part)).data
            let pdf = try XCTUnwrap(PDFDocument(data: data))
            XCTAssertEqual(pdf.pageCount, 1)
            XCTAssertTrue(pdf.page(at: 0)?.string?.contains("Wasser") == true)
        }
    }

    func testBackupsStaySeparateAndSkipEmptyReplacements() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = RecoveryStore(folder: folder)
        let a = folder.appendingPathComponent("a.rtf")
        let b = folder.appendingPathComponent("b.rtf")
        try await store.save(RichDocument(text: NSAttributedString(string: "Start")), file: a)
        try await store.save(RichDocument(text: NSAttributedString(string: "Ziel")), file: b)
        try await store.save(RichDocument(), file: a)
        let first = try await store.read(a)
        let second = try await store.read(b)
        XCTAssertEqual(first.text.string, "Start")
        XCTAssertEqual(second.text.string, "Ziel")
        try await store.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    @MainActor
    func testPaletteAndPageManagementScreens() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let controls = EditingControls()
        let view = PaperTextView.make()
        view.frame = window.bounds
        view.attributedText = try WritingTemplate.report.content()
        controls.view = view
        controls.appendSheet()
        view.insertText("Ergebnisse für das zweite Quartal")
        controls.appendSheet()
        for palette in [true, false] {
            if palette {
                window.rootViewController = UIHostingController(rootView: InkPalette(marker: false, code: "156082", apply: { _ in })
                    .frame(width: 480, height: 570).background(.background, in: RoundedRectangle(cornerRadius: 22))
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.gray.opacity(0.25)))
            } else {
                window.rootViewController = UIHostingController(rootView: DocumentNavigation(controls: controls, startOnPages: true))
            }
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(850))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = palette ? "Farben" : "Seiten"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}

extension WordCraftTests {
    @MainActor
    func testWriterChecklist() async throws {
        try await checkListScreen(version: .writer, expected: "Testliste 5.0")
        XCTAssertEqual(ChecklistVersion.writer.total, 20)
    }

    func testHorizontalRevealAndLongerPull() {
        XCTAssertFalse(PageSwipe.horizontal(CGPoint(x: -10, y: 80)))
        XCTAssertTrue(PageSwipe.horizontal(CGPoint(x: -40, y: 5)))
        XCTAssertFalse(PageSwipe.reveal(open: false, travel: -7, speed: -40))
        XCTAssertTrue(PageSwipe.reveal(open: false, travel: -35, speed: 0))
        XCTAssertTrue(PageSwipe.reveal(open: false, travel: -16, speed: -260))
        XCTAssertFalse(PageSwipe.reveal(open: true, travel: 35, speed: 0))
        var pull = SheetPull()
        pull.begin(translation: 0, atBottom: true)
        XCTAssertFalse(pull.update(translation: -171, atBottom: true))
        XCTAssertEqual(pull.progress, 2.0/3.0, accuracy: 0.001)
        XCTAssertFalse(pull.update(translation: -255, atBottom: true))
        XCTAssertTrue(pull.update(translation: -256.5, atBottom: true))
        XCTAssertFalse(pull.update(translation: -470, atBottom: true))
    }

    @MainActor
    func testPictureDeleteFromSecondaryMenuPreservesTextAndUndo() throws {
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 45)).image { c in
            UIColor.blue.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 100, height: 45))
        }
        let block = try DocumentObject.photo(XCTUnwrap(photo.pngData()))
        let controls = EditingControls()
        let editor = PaperTextView.make()
        controls.view = editor
        let surface = EditorSurface(editor: editor, controls: controls)
        surface.frame = CGRect(x: 0, y: 0, width: 660, height: 600)
        try controls.put(block, replacing: nil)
        surface.layoutIfNeeded()
        let button = try XCTUnwrap(surface.subviews.compactMap { $0 as? UIButton }.first)
        XCTAssertTrue(button.menu?.children.compactMap { $0 as? UIAction }.contains { $0.title == "Bild löschen" && $0.attributes.contains(.destructive) } == true)
        let view = TestTextView()
        controls.view = view
        let source = NSMutableAttributedString(string: "Anfang\n")
        source.append(NSAttributedString(attachment: try BlockAttachment(block)))
        source.append(NSAttributedString(string: "\nEnde"))
        view.attributedText = source
        let target = try XCTUnwrap(controls.objects().first)
        view.history.groupsByEvent = false
        view.history.beginUndoGrouping()
        controls.deleteObject(target)
        view.history.endUndoGrouping()
        XCTAssertEqual(view.text, "Anfang\nEnde")
        controls.undo()
        XCTAssertEqual(view.text, source.string)
        XCTAssertEqual(controls.objects().first, target)
    }

    @MainActor
    func testCustomListsAndParagraphFramesSurviveWorkingCopy() throws {
        let controls = EditingControls()
        let view = TestTextView()
        controls.view = view
        view.text = "Zug 🚂\nBus"
        view.selectedRange = NSRange(location: 0, length: view.textStorage.length)
        controls.formatList(ListPattern(form: .roman, color: "156082", size: 15), start: 4)
        XCTAssertEqual(view.text, "IV.\tZug 🚂\nV.\tBus")
        let style = FrameStyle(edges: 31, ink: "104862", weight: 3, dash: 1, shade: "D9F2D0")
        controls.frameParagraphs(style)
        let copy = try RichDocument(rtf: RichDocument(text: view.attributedText).rtf())
        view.attributedText = copy.text
        let data = try XCTUnwrap(copy.text.attribute(.wcFrame, at: 1, effectiveRange: nil) as? Data)
        XCTAssertEqual(try JSONDecoder().decode(FrameStyle.self, from: data), style)
        XCTAssertEqual(controls.documentPatterns().first?.form, .roman)
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        XCTAssertTrue(controls.continueList(at: view.selectedRange))
        XCTAssertTrue(view.text.hasSuffix("\nVI.\t"))
        XCTAssertTrue(controls.continueList(at: view.selectedRange))
        XCTAssertFalse(view.text.hasSuffix("\nVI.\t"))
        view.selectedRange = NSRange(location: 0, length: view.textStorage.length)
        controls.formatList(ListPattern(form: .upper, after: ")"), start: 26)
        XCTAssertEqual(view.text, "Z)\tZug 🚂\nAA)\tBus\n")
        controls.formatList(nil)
        XCTAssertEqual(view.text, "Zug 🚂\nBus\n")
        XCTAssertEqual(ListPattern(form: .outline, parents: [2,3]).prefix(7), "2.3.7.\t")
        XCTAssertEqual(ListPattern(form: .padded).prefix(1), "01.\t")
    }

    @MainActor
    func testNumberedHeadingsAndUpdatingContents() throws {
        let controls = EditingControls()
        let view = PaperTextView.make()
        view.frame = CGRect(x: 0, y: 0, width: 700, height: 500)
        controls.view = view
        view.text = "Kapitel\nRegion\nAusblick"
        for (i,name) in ["Kapitel","Region","Ausblick"].enumerated() {
            view.selectedRange = (view.text as NSString).range(of: name)
            let style = try XCTUnwrap(TextPreset.styles.first { $0.heading == (i == 1 ? 2 : 1) })
            controls.applyPreset(style)
        }
        controls.formatList(ListPattern(form: .outline), byHeading: true)
        XCTAssertEqual(view.text, "1.\tKapitel\n1.1.\tRegion\n2.\tAusblick")
        view.selectedRange = NSRange(location: 0, length: 0)
        XCTAssertTrue(controls.makeContents())
        XCTAssertTrue(view.text.hasPrefix("Inhaltsverzeichnis\n"))
        XCTAssertTrue(controls.makeContents())
        XCTAssertEqual(view.text.components(separatedBy: "Inhaltsverzeichnis").count, 2)
        XCTAssertEqual(NavigationIndex(view: view, paper: controls.layout).headings.count, 3)
    }

    @MainActor
    func testBreakFirstPageAndNotesInPrint() throws {
        let controls = EditingControls()
        let view = PaperTextView.make()
        view.frame = CGRect(x: 0, y: 0, width: 700, height: 500)
        controls.view = view
        view.text = "TitelseiteText"
        view.selectedRange = NSRange(location: 10, length: 0)
        controls.breakAtCaret()
        XCTAssertEqual(view.text, "Titelseite" + PageBreak.separator + "Text")
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        controls.addNote("Quelle am Seitenende", endnote: false)
        controls.addNote("Anmerkung im Anhang", endnote: true)
        var paper = PageLayout()
        paper.uniqueCover = true
        paper.coverHeader = "Deckblatt"
        paper.header = "Bericht"
        paper.numberFrom = 2
        paper.numberStart = 7
        paper.lineNumbers = true
        let copy = try RichDocument(rtf: RichDocument(text: view.attributedText, layout: paper).rtf())
        XCTAssertEqual(copy.layout, paper)
        XCTAssertEqual(PaperNote.entries(copy.text).count, 1)
        let pdf = try XCTUnwrap(PDFDocument(data: paper.render(copy).data))
        XCTAssertEqual(pdf.pageCount, 2)
        XCTAssertTrue(pdf.page(at: 0)?.string?.contains("Deckblatt") == true)
        XCTAssertTrue(pdf.page(at: 1)?.string?.contains("Quelle am Seitenende") == true)
        XCTAssertTrue(pdf.page(at: 1)?.string?.contains("Anmerkung im Anhang") == true)
        XCTAssertTrue(paper.bands(page: 2, total: 2).contains { $0.0.string == "7" })
    }

    func testHistoryKeepsThreeDistinctVersions() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = RecoveryStore(folder: folder)
        let file = folder.appendingPathComponent("Dokument.rtf")
        for value in ["eins","zwei","drei","vier","vier"] {
            try await store.save(RichDocument(text: NSAttributedString(string: value)), file: file)
        }
        for (index, value) in ["vier","drei","zwei"].enumerated() {
            let item = try await store.read(file, version: index)
            XCTAssertEqual(item.text.string, value)
        }
        try await store.clear()
    }

    @MainActor
    func testRecoveryDeduplicatesTablesAndBreaksButKeepsLayoutChanges() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = RecoveryStore(folder: folder)
        let file = folder.appendingPathComponent("Tabelle.rtf")
        let table = DocumentObject(cells: [["Ziel", "Zeit"], ["Köln", "12 Uhr"]])
        let text = NSMutableAttributedString(string: "Titel" + PageBreak.separator)
        text.append(NSAttributedString(attachment: try BlockAttachment(table)))
        for margin in [10, 15, 20, 20, 15] {
            var paper = PageLayout()
            paper.marginMM = margin
            try await store.save(RichDocument(text: text, layout: paper), file: file)
        }
        for (index, margin) in [15, 20, 10].enumerated() {
            let copy = try await store.read(file, version: index)
            XCTAssertEqual(copy.layout.marginMM, margin)
            XCTAssertEqual(copy.text.string, text.string)
            let block = copy.text.attribute(.attachment, at: text.length - 1, effectiveRange: nil) as? BlockAttachment
            XCTAssertEqual(block?.model.cells, table.cells)
        }
        try await store.clear()
    }

    @MainActor
    func testGermanWriterPanels() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let controls = EditingControls()
        let view = PaperTextView.make()
        view.frame = window.bounds
        view.text = "Erstes Kapitel\nZweites Kapitel"
        controls.view = view
        let panels: [(String,AnyView)] = [
            ("Listen",AnyView(ListLibrary(controls: controls, tab: 1))),
            ("Rahmen",AnyView(BorderPanel(controls: controls))),
            ("Absatz",AnyView(ParagraphOptions(controls: controls))),
            ("Stile",AnyView(FormatGallery(controls: controls)))]
        for (name, panel) in panels {
            window.rootViewController = UIHostingController(rootView: panel)
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(650))
            let navigation = try XCTUnwrap(descendant(UINavigationBar.self, in: window))
            XCTAssertFalse(navigation.topItem?.title?.isEmpty ?? true)
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}

extension WordCraftTests {
    @MainActor
    func testPaletteAndTableContrast() throws {
        XCTAssertEqual(Ink.palette.count, 64)
        XCTAssertEqual(Set(Ink.palette).count, 64)
        XCTAssertTrue(Ink.palette.contains(Ink.fern))
        for color in Ink.palette {
            XCTAssertEqual(Ink.hex(Ink.ui(color)), color)
            let background = Ink.luminance(color)
            let text = Ink.luminance(Ink.hex(Ink.foreground(on: color)))
            XCTAssertGreaterThanOrEqual((max(background, text) + 0.05) / (min(background, text) + 0.05), 4.5)
        }
        let ring = SheetIndicator()
        ring.display(0.65)
        let arc = try XCTUnwrap(ring.layer.sublayers?.compactMap { $0 as? CAShapeLayer }.last)
        XCTAssertEqual(Ink.hex(UIColor(cgColor: try XCTUnwrap(arc.strokeColor))), Ink.fern)
        ring.display(1)
        XCTAssertEqual(Ink.hex(UIColor(cgColor: try XCTUnwrap(arc.strokeColor))), Ink.fern)
    }

    @MainActor
    func testCellExceptionsAndMergedColumns() throws {
        var table = DocumentObject.newTable
        table.paint(.cell(1,1), color: "04A58D")
        table.applyTheme(TableTheme.styles[0])
        XCTAssertEqual(table.tableColor(1,1), "04A58D")
        XCTAssertTrue(table.editTable(.merge(2,0)))
        table.paint(.column(1), color: "FFC000")
        XCTAssertEqual(table.tableColor(2,0), "FFC000")
        XCTAssertTrue(table.editTable(.split(2,0)))
        XCTAssertEqual(table.tableColor(2,1), "FFC000")
        table.paint(.row(2), color: nil)
        XCTAssertEqual(table.tableColor(2,1), table.stripeColor)
        XCTAssertTrue(table.editTable(.insertColumn(0)))
        XCTAssertEqual(table.tableColor(1,2), "FFC000")
        XCTAssertEqual(table.tableColor(0,0), Ink.fern)
    }

    @MainActor
    func testColoredTableWorkingFileAndExchange() async throws {
        var table = DocumentObject(cells: [["Tag","Ziel","Abfahrt"],["Fr","Köln","08:10"],["Sa","Bonn","09:15"]])
        table.applyTheme(TableTheme.styles[0])
        table.paint(.cell(1,1), color: "FFF5CC")
        let controls = EditingControls()
        let view = TestTextView()
        controls.view = view
        view.text = "Reiseplan\n"
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        try controls.put(table, replacing: nil)
        let saved = try RichDocument(rtf: RichDocument(text: view.attributedText).rtf())
        view.attributedText = saved.text
        let restored = try XCTUnwrap(controls.objects().first?.model)
        XCTAssertEqual(restored.headerInk, table.headerInk)
        XCTAssertEqual(restored.fills, table.fills)
        let docx = try DocumentExchange.export(saved)
        let reopened = try DocumentExchange.readCopy(from: temporaryCopy(docx.data))
        view.attributedText = reopened.text
        let imported = try XCTUnwrap(controls.objects().first?.model)
        XCTAssertEqual(imported.stroke, table.stroke)
        for r in 0..<3 {
            for c in 0..<3 {
                XCTAssertEqual(imported.tableColor(r,c), table.tableColor(r,c))
            }
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: ObjectEditor(controls: controls, target: nil, model: restored))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Tabellenfarben"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testColorChecklist() async throws {
        try await checkListScreen(version: .colors, expected: "Testliste 6.0")
        XCTAssertTrue(TestProgress().report(version: .colors).contains("WordCraft 6.0"))
    }
}

extension WordCraftTests {
    func testViewerAndEditorAreRegisteredSeparately() throws {
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]])
        func role(_ type: UTType) -> String? {
            types.first { ($0["LSItemContentTypes"] as? [String])?.contains(type.identifier) == true }?["CFBundleTypeRole"] as? String
        }
        let docx = try XCTUnwrap(UTType(filenameExtension: "docx"))
        XCTAssertEqual(role(docx), "Viewer")
        XCTAssertTrue(DOCXCopy.readableContentTypes.contains(docx))
        XCTAssertFalse(RichDocument.writableContentTypes.contains(docx))
        XCTAssertEqual(role(.rtf), "Editor")
        XCTAssertTrue(RichDocument.writableContentTypes.contains(.rtf))
    }

    func testPreviewSnapshotsStayIndependentAndAreRemoved() throws {
        let bytes = Data(repeating: 42, count: 5_100_000)
        let source = DOCXCopy(data: bytes)
        let other = try DOCXPreviewFile(source)
        var snapshot: DOCXPreviewFile? = try DOCXPreviewFile(source)
        let url = try XCTUnwrap(snapshot?.url)
        XCTAssertNotEqual(url, other.url)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        snapshot = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try Data(contentsOf: other.url), bytes)
        XCTAssertThrowsError(try DOCXPreviewFile(DOCXCopy(data: Data())))
    }

    func testFailedConversionLeavesPreviewIntact() throws {
        let source = DOCXCopy(data: Data("unvollständig".utf8))
        let preview = try DOCXPreviewFile(source)
        XCTAssertThrowsError(try DocumentExchange.editableCopy(of: source))
        XCTAssertEqual(try Data(contentsOf: preview.url), source.data)
    }

    @MainActor
    func testDirectDOCXPreviewAndIndependentWorkingCopy() async throws {
        // Original worksheet for the viewer, generated by our own document writer.
        let title = "Messreihe im Schulgarten"
        let view = TestTextView()
        let controls = EditingControls()
        controls.view = view
        view.attributedText = NSAttributedString(string: title + "\n\nWie verändert sich die Temperatur im Tagesverlauf?\n\n",
                                                attributes: [.font: UIFont.systemFont(ofSize: 18)])
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        var table = DocumentObject(cells: [["Uhrzeit", "Temperatur"], ["08:00", "12 °C"], ["12:00", "19 °C"]])
        table.applyTheme(TableTheme.styles[0])
        try controls.put(table, replacing: nil)
        let source = try DocumentExchange.export(RichDocument(text: view.attributedText))
        let url = try temporaryCopy(source.data)
        let work = try DocumentExchange.editableCopy(of: source)
        let reopened = try RichDocument(rtf: work.rtf())
        XCTAssertTrue(reopened.text.string.contains(title))
        XCTAssertTrue(reopened.textForExport.contains("19 °C"))
        XCTAssertEqual(try Data(contentsOf: url), source.data)

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let host = UIHostingController(rootView: NavigationStack {
            DOCXViewer(source: source, fileURL: url).navigationTitle("Messreihe")
        })
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        func viewer(_ root: UIViewController) -> QLPreviewController? {
            if let preview = root as? QLPreviewController { return preview }
            for child in root.children {
                if let found = viewer(child) { return found }
            }
            return nil
        }
        let deadline = ContinuousClock.now + .seconds(10)
        while viewer(host) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        let controller = try XCTUnwrap(viewer(host))
        let provider = try XCTUnwrap(controller.dataSource)
        let item = provider.previewController(controller, previewItemAt: 0)
        let snapshot = try XCTUnwrap(item.previewItemURL)
        XCTAssertNotEqual(url, snapshot)
        XCTAssertEqual(try Data(contentsOf: snapshot), source.data)
        try await Task.sleep(for: .seconds(2))
        let screenshot = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: screenshot)
        attachment.name = "DOCXVorschau"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testOpeningChecklist() async throws {
        try await checkListScreen(version: .opening, expected: "Testliste 7.0")
        XCTAssertTrue(TestProgress().report(version: .opening).contains("WordCraft 7.0"))
    }
}

extension WordCraftTests {
    @MainActor
    func testDesktopWorksheetWithTableAndFigure() async throws {
        // Original chart and sample data drawn for this regression test.
        let graph = UIGraphicsImageRenderer(size: CGSize(width: 440, height: 190)).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 440, height: 190))
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 12, y: 150))
            path.addLine(to: CGPoint(x: 400, y: 150))
            path.move(to: CGPoint(x: 20, y: 10))
            path.addLine(to: CGPoint(x: 20, y: 164))
            UIColor.darkGray.setStroke()
            path.lineWidth = 2
            path.stroke()
            path.removeAllPoints()
            path.move(to: CGPoint(x: 20, y: 125))
            path.addLine(to: CGPoint(x: 180, y: 50))
            path.addLine(to: CGPoint(x: 380, y: 110))
            UIColor.systemGreen.setStroke()
            path.lineWidth = 5
            path.stroke()
        }
        let picture = try DocumentObject.photo(XCTUnwrap(graph.pngData()))
        var table = DocumentObject(cells: [["Zeit","Temperatur"],["08:00","12 °C"],["14:00","21 °C"]])
        table.applyTheme(TableTheme.styles[0])
        let controls = EditingControls()
        let view = TestTextView()
        controls.view = view
        view.attributedText = NSAttributedString(string: "Temperatur im Schulgarten\n\n",
                                                attributes: [.font: UIFont.boldSystemFont(ofSize: 24)])
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        try controls.put(picture, replacing: nil)
        try controls.put(table, replacing: nil)
        let original = try DocumentExchange.export(RichDocument(text: view.attributedText))
        let file = try temporaryCopy(original.data)
        let input = try DesktopInput(file: file)
        let session = DesktopSession()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: DesktopSurface(session: session, input: input))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(90)
        while !session.ready && !session.stopped && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(200))
        }
        XCTAssertTrue(session.ready)
        let web = try XCTUnwrap(session.web)
        let loaded = try await web.callAsyncJavaScript("""
            for(let i=0;i<60;i++) {
                const doc = await window.wordcraft.docInspect({text:true});
                if(JSON.stringify(doc).includes("Schulgarten")) return true;
                await new Promise(resolve=>setTimeout(resolve,200));
            }
            return false;
            """, arguments: [:], in: nil, contentWorld: .page)
        XCTAssertEqual(loaded as? Bool, true)
        let image = try await web.takeSnapshot(configuration: nil)
        let attachment = XCTAttachment(image: image)
        attachment.name = "Arbeitsblatt"
        attachment.lifetime = .keepAlways
        add(attachment)
        await session.save(pdf: false)
        let output = try XCTUnwrap(session.output)
        view.attributedText = try DocumentExchange.readCopy(from: output.url).text
        XCTAssertTrue(controls.objects().contains { $0.model.picture != nil })
        XCTAssertTrue(controls.objects().contains { $0.model.cells == table.cells })
        XCTAssertEqual(try Data(contentsOf: file), original.data)
    }

    @MainActor
    func testDesktopOpensEditsAndExportsOffline() async throws {
        // Original worksheet, generated with our existing DOCX writer.
        let original = RichDocument(text: NSAttributedString(string: "Schulgarten\n\nMesswerte am Montag"))
        let source = try DocumentExchange.export(original)
        let input = DesktopInput(copy: source, url: nil)
        let session = DesktopSession()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: DesktopSurface(session: session, input: input))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(120)
        while !session.ready && !session.stopped && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(200))
        }
        let web = try XCTUnwrap(session.web)
        let state = try? await web.evaluateJavaScript("document.readyState + ' ' + document.body.innerText.slice(0,100) + ' ' + typeof window.wordcraft")
        XCTAssertTrue(session.ready, "\(String(describing: state)) \(session.error ?? "")")
        guard session.ready else { return }
        let result = try await web.callAsyncJavaScript("""
            for(let i=0;i<50;i++) {
                const doc = await window.wordcraft.docInspect({text:true});
                if (JSON.stringify(doc).includes("Schulgarten")) break;
                await new Promise(resolve=>setTimeout(resolve,100));
            }
            const list = await window.wordcraft.commands();
            await window.wordcraft.execute('text.insert',{text:'Temperatur '});
            return JSON.stringify(list).includes('text.insert');
            """, arguments: [:], in: nil, contentWorld: .page)
        XCTAssertEqual(result as? Bool, true)
        try await Task.sleep(for: .seconds(1))
        let image = try await web.takeSnapshot(configuration: nil)
        let attachment = XCTAttachment(image: image)
        attachment.name = "PCModus"
        attachment.lifetime = .keepAlways
        add(attachment)
        await session.save(pdf: false)
        let output = try XCTUnwrap(session.output)
        XCTAssertEqual(output.url.pathExtension.lowercased(), "docx")
        let reopened = try DocumentExchange.readCopy(from: output.url)
        XCTAssertTrue(reopened.text.string.contains("Schulgarten"))
        XCTAssertTrue(reopened.text.string.contains("Temperatur"))
        XCTAssertEqual(try DocumentExchange.editableCopy(of: source).text.string, original.text.string)
        session.finish(false)
        XCTAssertTrue(session.canRetry)
        XCTAssertTrue(session.needsConfirmation)
        session.retry()
        session.finish(true)
        await session.save(pdf: true)
        let pdf = try XCTUnwrap(session.output)
        XCTAssertGreaterThan(try XCTUnwrap(PDFDocument(url: pdf.url)).pageCount, 0)
        session.finish(true)
        await session.save(pdf: true, annotate: true)
        let notes = try XCTUnwrap(session.annotation)
        XCTAssertGreaterThan(try XCTUnwrap(PDFDocument(data: notes.file.data)).pageCount, 0)
        XCTAssertFalse(session.exporting)
        XCTAssertNil(session.output)
        XCTAssertFalse(session.canRetry)
    }

    @MainActor
    func testDesktopFilePickerPreservesOriginalBytesAndFormat() throws {
        let data = Data("# Frühling".utf8)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Versuch.MD")
        try data.write(to: url)
        let opened = try DesktopInput(file: url)
        XCTAssertEqual(opened.name, "Versuch.MD")
        XCTAssertEqual(opened.bytes, data)
        XCTAssertEqual(try Data(contentsOf: url), data)
        XCTAssertThrowsError(try DesktopInput(file: dir.appendingPathComponent("Programm.exe")))
    }

    @MainActor
    func testDesktopResourceIsolationAndCopyNames() throws {
        let copy = DOCXCopy(data: Data("Daten".utf8))
        let assets = DesktopAssets(source: DesktopInput(copy: copy, url: nil))
        let input = try XCTUnwrap(URL(string: "wordcraft-pc://local/input"))
        XCTAssertEqual(try assets.resource(input).0, copy.data)
        for link in ["https://local/input", "wordcraft-pc://external/input", "wordcraft-pc://local/Info.plist"] {
            let url = try XCTUnwrap(URL(string: link))
            XCTAssertThrowsError(try assets.resource(url))
        }
        let file = try DesktopOutput(name: "../../Entwurf.docx", data: copy.data)
        XCTAssertEqual(file.url.lastPathComponent, "Entwurf-Kopie.docx")
        XCTAssertEqual(try Data(contentsOf: file.url), copy.data)
        XCTAssertThrowsError(try DesktopOutput(name: ".docx", data: copy.data))
    }

    @MainActor
    func testDesktopChecklist() async throws {
        try await checkListScreen(version: .desktop, expected: "Testliste 8.0")
        XCTAssertTrue(TestProgress().report(version: .desktop).contains("WordCraft 8.0"))
    }
}

extension WordCraftTests {
    private func pencilSample() -> PDFCopy {
        let bounds = CGRect(x: 0, y: 0, width: 540, height: 720)
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { renderer in
            for number in 1...2 {
                renderer.beginPage()
                let title = number == 1 ? "Meine Notizen" : "Ergebnisse"
                title.draw(at: CGPoint(x: 46, y: 53), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 24),
                                                                     .foregroundColor: UIColor.darkGray])
                for y in stride(from: 134, to: 680, by: 40) {
                    UIColor.lightGray.setFill()
                    renderer.cgContext.fill(CGRect(x: 46, y: y, width: 448, height: 1))
                }
            }
        }
        return PDFCopy(data: data)
    }

    private func sampleStroke() -> PKDrawing {
        let points: [PKStrokePoint] = (0...60).map { i in
            let pos = CGPoint(x: CGFloat(54 + i * 4), y: CGFloat(120 + 9 * sin(Double(i) / 4)))
            return PKStrokePoint(location: pos,
                          timeOffset: Double(i) / 60, size: CGSize(width: 6, height: 6),
                          opacity: 1, force: 0.6, azimuth: 0, altitude: 1)
        }
        let path = PKStrokePath(controlPoints: points, creationDate: Date())
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .blue), path: path)])
    }

    @MainActor
    func testPencilGateToolsAndPages() throws {
        let book = PencilBook(file: pencilSample(), start: 0)
        XCTAssertEqual(book.canvas.drawingPolicy, .pencilOnly)
        for (tip, kind) in [(WritingTip.graphite, PKInkingTool.InkType.pencil), (.ballpoint, .pen),
                            (.fountain, .fountainPen), (.marker, .marker)] {
            book.tip = tip
            XCTAssertEqual((book.canvas.tool as? PKInkingTool)?.inkType, kind)
        }
        book.tip = .eraser
        XCTAssertTrue(book.canvas.tool is PKEraserTool)
        book.canvas.drawing = sampleStroke()
        book.active = false
        XCTAssertFalse(book.canvas.isUserInteractionEnabled)
        XCTAssertFalse(book.canvas.drawing.strokes.isEmpty)
        book.move(to: 1)
        XCTAssertTrue(book.canvas.drawing.strokes.isEmpty)
        book.move(to: 0)
        book.active = true
        XCTAssertTrue(book.canvas.isUserInteractionEnabled)
        XCTAssertEqual(book.canvas.drawing.strokes.count, 1)
        XCTAssertTrue(book.dirty)
        book.saved()
        book.canvas.drawing = PKDrawing()
        XCTAssertTrue(book.snapshot().isEmpty)
        XCTAssertTrue(book.dirty)
    }

    @MainActor
    func testPencilPDFOutputHasVisibleInkAndPreservesSource() throws {
        let sample = pencilSample()
        let ink = sampleStroke().dataRepresentation()
        let result = try PencilPaper.export(sample, drawings: [0: ink])
        let source = try XCTUnwrap(PDFDocument(data: sample.data))
        let copy = try XCTUnwrap(PDFDocument(data: result.data))
        XCTAssertEqual(copy.pageCount, source.pageCount)
        // Compare page content at 1:1 in one color space. PDFKit thumbnails
        // include presentation details and PNG encoders may vary their metadata.
        func pixels(_ document: PDFDocument, _ index: Int) throws -> Data {
            let page = try XCTUnwrap(document.page(at: index))
            let ref = try XCTUnwrap(page.pageRef)
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try XCTUnwrap(CGContext(data: nil, width: 540, height: 720, bitsPerComponent: 8,
                                                  bytesPerRow: 540 * 4, space: space,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(UIColor.white.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 540, height: 720))
            context.drawPDFPage(ref)
            return Data(bytes: try XCTUnwrap(context.data), count: context.bytesPerRow * context.height)
        }
        let untouched = try XCTUnwrap(copy.page(at: 1))
        let original = try XCTUnwrap(source.page(at: 1))
        XCTAssertTrue(untouched.string?.contains("Ergebnisse") == true)
        XCTAssertEqual(untouched.string, original.string)
        XCTAssertEqual(untouched.bounds(for: .cropBox), original.bounds(for: .cropBox))
        XCTAssertNotEqual(try pixels(source, 0), try pixels(copy, 0))
        XCTAssertEqual(try pixels(source, 1), try pixels(copy, 1))
        let annotated = try pixels(copy, 0)
        let bluePixels = stride(from: 0, to: annotated.count, by: 4).filter { offset in
            Int(annotated[offset + 2]) - Int(annotated[offset]) > 120
        }
        XCTAssertFalse(bluePixels.isEmpty)
        XCTAssertTrue(bluePixels.allSatisfy { offset in
            let x = offset / 4 % 540, y = offset / 4 / 540
            return (45...305).contains(x) && (98...143).contains(y)
        })
        XCTAssertEqual(try PencilPaper.export(sample, drawings: [:]).data, sample.data)
        XCTAssertThrowsError(try PencilPaper.export(sample, drawings: [2: ink]))
        XCTAssertThrowsError(try PencilPaper.export(PDFCopy(data: Data()), drawings: [0: ink]))
        let rendered = try XCTUnwrap(copy.page(at: 0)).thumbnail(of: CGSize(width: 540, height: 720), for: .cropBox)
        let attachment = XCTAttachment(image: rendered)
        attachment.name = "PDFNotiz"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPencilToolbarAndChecklist() async throws {
        try await checkListScreen(version: .pencil, expected: "Testliste 9.0")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: PencilPDF(file: pencilSample(), name: "Blatt.pdf"))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        let canvas = try XCTUnwrap(descendant(InkCanvas.self, in: window))
        XCTAssertTrue(canvas.isUserInteractionEnabled)
        XCTAssertGreaterThan(canvas.bounds.height, 0)
        canvas.drawing = sampleStroke()
        try await Task.sleep(for: .milliseconds(400))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Stiftleiste"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
