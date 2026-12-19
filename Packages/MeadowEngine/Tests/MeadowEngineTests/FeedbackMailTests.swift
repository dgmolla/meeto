import XCTest
@testable import MeadowEngine

/// MDW-151: Send feedback opens a mail to the support address the captain chose (admin@fitsy.org), carrying the note.
final class FeedbackMailTests: XCTestCase {
    func testTheMailGoesToTheSupportAddressWithTheNoteAsItsBody() throws {
        let note = "Meadow feedback (version 1.0, build 12)\n\nWhat worked well:\n\nFix & more"
        let url = try XCTUnwrap(FeedbackMail.url(to: "admin@fitsy.org", subject: "Meadow feedback", body: note))
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.scheme, "mailto")
        XCTAssertEqual(parts.path, "admin@fitsy.org")
        XCTAssertEqual(parts.queryItems?.first { $0.name == "subject" }?.value, "Meadow feedback")
        XCTAssertEqual(parts.queryItems?.first { $0.name == "body" }?.value, note, "the note survives encoding, including & and line breaks")
    }
}
