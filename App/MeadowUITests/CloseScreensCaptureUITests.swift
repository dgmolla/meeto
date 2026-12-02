import XCTest

/// Review screenshots of the two kid close screens. Skipped unless MEADOW_SCREENSHOT_DIR is set.
final class CloseScreensCaptureUITests: XCTestCase {
    func shot(_ app: XCUIApplication, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    func testCaptureSessionClose() throws {
        guard ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] != nil else { throw XCTSkip("no screenshot dir") }
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
        app.launch()
        app.buttons["homeStart"].tap()
        app.buttons["startButton"].tap()
        for _ in 0..<40 where !app.staticTexts["doneTitle"].exists {
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2), let answer = ProblemReader.answer(app) {
                if app.buttons["checkTapped"].exists {
                    for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                    app.buttons["checkTapped"].tap()
                } else { app.buttons["\(answer)"].tap() }
            }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        try shot(app, "session-close")
    }

    func testCapturePlacementClose() throws {
        guard ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] != nil else { throw XCTSkip("no screenshot dir") }
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-noprofiles", "-uitest-silent", "-uitest-seed", "5"]
        app.launch()
        // First-run flow only exists after PR 5; this runs on current main.
        FirstRun.addFirstKid(app, name: "Leo")
        app.buttons["placementStart"].tap()
        for _ in 0..<30 where !app.staticTexts["placementDoneTitle"].exists {
            if app.staticTexts["equation"].waitForExistence(timeout: 2), let answer = ProblemReader.answer(app) {
                if app.buttons["checkTapped"].exists {
                    for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                    app.buttons["checkTapped"].tap()
                } else { app.buttons["\(answer)"].tap() }
            }
        }
        XCTAssertTrue(app.staticTexts["placementDoneTitle"].waitForExistence(timeout: 5))
        try shot(app, "placement-close")
    }
}
