import XCTest

/// Types into a text field the way a test can rely on before its next tap.
enum TypedText {
    /// Taps `field`, types `text` and waits up to 5 s for the field to hold all of it.
    /// typeText can return before the app has taken in every key: on a busy iPhone SE at the largest text size the
    /// nickname field still read "Maria Gu" as Save was tapped, and that tap saved nothing.
    /// An empty field reads its placeholder, so there is nothing to wait for with no text: skip the field instead.
    static func enter(_ text: String, into field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        guard !text.isEmpty else { return XCTFail("an empty field reads its placeholder: skip the field instead", file: file, line: line) }
        field.tap()
        field.typeText(text)
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [typed], timeout: 5), .completed,
                       "the field holds \(text) before the test goes on (it reads \(field.value ?? "nothing"))", file: file, line: line)
    }
}
