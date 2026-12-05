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
        XCTAssertFalse(app.staticTexts["progressLabel"].exists, "the buds replace the written count")
        TapTarget.assertFullTarget(app.buttons["hintButton"], in: app) { app.otherElements["tutorSheet"].waitForExistence(timeout: 2) }
        XCTAssertEqual(app.buttons["hintButton"].label, "Help from the bee")
    }

    /// The opening card and the Done card both hold a button the kid must reach, at the largest text size.
    func testOpenAndDoneKeepTheirButtonsReachableAtTheLargestTextSize() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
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
        TapTarget.assertFullTarget(app.buttons["meadowButton"], in: app) { app.buttons["meadowButton"].waitForNonExistence(timeout: 3) }
    }
}
