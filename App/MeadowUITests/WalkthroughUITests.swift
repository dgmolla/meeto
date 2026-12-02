import XCTest

/// The worked example walks through steps: each one lights up part of the picture and says one short thing.
final class WalkthroughUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(skill: String) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-skill", skill, "-uitest-teach", "-uitest-autostart"]
        app.launch()
        XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 8), "a new skill opens with the walkthrough")
    }

    /// Taps through every step, returning the captions in order.
    func walk(shots: ((Int) -> Void)? = nil) -> [String] {
        var captions: [String] = [app.staticTexts["walkCaption"].label]
        shots?(0)
        while app.buttons["walkNext"].exists && captions.count < 30 {
            app.buttons["walkNext"].tap()
            let caption = app.staticTexts["walkCaption"].label
            captions.append(caption)
            shots?(captions.count - 1)
        }
        return captions
    }

    func testCountingExampleHasAtLeastThreeStepsAndEndsOnMyTurn() {
        launch(skill: "count20")
        let captions = walk()
        XCTAssertGreaterThanOrEqual(captions.count, 3)
        XCTAssertEqual(captions.first, "Touch the first dot.")
        XCTAssertTrue(captions.last!.hasPrefix("All counted."))
        XCTAssertFalse(app.staticTexts["equation"].exists, "the walkthrough is not the kid's own problem")
        XCTAssertTrue(app.buttons["teachDone"].exists)
        XCTAssertEqual(app.buttons["teachDone"].label, "My turn")
        app.buttons["teachDone"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5), "then the kid's own item")
    }

    func testRegroupingExampleShowsTheTradeStepByStep() {
        launch(skill: "sub2r")
        let captions = walk()
        XCTAssertGreaterThanOrEqual(captions.count, 4)
        XCTAssertTrue(captions.contains { $0.contains("Trade a ten for ten ones") }, captions.joined(separator: " | "))
        XCTAssertTrue(captions.last!.contains("is left"))
        XCTAssertFalse(captions.contains { $0.contains("worked out") }, "the old generic wording is gone")
    }

    func testBackAndTheStepCounterWork() {
        launch(skill: "add20")
        XCTAssertEqual(app.otherElements["walkSteps"].label, "Step 1 of 4")
        XCTAssertFalse(app.buttons["walkBack"].isEnabled)
        let first = app.staticTexts["walkCaption"].label
        app.buttons["walkNext"].tap()
        XCTAssertEqual(app.otherElements["walkSteps"].label, "Step 2 of 4")
        XCTAssertNotEqual(app.staticTexts["walkCaption"].label, first)
        app.buttons["walkBack"].tap()
        XCTAssertEqual(app.staticTexts["walkCaption"].label, first)
        XCTAssertTrue(app.buttons["walkReplay"].isHittable)
    }

    func testEveryWalkthroughControlIsABigTarget() {
        launch(skill: "add10")
        for id in ["walkNext", "walkReplay"] {
            let f = app.buttons[id].frame
            XCTAssertGreaterThanOrEqual(f.width, 44, id); XCTAssertGreaterThanOrEqual(f.height, 44, id)
        }
    }

    /// Review screenshots of each step for several kinds. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureWalkthroughsForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let device = ProcessInfo.processInfo.environment["MEADOW_DEVICE"] ?? "dev"
        for skill in ["count20", "compare", "add10", "add20", "sub10", "place1", "add2r", "sub2r", "add3"] {
            launch(skill: skill)
            _ = walk { i in try? self.app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/after-\(device)-walk-\(skill)-\(i + 1).png")) }
            app.terminate()
        }
    }
}
