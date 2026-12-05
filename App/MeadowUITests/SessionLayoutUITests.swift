import XCTest

/// Approved Round 3 daily session: buds for progress, the bee as Help, the speaker beside the question.
/// AGENTS.md: every tap target is at least 44 pt and the session survives the largest text size.
final class SessionLayoutUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(_ extra: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "1", "-uitest-skill", "parts5"] + extra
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
        while app.buttons["walkNext"].exists {
            TapTarget.assertFullTarget(app.buttons["walkNext"], in: app) { true }
        }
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
        XCTAssertGreaterThanOrEqual(app.buttons["hintButton"].frame.minY, 20, "Help stays below the clock")
        XCTAssertGreaterThanOrEqual(app.buttons["choice-0"].frame.height, 88, "answer tiles are 88 to 100 pt tall")
    }
}
