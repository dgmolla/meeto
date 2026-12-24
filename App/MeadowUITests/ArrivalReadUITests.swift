import XCTest

/// A card reads itself about 0.3 s after it opens;
/// the launch is silent, so the test sees the read by the debug marker `beeReadsOnArrival` (label: the line, value: how many reads so far).
/// With `-uitest-voiceover` standing in for VoiceOver, no card reads itself.
final class ArrivalReadUITests: XCTestCase {
    var app: XCUIApplication!

    private var marker: XCUIElement { app.descendants(matching: .any)["beeReadsOnArrival"] }
    private var reads: Int { Int(marker.value as? String ?? "0") ?? 0 }

    private func launch(_ extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + extra
        app.launch()
    }

    /// Waits for the marker to show `count` reads.
    private func waitForReads(_ count: Int, _ what: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in reads >= count }, object: nil)
        let r = XCTWaiter().wait(for: [done], timeout: timeout)
        XCTAssertEqual(r, .completed, "\(what) reads itself", file: file, line: line)
    }

    private func answerRight() {
        guard let answer = ProblemReader.answer(app) else { return XCTFail("no problem on screen") }
        if app.buttons["checkTapped"].exists {
            for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
            app.buttons["checkTapped"].tap()
        } else {
            app.buttons["\(answer)"].tap()
        }
    }

    func testOpeningCardAndQuestionsReadThemselvesAndAWrongTapDoesNotReadAgain() {
        launch(["-uitest-nosteps"])
        XCTAssertEqual(marker.label, "none", "nothing has read yet on the home screen")
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        waitForReads(1, "the opening card")
        XCTAssertTrue(marker.label.hasPrefix("Let's work on"), "the opening card reads its intro, not \(marker.label)")
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.staticTexts["prompt"].waitForExistence(timeout: 20))
        waitForReads(2, "the first question")
        let first = marker.label
        XCTAssertNotEqual(first, "none")
        guard let answer = ProblemReader.answer(app) else { return XCTFail("no problem on screen") }
        // A wrong answer opens Bee's talk-through over the same question, which must not read the question again over her line.
        if let wrong = (0..<4).map({ app.buttons["choice-\($0)"] }).first(where: { $0.exists && $0.label != "\(answer)" }) { wrong.tap() }
        else if app.buttons["checkTapped"].exists { app.buttons["checkTapped"].tap() }
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 5), "a wrong answer opens the talk-through")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(reads, 2, "a wrong tap on the same question does not read it again")
        // The sheet closing after the worked example puts the same question back on screen.
        app.buttons["tutorReply-0"].tap()
        app.buttons["tutorReply-0"].tap()
        XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 3))
        WalkWait.forTheEnd(app)
        XCTAssertEqual(app.buttons["tutorReply-0"].label, "Try again")
        app.buttons["tutorReply-0"].tap()
        XCTAssertFalse(app.otherElements["tutorSheet"].exists, "back to the same question")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(reads, 2, "the question that comes back after Try again is not read again")
        XCTAssertTrue(app.buttons["speakButton"].exists, "the speaker dot stays as the replay")
    }

    func testPlacementStartQuestionAndDoneReadThemselves() {
        launch(["-uitest-noprofiles"])
        FirstRun.addFirstKid(app, name: "Leo")
        XCTAssertTrue(app.buttons["placementStart"].waitForExistence(timeout: 5))
        waitForReads(1, "the placement start")
        XCTAssertTrue(marker.label.hasPrefix("Let's see where you are"), "the start screen reads its title and line, not \(marker.label)")
        app.buttons["placementStart"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5))
        waitForReads(2, "the first placement question")
        var taps = 0
        while !app.buttons["placementDone"].exists && taps < 40 {
            guard app.state == .runningForeground else { return XCTFail("Meadow stopped running after \(taps) placement questions") }
            taps += 1
            if app.staticTexts["equation"].waitForExistence(timeout: 1) { answerRight(); CueHold.waitOut(app) }
        }
        XCTAssertTrue(app.buttons["placementDone"].waitForExistence(timeout: 5))
        let done = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in marker.label.hasPrefix("Great start") }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 5), .completed, "the done screen reads its title, not \(marker.label)")
    }

    /// The captain asked every card to read itself by default: the card held for a right answer must not read (it is the question just
    /// answered), and the card after it must. A long settle wait lets the tap come before the card's own read starts (reading the answer
    /// off the screen takes seconds), and a long hold lets the quiet be seen until that read would have fired.
    func testTheHeldCardStaysQuietInASession() {
        launch(["-uitest-nosteps", "-uitest-hold", "15", "-uitest-settle", "12"])
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.staticTexts["prompt"].waitForExistence(timeout: 20))
        answerRight()
        XCTAssertTrue(app.otherElements["cueHeld"].waitForExistence(timeout: 2), "the right answer is held")
        let before = reads
        Thread.sleep(forTimeInterval: 12.5)
        XCTAssertEqual(reads, before, "the held card is not read over the chime")
    }

    func testTheHeldPlacementCardStaysQuietAndTheNextOneReadsAfterTheHold() {
        launch(["-uitest-noprofiles", "-uitest-hold", "15", "-uitest-settle", "12"])
        FirstRun.addFirstKid(app, name: "Leo")
        XCTAssertTrue(app.buttons["placementStart"].waitForExistence(timeout: 5))
        app.buttons["placementStart"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5))
        answerRight()
        XCTAssertTrue(app.otherElements["cueHeld"].waitForExistence(timeout: 2), "the right answer is held")
        let before = reads
        Thread.sleep(forTimeInterval: 12.5)
        XCTAssertEqual(reads, before, "the held question is not read over the chime")
        CueHold.waitOut(app)
        waitForReads(before + 1, "the question after the hold", timeout: 20)
    }

    func testNoCardReadsItselfWhileVoiceOverRunsButTheSpeakerDotStays() {
        launch(["-uitest-voiceover", "-uitest-nosteps"])
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(marker.label, "none", "the opening card stays quiet under VoiceOver")
        XCTAssertTrue(app.buttons["speakButton"].exists, "the speaker dot is still there to play")
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.staticTexts["prompt"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(marker.label, "none", "the question stays quiet under VoiceOver")
        XCTAssertGreaterThanOrEqual(app.buttons["speakButton"].frame.height, 44)
    }
}
