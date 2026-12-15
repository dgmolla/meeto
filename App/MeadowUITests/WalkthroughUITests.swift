import XCTest

/// The worked example plays on one page: it lights, fills and crosses off the picture one part at a time as Bee says it (MDW-210 piece 1).
final class WalkthroughUITests: XCTestCase {
    var app: XCUIApplication!

    /// `rate` is the walkthrough's clock speed: 1 plays in real time (a test that looks at a moment of it), the default skips ahead to the end.
    func launch(skill: String, rate: Int = 40, extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-walkrate", "\(rate)", "-uitest-seed", "5", "-uitest-skill", skill, "-uitest-teach", "-uitest-autostart"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 8), "a new skill opens with the walkthrough")
    }

    var stepCount: Int {
        var n = 0
        while app.buttons["walkStep-\(n)"].exists { n += 1 }
        return n
    }

    /// The caption of each step, read by playing from that step's dot and pausing on its first beat. Needs a real-time clock.
    func captionsByStep() -> [String] {
        (0..<stepCount).map { i in
            app.buttons["walkStep-\(i)"].tap()
            app.buttons["walkPause"].tap()
            return app.staticTexts["walkCaption"].label
        }
    }

    func testCountingPlaysOnItsOwnAndEndsOnMyTurn() {
        launch(skill: "count20")
        WalkWait.forTheEnd(app)
        XCTAssertTrue(app.staticTexts["walkCaption"].label.hasPrefix("All counted."))
        XCTAssertGreaterThanOrEqual(stepCount, 3)
        XCTAssertFalse(app.staticTexts["equation"].exists, "the walkthrough is not the kid's own problem")
        XCTAssertEqual(app.buttons["teachDone"].label, "My turn")
        app.buttons["teachDone"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5), "then the kid's own item")
    }

    func testThereIsNoBackOrNextOnlyPlayReplayAndAStepDotEach() {
        launch(skill: "add20")
        XCTAssertFalse(app.buttons["walkNext"].exists)
        XCTAssertFalse(app.buttons["walkBack"].exists)
        XCTAssertEqual(stepCount, 4)
        for i in 0..<4 { XCTAssertEqual(app.buttons["walkStep-\(i)"].label, "Watch step \(i + 1) of 4") }
        XCTAssertEqual(app.buttons["walkReplay"].label, "Watch again from the start")
        XCTAssertTrue(["Play", "Pause"].contains(app.buttons["walkPause"].label))
    }

    func testRegroupingExampleShowsTheTradeStepByStep() {
        launch(skill: "sub2r", rate: 1)
        let captions = captionsByStep()
        XCTAssertGreaterThanOrEqual(captions.count, 4)
        XCTAssertTrue(captions.contains { $0.contains("Trade a ten for ten ones") }, captions.joined(separator: " | "))
        XCTAssertTrue(captions.last!.contains("is left"))
        XCTAssertFalse(captions.contains { $0.contains("worked out") }, "the old generic wording is gone")
    }

    func testPauseHoldsThePageAndPlayCarriesOn() {
        launch(skill: "count20", rate: 1)
        let pause = app.buttons["walkPause"]
        XCTAssertEqual(pause.label, "Pause", "it plays on its own")
        pause.tap()
        XCTAssertEqual(pause.label, "Play")
        let held = app.staticTexts["walkCaption"].label
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertEqual(app.staticTexts["walkCaption"].label, held, "the picture holds while it is paused")
        pause.tap()
        XCTAssertEqual(pause.label, "Pause")
    }

    func testReplayStartsOverAndAStepDotStartsFromItsStep() {
        launch(skill: "add20", rate: 1)
        app.buttons["walkStep-2"].tap()
        app.buttons["walkPause"].tap()
        let third = app.staticTexts["walkCaption"].label
        app.buttons["walkReplay"].tap()
        app.buttons["walkPause"].tap()
        let first = app.staticTexts["walkCaption"].label
        XCTAssertNotEqual(first, third)
        XCTAssertTrue(first.hasPrefix("Start with"), first)
    }

    /// The big number under the picture grows with Bee's count, one number to a beat, and holds where it is when paused. Real-time clock.
    func testTheBigNumberCountsUpWithBeeAndHoldsWhenPaused() {
        launch(skill: "count20", rate: 1)
        var seen: [String] = []
        let end = Date().addingTimeInterval(30)
        while Date() < end, seen.last != "4" {
            let now = app.staticTexts["walkRunning"].label
            if now != seen.last, now != " " { seen.append(now) }
            usleep(50_000)
        }
        XCTAssertEqual(seen, ["1", "2", "3", "4"], "one number to a beat, in order, none skipped")
        app.buttons["walkPause"].tap()
        let held = app.staticTexts["walkRunning"].label
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(app.staticTexts["walkRunning"].label, held, "it holds while paused")
        app.buttons["walkPause"].tap()
        XCTAssertEqual(app.buttons["walkPause"].label, "Pause")
    }

    /// A tens-and-ones number: paused in the middle of counting its tens, the big number is the count so far and the answer is not up yet.
    func testPlaceValuePausedMidCountShowsTheCountSoFarNotTheResult() {
        launch(skill: "place1", rate: 1)
        var now = ""
        let end = Date().addingTimeInterval(40)
        while Date() < end {
            now = app.staticTexts["walkRunning"].label
            if now == "2" { break }
            usleep(50_000)
        }
        app.buttons["walkPause"].tap()
        let held = app.staticTexts["walkRunning"].label
        XCTAssertEqual(held, "2", "paused on the second number counted")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(app.staticTexts["walkRunning"].label, held)
        app.buttons["walkPause"].tap()
        WalkWait.forTheEnd(app)
        XCTAssertTrue(app.buttons["teachDone"].exists || app.staticTexts["teachPrompt"].exists, "Play carried on to the end")
    }

    func testEveryWalkthroughControlIsABigTarget() {
        launch(skill: "add10")
        for id in ["walkReplay", "walkPause", "walkStep-0", "walkStep-1"] {
            let f = app.buttons[id].frame
            XCTAssertGreaterThanOrEqual(f.width, 44 - 0.001, id); XCTAssertGreaterThanOrEqual(f.height, 44 - 0.001, id)
        }
    }

    /// Review screenshots of each step for several kinds. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureWalkthroughsForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let device = ProcessInfo.processInfo.environment["MEADOW_DEVICE"] ?? "dev"
        for skill in ["count20", "compare", "add10", "add20", "sub10", "place1", "add2r", "sub2r", "add3"] {
            launch(skill: skill, rate: 1)
            for i in 0..<stepCount {
                app.buttons["walkStep-\(i)"].tap()
                app.buttons["walkPause"].tap()
                try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/after-\(device)-walk-\(skill)-\(i + 1).png"))
            }
            app.terminate()
        }
    }
}
