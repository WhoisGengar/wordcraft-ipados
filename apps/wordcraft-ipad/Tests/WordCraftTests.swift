import SwiftUI
import UIKit
import XCTest
@testable import WordCraft

final class WordCraftTests: XCTestCase {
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
