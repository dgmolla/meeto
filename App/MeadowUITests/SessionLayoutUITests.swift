import XCTest

/// Approved Round 3 daily session: buds for progress, the bee as Help, the speaker beside the question.
/// AGENTS.md: every tap target is at least 44 pt and the session survives the largest text size.
final class SessionLayoutUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(_ extra: [String], skill: String = "parts5", seed: Int = 1) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "\(seed)", "-uitest-skill", skill] + extra
        app.launch()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        app.buttons["homeStart"].tap()
    }

    func testHelpSpeakerAndBudsAreFullTargetsAndBudsReadAsProgress() {
        launch(TapTarget.smallestTextSize)
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.otherElements["progressBar"].value as? String, "0 of 9", "today's buds, read to VoiceOver as a count")
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5))
        TapTarget.assertFullFrame(app.buttons["speakButton"], in: app)
        XCTAssertLessThan(app.buttons["speakButton"].frame.maxX, app.staticTexts["prompt"].frame.minX + 1, "the speaker sits beside the question")
        let writtenCount = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "\\d+ ?/ ?\\d+"))
        XCTAssertEqual(writtenCount.count, 0, "the buds replace the written N / M count")
        TapTarget.assertFullTarget(app.buttons["hintButton"], in: app) { app.otherElements["tutorSheet"].waitForExistence(timeout: 2) }
        XCTAssertEqual(app.buttons["hintButton"].label, "Help from the bee")
    }

    /// The opening card and the Done card both hold a button the kid must reach, at the largest text size.
    func testOpenAndDoneKeepTheirButtonsReachableAtTheLargestTextSize() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["A seed"].exists, "a new kid's opening card shows the seed they really have")
        TapTarget.save(app, "xxxl-open")
        TapTarget.assertFullTarget(app.buttons["startButton"], in: app) { app.buttons["startButton"].waitForNonExistence(timeout: 3) }
        var count = 0
        while !app.staticTexts["doneTitle"].exists && count < 40 {
            count += 1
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
        TapTarget.save(app, "xxxl-done")
        XCTAssertTrue(app.descendants(matching: .any)["A flower growing"].exists, "the flower grew one step because the day was finished")
        TapTarget.assertFullTarget(app.buttons["meadowButton"], in: app) { app.buttons["meadowButton"].waitForNonExistence(timeout: 3) }
    }

    /// Every answer tile, the worked example's buttons and Help stay reachable at the largest text size, by scrolling where they do not fit.
    func testAnswersAndTheWalkthroughStayReachableAtTheLargestTextSize() {
        launch(["-uitest-teach", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.buttons["walkNext"].waitForExistence(timeout: 5))
        TapTarget.save(app, "xxxl-teach")
        let steps = app.descendants(matching: .any)["walkSteps"]
        var presses = 0
        while app.buttons["walkNext"].exists && presses < 12 {
            presses += 1
            let before = steps.label
            // Each press must move the walkthrough on, which a missed touch on a clipped button would not.
            TapTarget.assertFullTarget(app.buttons["walkNext"], in: app) {
                let end = Date().addingTimeInterval(3)
                while Date() < end { if steps.label != before { return true }; usleep(100_000) }
                return false
            }
        }
        XCTAssertLessThan(presses, 12, "the walkthrough ended")
        TapTarget.assertFullTarget(app.buttons["teachDone"], in: app) { app.buttons["teachDone"].waitForNonExistence(timeout: 3) }
        var count = 0
        while !app.buttons["choice-3"].exists && count < 12 {
            count += 1
            guard app.staticTexts["equation"].waitForExistence(timeout: 3), let answer = ProblemReader.answer(app) else { break }
            if app.buttons["checkTapped"].exists {
                for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                app.buttons["checkTapped"].tap()
            } else { app.buttons["\(answer)"].tap() }
        }
        XCTAssertTrue(app.buttons["choice-3"].waitForExistence(timeout: 3), "reached an item with four answers")
        TapTarget.save(app, "xxxl-item")
        for index in 0..<4 { TapTarget.assertFullFrame(app.buttons["choice-\(index)"], in: app) }
        for index in [3, 2, 1, 0] {
            let tile = app.buttons["choice-\(index)"]
            XCTAssertLessThanOrEqual(tile.frame.maxY, app.windows.firstMatch.frame.maxY, "answer \(index) is on the screen, not below it")
        }
        let statusBar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        XCTAssertTrue(statusBar.exists, "the status bar is found")
        XCTAssertGreaterThanOrEqual(app.buttons["hintButton"].frame.minY, statusBar.frame.maxY, "Help stays below the clock")
        XCTAssertGreaterThanOrEqual(app.buttons["choice-0"].frame.height, 88, "answer tiles are 88 to 100 pt tall")
    }

    /// The tallest item (two ten-frames) on a small phone: the answer tiles keep their 88 pt or more, the page is scrolled
    /// to its end and a right answer pressed from there, and the next question then opens at its top, below the clock.
    func testTheTallestItemKeepsFullHeightAnswerTilesAtTheDefaultTextSize() {
        launch([], skill: "add20", seed: 9)
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        var count = 0
        // The warm-up ("From yesterday") shows a single five-frame; the practice items after it carry the ten-frames.
        while !(app.buttons["choice-3"].exists && !app.staticTexts["From yesterday"].exists) && count < 20 {
            count += 1
            guard app.staticTexts["equation"].waitForExistence(timeout: 3), let answer = ProblemReader.answer(app) else { break }
            if app.buttons["checkTapped"].exists {
                for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                app.buttons["checkTapped"].tap()
            } else { app.buttons["\(answer)"].tap() }
        }
        XCTAssertTrue(app.buttons["choice-3"].waitForExistence(timeout: 3), "reached a practice item with four answers")
        XCTAssertFalse(app.staticTexts["From yesterday"].exists, "past the warm-up")
        TapTarget.save(app, "default-item-add20")
        for index in 0..<4 { XCTAssertGreaterThanOrEqual(app.buttons["choice-\(index)"].frame.height, 88, "answer \(index) is not squeezed") }
        let equation = app.staticTexts["equation"]
        let before = equation.label
        guard let answer = ProblemReader.answer(app) else { return XCTFail("the question could not be read") }
        // Scrolled to its end first, so the next question can only open at its top if the page resets.
        let page = app.scrollViews.containing(.button, identifier: "choice-3").firstMatch
        let topBefore = app.descendants(matching: .any)["progressBar"].frame.minY
        page.swipeUp(velocity: .fast)
        XCTAssertLessThan(app.descendants(matching: .any)["progressBar"].frame.minY, topBefore - 10, "the page scrolled to its end")
        // The right answer's tile, pressed from wherever the page scrolls it to.
        let right = app.buttons.matching(NSPredicate(format: "label == %@", "\(answer)")).firstMatch
        TapTarget.assertFullTarget(right, in: app) { TapTarget.labelChanges(equation, from: before) }
        let statusBar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        let buds = app.descendants(matching: .any)["progressBar"]
        XCTAssertTrue(buds.waitForExistence(timeout: 3), "the next question shows the buds")
        TapTarget.save(app, "default-next-item-after-bottom-answer")
        XCTAssertGreaterThanOrEqual(buds.frame.minY, statusBar.frame.maxY, "the next question opens at its top, below the clock")
    }
}
