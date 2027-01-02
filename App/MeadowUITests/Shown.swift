import XCTest

/// Reads of an element whose state can change under the test: one the next card can take away, a switch a tap has not yet turned,
/// or one not yet scrolled into view.
enum Shown {
    /// The element's label, or nil when it is not on the page. `exists` then `label` are two queries, and on GitHub's runners a step
    /// gave way to a one-tap card between them, so the label read found no element and failed the test instead of reading it gone.
    static func label(_ element: XCUIElement) -> String? {
        (try? element.snapshot())?.label
    }

    /// Waits up to 5 s for a switch to read `value`. On a GitHub runner a tap that landed on the switch still read the old value
    /// right after it, so a test waits for the value the tap leads to rather than reading the one it replaces.
    static func waitForValue(_ value: String, of toggle: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let reads = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: toggle)
        XCTAssertEqual(XCTWaiter().wait(for: [reads], timeout: 5), .completed,
                       "\(message) (the switch should read \(value); it reads \((toggle.value as? String) ?? "nothing"))", file: file, line: line)
    }

    /// Taps a switch until it reads `value`: on a GitHub runner on iOS 26.2 one tap sometimes turned nothing, and the test then read the
    /// old value for the whole wait (SE shard 2, FamilySyncSwitchUITests). It taps again only after a full wait, when the switch still
    /// reads the old value, so a tap that registered late is never undone by a second one.
    static func tapUntil(_ value: String, of toggle: XCUIElement, attempts: Int = 3, _ message: String, tap: () -> Void,
                         file: StaticString = #filePath, line: UInt = #line) {
        for _ in 1..<max(attempts, 1) {
            tap()
            let reads = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: toggle)
            if XCTWaiter().wait(for: [reads], timeout: 5) == .completed { return }
        }
        tap()
        waitForValue(value, of: toggle, message, file: file, line: line)
    }

    /// Waits until the element is wholly inside the window and can be touched. `hittable` asked of an element still off screen, such as
    /// a flower before the meadow had scrolled to today on a GitHub runner, failed the test instead of reading false, so it is asked
    /// only once the element's frame is inside the window.
    static func waitInView(_ element: XCUIElement, of app: XCUIApplication, timeout: TimeInterval = 10, _ message: String,
                           file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch.frame
        let inView = NSPredicate { _, _ in window.contains(element.frame) && element.isHittable }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: inView, object: nil)], timeout: timeout), .completed,
                       "\(message): \(element.frame) in \(window)", file: file, line: line)
    }
}
