import XCTest

/// Dot pictures are in rows of five and ten frames, never six or seven across, and tap targets stay 44 pt.
final class DotPicturesUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(skill: String, seed: Int, teach: Bool = false) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "\(seed)", "-uitest-skill", skill, "-uitest-autostart"] + (teach ? ["-uitest-teach"] : [])
        app.launch()
    }

    func testTapItemsAreFiveAcrossWithBigTargets() {
        launch(skill: "count20", seed: 9)   // tap 14
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 8))
        var rows: [Int: Int] = [:]   // y position -> dots in that row
        for slot in 0..<20 {
            let f = app.otherElements["slot-\(slot)"].firstMatch.frame
            XCTAssertGreaterThanOrEqual(f.width, 43.9, "slot \(slot)"); XCTAssertGreaterThanOrEqual(f.height, 43.9, "slot \(slot)")   // 44 pt, allowing for float rounding
            rows[Int(f.minY.rounded())] = (rows[Int(f.minY.rounded())] ?? 0) + 1
        }
        XCTAssertEqual(rows.count, 4, "20 dots are two ten frames of two rows")
        XCTAssertEqual(Set(rows.values), [5], "every row is exactly five: \(rows)")
        // The first row sits above the second, the second frame below the first.
        let ys = rows.keys.sorted()
        XCTAssertLessThan(app.otherElements["slot-4"].firstMatch.frame.maxX, app.otherElements["slot-0"].firstMatch.frame.minX + 5 * 52)
        XCTAssertEqual(Int(app.otherElements["slot-5"].firstMatch.frame.minY.rounded()), ys[1])
        XCTAssertEqual(Int(app.otherElements["slot-10"].firstMatch.frame.minY.rounded()), ys[2])
    }

    func testTappingSevenStillWorks() {
        launch(skill: "count20", seed: 20)   // tap 7
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["prompt"].label, "Tap 7 dots")
        XCTAssertEqual(app.staticTexts["equation"].label, "0 of 7")
        for slot in 0..<3 { app.otherElements["slot-\(slot)"].firstMatch.tap() }
        XCTAssertEqual(app.staticTexts["equation"].label, "3 of 7", "a running count of taps")
        for slot in 3..<7 { app.otherElements["slot-\(slot)"].firstMatch.tap() }
        app.buttons["checkTapped"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 3))
        XCTAssertNotEqual(app.staticTexts["equation"].label, "7 of 7", "the next problem")
    }

    /// Review screenshots, before and after. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureDotPicturesForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let tag = ProcessInfo.processInfo.environment["MEADOW_TAG"] ?? "after-dev"
        let cases: [(name: String, skill: String, seed: Int)] = [
            ("tap7", "count20", 20), ("tap14", "count20", 9), ("add-8-plus-5", "add20", 9), ("compare", "compare", 2),
            ("place-ones", "place1", 9), ("sub15", "sub20", 4), ("fill-to-10", "make10", 1)]
        for c in cases {
            launch(skill: c.skill, seed: c.seed, teach: true)
            var guardCount = 0
            while !app.staticTexts["equation"].exists && guardCount < 12 {
                guardCount += 1
                if app.buttons["walkPause"].waitForExistence(timeout: 3) && !app.buttons["teachDone"].exists { WalkWait.forTheEnd(app) }
                else if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap() }
            }
            XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5), c.name)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(tag)-\(c.name).png"))
            app.terminate()
        }
    }
}
