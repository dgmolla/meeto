import XCTest

/// Every question is one clear question or action, the biggest text on the panel, with the numbers under it.
final class QuestionClarityUITests: XCTestCase {
    var app: XCUIApplication!

    func firstItem(skill: String, seed: Int) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "\(seed)", "-uitest-skill", skill, "-uitest-teach", "-uitest-autostart"]
        app.launch()
        var guardCount = 0
        while !app.staticTexts["equation"].exists && guardCount < 12 {
            guardCount += 1
            if app.buttons["walkPause"].waitForExistence(timeout: 3) && !app.buttons["teachDone"].exists { WalkWait.forTheEnd(app) }
            else if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap() }
        }
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5))
    }

    func expect(_ skill: String, _ seed: Int, prompt: String, equation: String, file: StaticString = #filePath, line: UInt = #line) {
        firstItem(skill: skill, seed: seed)
        XCTAssertEqual(app.staticTexts["prompt"].label, prompt, file: file, line: line)
        XCTAssertEqual(app.staticTexts["equation"].label, equation, file: file, line: line)
        XCTAssertLessThan(app.staticTexts["prompt"].frame.minY, app.staticTexts["equation"].frame.minY, "the question comes first", file: file, line: line)
        XCTAssertGreaterThanOrEqual(app.staticTexts["prompt"].frame.height, 28, "the question is big text", file: file, line: line)
        app.terminate()
    }

    func testTapItemsSayWhatToDoAndCountTheTaps() { expect("count20", 20, prompt: "Tap 7 dots", equation: "0 of 7") }
    func testFillToAsksHowManyMoreMakeTheTotal() { expect("parts5", 1, prompt: "How many more make 5?", equation: "1 + ? = 5") }
    func testCompareNamesWhatToLookAtAndAsksBetweenTheTwoCounts() { expect("compare", 2, prompt: "Which group has fewer dots?", equation: "3 or 8?") }
    func testMakeTenIsJustAQuestionAndNotALesson() { expect("add20", 9, prompt: "How many altogether?", equation: "8 + 5 = ?") }
    func testPlaceValueNamesTheNumberInTheQuestion() { expect("place1", 9, prompt: "How many ones are in 67?", equation: "67") }

    func testTheQuestionIsDominantAndTheAnswerCanBeWorkedOutFromWhatIsOnScreen() {
        firstItem(skill: "sub20", seed: 4)
        XCTAssertEqual(app.staticTexts["prompt"].label, "How many are left?")
        XCTAssertEqual(ProblemReader.answer(app), 13, app.staticTexts["equation"].label)   // 15 - 2
        XCTAssertGreaterThan(app.staticTexts["prompt"].frame.width, 200, "wide, not a small caption")
    }
}
