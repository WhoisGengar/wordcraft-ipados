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
    private func descendant<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let match = view as? T { return match }
        for child in view.subviews {
            if let match = descendant(type, in: child) { return match }
        }
        return nil
    }
}
