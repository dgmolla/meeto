import XCTest

/// "Let's see where you are": a new kid is placed before any lesson, with no hints and no red marks.
final class PlacementUITests: XCTestCase {
    var app: XCUIApplication!

    func launchWithNewKid() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-noprofiles"]
        app.launch()
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.buttons["addKid"].waitForExistence(timeout: 5))
        app.buttons["addKid"].tap()
        let field = app.textFields["nicknameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap(); field.typeText("Leo")
        app.buttons["saveProfile"].tap()
        XCTAssertTrue(app.buttons["remove-Leo"].waitForExistence(timeout: 3))
        app.buttons["manageDone"].tap()
    }

    /// The correct answer for the item on screen, read as a kid would (same reading as the session tests).
    func correctAnswer() -> Int? {
        let text = app.staticTexts["equation"].label
        let numbers = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        let prompt = app.staticTexts["prompt"].label
        if text.contains("?"), text.contains("+"), numbers.count == 2, text.firstIndex(of: "?")! > text.firstIndex(of: "=")! { return numbers[0] + numbers[1] }
        if text.contains("?"), text.contains("+"), numbers.count == 2 { return numbers[1] - numbers[0] }
        if text.contains("\u{2212}"), numbers.count == 2 { return numbers[0] - numbers[1] }
        if numbers.count == 2 { return prompt.contains("more") ? max(numbers[0], numbers[1]) : min(numbers[0], numbers[1]) }
        if numbers.count == 1 {
            switch prompt {
            case "How many hundreds?": return numbers[0] / 100
            case "How many tens?": return numbers[0] / 10 % 10
            case "How many ones?": return numbers[0] % 10
            default: return numbers[0]
            }
        }
        return nil
    }

    func answerItem(correct: Bool) {
        guard let answer = correctAnswer() else { return XCTFail("no problem on screen") }
        if app.buttons["checkTapped"].exists {
            if correct { for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() } }
            app.buttons["checkTapped"].tap()
            return
        }
        for index in 0..<4 {
            let tile = app.buttons["choice-\(index)"]
            if tile.exists, (tile.label == "\(answer)") == correct { tile.tap(); return }
        }
        XCTFail("no choice found")
    }

    func assertNoSchoolWords(_ context: String) {
        for word in ["test", "exam", "score", "grade", "quiz"] {
            for label in app.staticTexts.allElementsBoundByIndex.map(\.label) {
                XCTAssertFalse(label.lowercased().contains(word), "\"\(label)\" on \(context)")
            }
        }
    }

    func runPlacement(correct: Bool) {
        app.buttons["homePlacement"].tap()
        XCTAssertTrue(app.staticTexts["placementTitle"].waitForExistence(timeout: 5))
        assertNoSchoolWords("the placement start screen")
        app.buttons["placementStart"].tap()
        var guardCount = 0
        while !app.staticTexts["placementDoneTitle"].exists && guardCount < 30 {
            guardCount += 1
            if app.staticTexts["equation"].waitForExistence(timeout: 2) {
                XCTAssertFalse(app.buttons["hintButton"].exists, "no hints in placement")
                XCTAssertFalse(app.otherElements["tutorSheet"].exists, "no teaching in placement")
                if guardCount == 1 { assertNoSchoolWords("a placement item") }
                answerItem(correct: correct)
            }
        }
        XCTAssertTrue(app.staticTexts["placementDoneTitle"].waitForExistence(timeout: 5))
        assertNoSchoolWords("the placement done screen")
    }

    func testANewKidIsPlacedThenStartsTheirFirstDay() {
        launchWithNewKid()
        XCTAssertFalse(app.buttons["homeStart"].exists)
        runPlacement(correct: true)
        app.buttons["placementDone"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5), "after placement there is a first day")
        XCTAssertFalse(app.buttons["homePlacement"].exists, "placement runs once")
        app.buttons["homeMeadow"].tap()
        XCTAssertTrue(app.staticTexts["meadowTitle"].waitForExistence(timeout: 5))
        // A kid who got everything right did the harder skills alone; the ones below them are likely known, not passed.
        let values = ["count20", "parts5", "make10", "compare", "add10", "sub10", "add20"].map { app.buttons["flower-\($0)"].firstMatch.value as? String ?? "" }
        XCTAssertTrue(values.contains("passedAlone"), "something was done alone during placement: \(values)")
        XCTAssertTrue(values.contains("inferred"), "skills below a done-alone skill are likely known, not passed: \(values)")
        XCTAssertTrue(["passedAlone", "inferred"].contains(values[0]), "the first skill is at least likely known")
    }

    func testAKidWhoMissesEverythingStillFinishesGentlyAndStartsAtTheBeginning() {
        launchWithNewKid()
        runPlacement(correct: false)
        app.buttons["placementDone"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        app.buttons["homeMeadow"].tap()
        XCTAssertTrue(app.staticTexts["meadowTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["flower-count20"].firstMatch.value as? String, "current", "the floor is the first skill")
        let passed: Set<String> = ["passedAlone", "mastered", "inReview"]
        for id in ["parts5", "make10", "compare", "add10"] {
            XCTAssertFalse(passed.contains(app.buttons["flower-\(id)"].firstMatch.value as? String ?? ""), id)
        }
    }

    func testTheGrownUpSummaryExplainsTheStart() {
        launchWithNewKid()
        runPlacement(correct: false)
        app.buttons["placementDone"].tap()
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.buttons["open-Leo"].waitForExistence(timeout: 5))
        app.buttons["open-Leo"].tap()
        XCTAssertTrue(app.buttons["summary-Leo"].waitForExistence(timeout: 5))
        app.buttons["summary-Leo"].tap()
        XCTAssertTrue(app.staticTexts["summaryTitle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["summaryStart"].exists || app.staticTexts["summaryStart"].exists)
        XCTAssertTrue(app.staticTexts["summaryBelowAge"].exists || app.otherElements["summaryBelowAge"].exists, "the below-age-guess explanation")
        XCTAssertTrue(app.staticTexts["summaryNotChecked"].exists || app.otherElements["summaryNotChecked"].exists, "unverified skills are listed, not counted as known")
    }

    /// Review screenshots. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCapturePlacementScreensForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        launchWithNewKid()
        shot("pl1-home-new-kid")
        app.buttons["homePlacement"].tap()
        XCTAssertTrue(app.staticTexts["placementTitle"].waitForExistence(timeout: 5)); shot("pl2-intro")
        app.buttons["placementStart"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5)); shot("pl3-item")
        var count = 0
        while !app.staticTexts["placementDoneTitle"].exists && count < 30 {
            count += 1
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerItem(correct: count % 3 != 0) }
        }
        XCTAssertTrue(app.staticTexts["placementDoneTitle"].waitForExistence(timeout: 5)); shot("pl4-done")
        app.buttons["placementDone"].tap()
        app.buttons["homeMeadow"].tap()
        XCTAssertTrue(app.staticTexts["meadowTitle"].waitForExistence(timeout: 5)); shot("pl5-meadow")
        app.terminate(); app.launch()
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
    }
}
