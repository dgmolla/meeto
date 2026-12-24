import XCTest

/// "Let's see where you are": a new kid is placed before any lesson, with no hints and no red marks.
final class PlacementUITests: XCTestCase {
    var app: XCUIApplication!

    func launchWithNewKid(_ extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-noprofiles"] + extra
        app.launch()
        FirstRun.addFirstKid(app, name: "Leo")
    }

    /// The correct answer for the item on screen, read as a kid would (same reading as the session tests).
    func correctAnswer() -> Int? {
        ProblemReader.answer(app)
    }

    func answerItem(correct: Bool) {
        guard let answer = correctAnswer() else { return XCTFail("no problem on screen") }
        if app.buttons["checkTapped"].exists {
            if correct { for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() } }
            app.buttons["checkTapped"].tap()
            CueHold.waitOut(app)
            return
        }
        for index in 0..<4 {
            let tile = app.buttons["choice-\(index)"]
            if tile.exists, (tile.label == "\(answer)") == correct { tile.tap(); CueHold.waitOut(app); return }
        }
        XCTFail("no choice found")
    }

    /// Placement shares the session's problem card and 92 pt answer tiles: at the largest text size the tiles keep their height,
    /// the last one is reachable, and the next question opens at its top whether the page scrolls (a small phone) or fits.
    func testAnswerTilesKeepTheirHeightAndTheNextQuestionOpensAtItsTopAtTheLargestTextSize() {
        launchWithNewKid(GateLayoutUITests.largestTextSize)
        XCTAssertTrue(app.buttons["placementStart"].waitForExistence(timeout: 5))
        app.buttons["placementStart"].tap()
        var count = 0
        while !app.buttons["choice-3"].exists && count < 30 {
            count += 1
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerItem(correct: true) }
        }
        XCTAssertTrue(app.buttons["choice-3"].waitForExistence(timeout: 3), "reached an item with four answers")
        TapTarget.save(app, "placement-item-largest-text")
        for index in 0..<4 { XCTAssertGreaterThanOrEqual(app.buttons["choice-\(index)"].frame.height, 88, "answer \(index) is not squeezed") }
        let equation = app.staticTexts["equation"]
        let before = equation.label
        // A page that overflows is scrolled to its end first, so the next question can only open at its top if the page resets.
        TapTarget.scrollToEnd(of: "choice-3", topBar: "seedBar", in: app)
        TapTarget.assertFullTarget(app.buttons["choice-3"], in: app) { TapTarget.labelChanges(equation, from: before) }
        let statusBar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        let seed = app.descendants(matching: .any)["seedBar"]
        XCTAssertTrue(seed.waitForExistence(timeout: 3), "the next question shows the seed bar")
        XCTAssertGreaterThanOrEqual(seed.frame.minY, statusBar.frame.maxY, "the next question opens at its top, below the clock")
    }

    /// Review recording of placement: marks the moment of each answer in the event log so a screen recording can be cut around it.
    /// Skips unless `MEADOW_EVENT_LOG` is set, and writes beside it so the session recording's log is kept; the simulator's Reduce Motion setting decides which motion the recording shows.
    func testRecordPlacementForReview() throws {
        guard let base = ProcessInfo.processInfo.environment["MEADOW_EVENT_LOG"] else { throw XCTSkip("no event log") }
        let log = base + ".placement"
        launchWithNewKid()
        try? "".write(toFile: log, atomically: true, encoding: .utf8)
        func mark(_ name: String) {
            guard let h = FileHandle(forWritingAtPath: log) else { return }
            h.seekToEndOfFile(); h.write("\(Date().timeIntervalSince1970) \(name)\n".data(using: .utf8)!); try? h.close()
        }
        XCTAssertTrue(app.buttons["placementStart"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        mark("placement-start"); app.buttons["placementStart"].tap()
        for step in 1...4 {
            XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 4))
            Thread.sleep(forTimeInterval: 1.5)
            mark("placement-answer-\(step)"); answerItem(correct: step != 2)
            Thread.sleep(forTimeInterval: 1.5)
        }
        mark("end")
    }

    func assertNoSchoolWords(_ context: String) {
        for word in ["test", "exam", "score", "grade", "quiz"] {
            for label in app.staticTexts.allElementsBoundByIndex.map(\.label) {
                XCTAssertFalse(label.lowercased().contains(word), "\"\(label)\" on \(context)")
            }
        }
    }

    func runPlacement(correct: Bool) {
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
        XCTAssertFalse(app.staticTexts.allElementsBoundByIndex.contains { $0.label.lowercased().contains("grown-up") }, "no grown-up copy on the kid's placement close")
    }

    /// MDW-297: the starting check chimes for a right answer like the lesson does; a wrong one is silent and its tile stays plain.
    func testARightPlacementAnswerPlaysTheCueAndAWrongOneDoesNot() {
        launchWithNewKid()
        XCTAssertTrue(app.buttons["placementStart"].waitForExistence(timeout: 5))
        app.buttons["placementStart"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5))
        answerItem(correct: false)
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5))
        XCTAssertEqual(CueHold.cues(app).count, 0, "a wrong answer is silent")
        answerItem(correct: true)
        XCTAssertEqual(CueHold.cues(app).count, 1, "a right answer plays the cue")
        XCTAssertEqual(CueHold.cues(app).kind, "right")
    }

    func testANewKidIsPlacedThenStartsTheirFirstDay() {
        launchWithNewKid()
        XCTAssertFalse(app.buttons["homeStart"].exists)
        runPlacement(correct: true)
        app.buttons["placementDone"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5), "after placement there is a first day")
        XCTAssertFalse(app.buttons["homePlacement"].exists, "placement runs once")
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.staticTexts["summaryShortOnPurpose"].exists, "why placement is short is explained to the grown-up")
    }

    /// Review screenshots. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCapturePlacementScreensForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        launchWithNewKid()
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
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5)); shot("pl5-meadow")
        app.terminate()
        // Relaunch without -uitest-reset and -uitest-noprofiles: they wipe Leo, and an app with no kids opens on first-run welcome.
        app.launchArguments = ["-uitest-silent", "-uitest-seed", "5"]
        app.launch()
        XCTAssertTrue(app.buttons["homeGrownUps"].waitForExistence(timeout: 5), "the relaunch keeps Leo, so it opens on home")
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.buttons["open-Leo"].waitForExistence(timeout: 5), "Leo is still there for the grown-up after the relaunch")
    }
}
