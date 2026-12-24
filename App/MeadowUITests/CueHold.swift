import XCTest

/// A right answer is held on screen while its cue plays (0.7 s, 0.5 s with Reduce Motion), and the debug marker `cueHeld` shows it.
/// A test that answers more than once waits the hold out, so its next tap lands on the next card and not on the held one.
enum CueHold {
    static func waitOut(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let held = app.otherElements["cueHeld"]
        guard held.exists else { return }
        XCTAssertTrue(held.waitForNonExistence(timeout: 8), "the held right answer gave way to the next card", file: file, line: line)
    }

    /// The debug marker's count of cues asked for so far (its label is the kind and the count, "right 3"), 0 before the first, and the kind of the last.
    static func cues(_ app: XCUIApplication) -> (count: Int, kind: String) {
        let marker = app.otherElements["cuePlayed"]
        guard marker.exists else { return (0, "") }
        let parts = marker.label.split(separator: " ")
        return (Int(parts.last ?? "0") ?? 0, String(parts.first ?? ""))
    }
}
