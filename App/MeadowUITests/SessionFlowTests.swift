import XCTest

/// The first UI flows from the architecture doc, run on the iOS Simulator.
/// Launch arguments make runs repeatable: a reset profile, a fixed seed, and no speech.
final class SessionFlowTests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
        app.launch()
    }

    // MARK: Helpers (the tests read the screen; they never know the engine's internals)

    func startSession() {
        let home = app.buttons["homeStart"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        home.tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
    }

    /// The correct answer, read from the problem shown on screen (the equation and the prompt).
    func correctAnswer() -> Int? {
        let text = app.staticTexts["equation"].label
        let numbers = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        if text.contains("?"), text.contains("+"), numbers.count == 2, text.firstIndex(of: "?")! > text.firstIndex(of: "=")! { return numbers[0] + numbers[1] }   // "a + b = ?"
        if text.contains("?"), text.contains("+"), numbers.count == 2 { return numbers[1] - numbers[0] }                                                         // "f + ? = total"
        if text.contains("\u{2212}"), numbers.count == 2 { return numbers[0] - numbers[1] }                                                                      // "a - b = ?"
        if numbers.count == 2 { return app.staticTexts["prompt"].label.contains("more") ? max(numbers[0], numbers[1]) : min(numbers[0], numbers[1]) }          // compare
        if numbers.count == 1 {   // place value: the prompt names the place exactly ("How many tens?")
            let n = numbers[0]
            switch app.staticTexts["prompt"].label {
            case "How many hundreds?": return n / 100
            case "How many tens?": return n / 10 % 10
            case "How many ones?": return n % 10
            default: break
            }
        }
        if numbers.count == 1 { return numbers[0] }                                                                                                              // "Tap n"
        return nil
    }

    func answerCorrectly() {
        guard let answer = correctAnswer() else { return XCTFail("no equation on screen") }
        if app.buttons["checkTapped"].exists {
            for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
            app.buttons["checkTapped"].tap()
        } else {
            let tile = app.buttons["\(answer)"]
            XCTAssertTrue(tile.waitForExistence(timeout: 3), "choice \(answer)")
            tile.tap()
        }
    }

    func answerWrong() {
        guard let answer = correctAnswer() else { return XCTFail("no equation on screen") }
        for index in 0..<4 {
            let tile = app.buttons["choice-\(index)"]
            if tile.exists, tile.label != "\(answer)" { tile.tap(); return }
        }
        XCTFail("no wrong choice found")
    }

    /// True if the text contains the answer as a whole number (so "10" does not contain "1").
    func statesNumber(_ text: String, _ answer: Int) -> Bool {
        text.components(separatedBy: CharacterSet.decimalDigits.inverted).contains("\(answer)")
    }

    func progress() -> String { (app.otherElements["progressBar"].value as? String) ?? "" }

    /// Answers correctly through warm-up and the teach step until practice begins.
    func reachPractice() {
        while !app.buttons["hintButton"].exists || app.staticTexts["From yesterday"].exists {
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].exists { answerCorrectly() } else { _ = app.staticTexts["equation"].waitForExistence(timeout: 2) }
        }
    }

    // MARK: Flows

    func testCorrectPathSessionReachesDone() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["parentSentence"].label.contains("passed Parts of 5"), app.staticTexts["parentSentence"].label)
        XCTAssertTrue(app.staticTexts["streakLabel"].label.contains("1 day"))
    }

    func testWrongAnswerThenTalkThroughThenWorkedExampleThenRetrySameItem() {
        startSession()
        reachPractice()
        let equation = app.staticTexts["equation"].label
        let answer = correctAnswer()!
        answerWrong()
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3), "the talk-through opens inside the session")
        XCTAssertFalse(statesNumber(app.staticTexts["tutorText"].label, answer), "never states the answer")
        XCTAssertEqual(app.staticTexts["equation"].label, equation, "same item")
        // A reply moves to the next, narrower question.
        app.buttons["tutorReply-0"].tap()
        XCTAssertFalse(statesNumber(app.staticTexts["tutorText"].label, answer))
        // Then the worked example: a walkthrough with a highlighted step each, ending on "Try again".
        app.buttons["tutorReply-0"].tap()
        XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 3), "the worked example walks through steps")
        var steps = 1
        while app.buttons["walkNext"].exists && steps < 30 { app.buttons["walkNext"].tap(); steps += 1 }
        XCTAssertGreaterThanOrEqual(steps, 3, "at least three distinct steps")
        XCTAssertEqual(app.buttons["tutorReply-0"].label, "Try again")
        app.buttons["tutorReply-0"].tap()
        XCTAssertFalse(app.otherElements["tutorSheet"].exists, "back to retrying the same item")
        XCTAssertFalse(app.staticTexts["walkCaption"].exists, "the walkthrough is gone")
        XCTAssertEqual(app.staticTexts["equation"].label, equation, "retry the same item")
        let before = progress()
        answerCorrectly()
        XCTAssertNotEqual(progress(), before, "progress moves when the kid fixes it")
    }

    func testDoItAloneHasNoHintButton() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["Show me you can do it"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        XCTAssertTrue(app.staticTexts["Show me you can do it"].exists)
        XCTAssertFalse(app.buttons["hintButton"].exists)
        answerWrong()
        XCTAssertFalse(app.otherElements["tutorSheet"].exists, "no talk-through in the do-it-alone check")
    }

    /// Writes screenshots of the main screens for design review. Skipped unless MEADOW_SCREENSHOT_DIR is set
    /// (pass it as TEST_RUNNER_MEADOW_SCREENSHOT_DIR to xcodebuild).
    func testCaptureScreensForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        func shot(_ name: String) {
            let png = app.screenshot().pngRepresentation
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5)); shot("01-home")
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5)); shot("02-open")
        app.buttons["startButton"].tap()
        // warm-up item
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 3)); shot("03-warmup")
        answerCorrectly()
        XCTAssertTrue(app.buttons["walkNext"].waitForExistence(timeout: 3)); shot("04-teach")
        while app.buttons["walkNext"].exists { app.buttons["walkNext"].tap() }
        XCTAssertTrue(app.buttons["teachDone"].waitForExistence(timeout: 3))
        app.buttons["teachDone"].tap()
        XCTAssertTrue(app.buttons["hintButton"].waitForExistence(timeout: 3)); shot("05-practice")
        answerWrong()
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3)); shot("06-talk-through")
        app.buttons["tutorReply-0"].tap(); app.buttons["tutorReply-0"].tap(); shot("07-worked-example")
        while app.buttons["walkNext"].exists { app.buttons["walkNext"].tap() }
        app.buttons["tutorReply-0"].tap()
        var count = 0
        while !app.staticTexts["Show me you can do it"].exists && count < 20 { count += 1; answerCorrectly() }
        shot("08-do-it-alone")
        while !app.staticTexts["doneTitle"].exists && count < 40 { count += 1; answerCorrectly() }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 3)); shot("09-close")
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 3)); shot("10-meadow")
    }

    // MARK: The meadow

    /// A skill not yet checked is its own dotted seed and never looks passed.
    func testMeadowNeverShowsAnUncheckedSkillAsPassed() {
        app.terminate()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-profile", "unchecked"]
        app.launch()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        let passedStates: Set<String> = ["passedAlone", "mastered", "inReview"]
        let count20 = app.buttons["flower-count20"].firstMatch
        XCTAssertTrue(count20.waitForExistence(timeout: 3))
        XCTAssertEqual(count20.value as? String, "notChecked")
        for id in ["count20", "parts5", "make10"] {
            let value = (app.buttons["flower-\(id)"].firstMatch.value as? String) ?? ""
            XCTAssertFalse(passedStates.contains(value), "\(id) is \(value)")
        }
    }

    /// After finishing, the meadow shows the skill that was passed, and it is not a menu.
    func testMeadowAfterDoneShowsPassedSkillAndIsNotAMenu() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["flower-parts5"].firstMatch.value as? String, "passedAlone")
        XCTAssertEqual(app.buttons["flower-make10"].firstMatch.value as? String, "current")
        app.buttons["flower-make10"].firstMatch.tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.exists, "tapping a flower does not start a lesson")
        XCTAssertTrue(app.buttons["homeStart"].exists, "the home is the meadow, with Next lesson at the bottom")
        XCTAssertFalse(app.buttons["startButton"].exists, "tapping a flower never starts a lesson")
    }

    /// The daily plan: a due skill comes back as warm-up, and a clean recall makes it mastered.
    func testColdRecallMastersTheSkill() {
        startSession()
        XCTAssertTrue(app.staticTexts["From yesterday"].waitForExistence(timeout: 5), "a passed skill with no review date is due")
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["flower-count20"].firstMatch.value as? String, "mastered", "recalled with no help")
    }

    // MARK: The v1 track, facts within 20

    /// Plays a whole session on a skill, answering from what is on screen, and reaches Done.
    func playWholeSession(skill: String) {
        app.terminate()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-skill", skill]
        app.launch()
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5), skill)
    }

    func testCompareSessionReachesDone() { playWholeSession(skill: "compare") }
    func testAddWithin20SessionReachesDone() { playWholeSession(skill: "add20") }
    func testSubtractWithin20SessionReachesDone() { playWholeSession(skill: "sub20") }
    func testPlaceValueSessionReachesDone() { playWholeSession(skill: "place1") }
    func testTwoDigitAddWithRegroupingSessionReachesDone() { playWholeSession(skill: "add2r") }
    func testTwoDigitSubtractWithRegroupingSessionReachesDone() { playWholeSession(skill: "sub2r") }
    func testHundredsPlaceValueSessionReachesDone() { playWholeSession(skill: "place2") }
    func testThreeDigitAddAndSubtractSessionReachesDone() { playWholeSession(skill: "add3") }

    /// The meadow shows the whole draft v1 track with no code change beyond content.
    func testMeadowListsEveryNodeAndNoUncheckedOneLooksPassed() {
        app.terminate()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-profile", "unchecked"]
        app.launch()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        let passed: Set<String> = ["passedAlone", "mastered", "inReview"]
        for id in ["count20", "parts5", "make10", "compare", "add10", "sub10", "add20", "sub20", "place1", "add2", "sub2", "add2r", "sub2r", "place2", "add3"] {
            let flower = app.buttons["flower-\(id)"].firstMatch
            XCTAssertTrue(flower.waitForExistence(timeout: 3), id)
            XCTAssertFalse(passed.contains((flower.value as? String) ?? ""), id)
        }
    }

    /// Review screenshots of the new problem shapes and the longer meadow. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureV1TrackForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        for skill in ["compare", "add20", "sub20", "place1", "add2r", "sub2r", "place2", "add3"] {
            app.terminate()
            app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-skill", skill]
            app.launch()
            startSession()
            var guardCount = 0
            while !(app.buttons["hintButton"].exists && app.buttons["choice-0"].exists && !app.staticTexts["From yesterday"].exists) && guardCount < 20 { guardCount += 1; if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap() } else if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap() } else if app.staticTexts["equation"].exists { answerCorrectly() } }
            XCTAssertTrue(app.buttons["hintButton"].waitForExistence(timeout: 3))
            shot("v1-\(skill)-item")
            answerWrong()
            XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3))
            shot("v1-\(skill)-hint")
        }
        app.terminate()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-profile", "unchecked"]
        app.launch()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        shot("v1-meadow-top")
    }
}
