import XCTest

/// Reads an element that the next card can take away, in one query.
enum Shown {
    /// The element's label, or nil when it is not on the page. `exists` then `label` are two queries, and on GitHub's runners a step
    /// gave way to a one-tap card between them, so the label read found no element and failed the test instead of reading it gone.
    static func label(_ element: XCUIElement) -> String? {
        (try? element.snapshot())?.label
    }
}
