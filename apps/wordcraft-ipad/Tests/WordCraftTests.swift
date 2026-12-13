import SwiftUI
import UIKit
import XCTest
@testable import WordCraft

private final class TestTextView: UITextView {
    let history = UndoManager()
    override var undoManager: UndoManager? { history }
}

final class WordCraftTests: XCTestCase {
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
        while textView(in: window) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let view = try XCTUnwrap(textView(in: window))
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
    private func textView(in view: UIView) -> UITextView? {
        if let text = view as? UITextView { return text }
        for child in view.subviews {
            if let text = textView(in: child) { return text }
        }
        return nil
    }
}
