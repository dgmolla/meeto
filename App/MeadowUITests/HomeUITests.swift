import XCTest

/// Home is the meadow: today's flower in view, the streak on top, one big button at the bottom.
final class HomeUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(_ extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + extra
        app.launch()
    }

    func testHomeShowsTheMeadowTheStreakAndNextLessonWithoutScrolling() {
        launch(["-uitest-report"])
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["homeStart"].label, "Next lesson")
        XCTAssertTrue(app.buttons["homeStart"].isHittable, "the big button is on screen, not below the fold")
        let streak = app.otherElements["streakLabel"].exists ? app.otherElements["streakLabel"] : app.staticTexts["streakLabel"]
        XCTAssertTrue(streak.waitForExistence(timeout: 3))
        XCTAssertEqual(streak.label, "6 days in a row")
        XCTAssertTrue(streak.isHittable, "the streak is visible without scrolling")
        XCTAssertEqual(app.buttons["flower-parts5"].firstMatch.value as? String, "current", "the meadow is the home")
        XCTAssertTrue(app.buttons["homeGrownUps"].isHittable)
    }

    func testAZeroStreakReadsGentlyAndNeverShowsLoss() {
        launch()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        let streak = app.otherElements["streakLabel"].exists ? app.otherElements["streakLabel"] : app.staticTexts["streakLabel"]
        XCTAssertEqual(streak.label, "Start your streak")
        for word in ["lost", "broke", "missed", "0 days"] { XCTAssertFalse(streak.label.lowercased().contains(word)) }
    }

    func testNextLessonStartsTheDaysLesson() {
        launch()
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.staticTexts["openTitle"].waitForExistence(timeout: 5))
    }

    func testFinishingALessonLandsBackOnTheMeadowWithTheStreakGrown() {
        launch()
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) {
                let text = app.staticTexts["equation"].label
                let n = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
                let answer: Int = (text.contains("?") && text.contains("+") && n.count == 2) ? n[1] - n[0] : (n.first ?? 0)
                if app.buttons["checkTapped"].exists {
                    for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                    app.buttons["checkTapped"].tap()
                } else { app.buttons["\(answer)"].tap() }
            }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5), "the close lands on the home meadow, no second meadow screen")
        let streak = app.otherElements["streakLabel"].exists ? app.otherElements["streakLabel"] : app.staticTexts["streakLabel"]
        XCTAssertEqual(streak.label, "1 day in a row")
        XCTAssertEqual(app.buttons["flower-parts5"].firstMatch.value as? String, "passedAlone")
    }

    func testANewKidSeesTheMeadowWithLetsSeeWhereYouAreInTheSameSlot() {
        launch(["-uitest-noprofiles"])
        XCTAssertTrue(app.buttons["homeGrownUps"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["homeStart"].exists)
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.buttons["addKid"].waitForExistence(timeout: 5)); app.buttons["addKid"].tap()
        let field = app.textFields["nicknameField"]; XCTAssertTrue(field.waitForExistence(timeout: 3)); field.tap(); field.typeText("Leo")
        app.buttons["saveProfile"].tap(); XCTAssertTrue(app.buttons["remove-Leo"].waitForExistence(timeout: 3))
        app.buttons["manageDone"].tap()
        XCTAssertTrue(app.buttons["homePlacement"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["homePlacement"].isHittable)
        XCTAssertFalse(app.buttons["homeStart"].exists, "no lesson and no invented progress before placement")
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.exists, "the meadow is behind it")
    }
}
