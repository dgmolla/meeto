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
        ProblemReader.answer(app)
    }

    func answerCorrectly(waitHold: Bool = true) {
        guard let answer = correctAnswer() else { return XCTFail("no equation on screen") }
        if app.buttons["checkTapped"].exists {
            for slot in 0..<answer { fill(app.otherElements["slot-\(slot)"].firstMatch) }
            press(app.buttons["checkTapped"])
        } else {
            let tile = app.buttons["\(answer)"]
            XCTAssertTrue(tile.waitForExistence(timeout: 3), "choice \(answer)")
            press(tile)
        }
        if waitHold { CueHold.waitOut(app) }
    }

    /// Taps a dot of a tap question until it reads filled, at most three times. On a GitHub iPhone SE runner one of eleven taps
    /// on the dots filled nothing, though XCTest sent it like the others, so the count came out one short and the session took
    /// the wrong path. A dot is tapped again only after it has read empty for 5 s, so a tap the app took is never undone, and a
    /// dot already filled by an earlier try is left as it is.
    func fill(_ dot: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<3 {
            if dot.label == "Filled" { return }
            press(dot, file: file, line: line)
            if dot.wait(for: \.label, toEqual: "Filled", timeout: 5) { return }
        }
        XCTFail("three taps left \(dot.identifier) empty", file: file, line: line)
    }

    /// Presses an answer the way a finger does. While the talk-through is open the problem scrolls above it and its answers
    /// are one scroll away, so a covered answer is first dragged above the sheet and then touched at its center. On iOS 17.5
    /// `tap()` on a tile with only its top edge above the sheet touched the sheet instead and pressed nothing, though
    /// `isHittable` read true; on iOS 26.5 the same `tap()` pressed it.
    func press(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let sheet = app.otherElements["tutorSheet"]
        guard sheet.exists else { return element.tap() }
        TapTarget.scrollOnScreen(element, coveredBy: sheet, in: app, file: file, line: line)
        let frame = element.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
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

    /// Answers correctly through warm-up and the teach step until practice begins, or fails the calling test.
    /// A reset session gets there in three steps (a warm-up answer, the worked example played to its end, the teach
    /// step's Done), and a step can find a screen mid-change, so the limit leaves ample room. On iOS 17.5 Apple's test
    /// automation library can crash the app, and a stopped app answers every query with nothing, so each step first
    /// checks that the app is still running.
    func reachPractice(file: StaticString = #filePath, line: UInt = #line) {
        let limit = 20
        for step in 0...limit {
            guard app.state == .runningForeground else {
                let what = app.state == .notRunning ? "stopped running" : "left the foreground"
                return XCTFail("Meadow \(what) after \(step) steps from Start, before practice began", file: file, line: line)
            }
            if app.buttons["hintButton"].exists && !app.staticTexts["From yesterday"].exists { return }
            if step == limit { break }
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].exists { answerCorrectly() } else { _ = app.staticTexts["equation"].waitForExistence(timeout: 2) }
        }
        XCTFail("practice did not begin within \(limit) steps of Start: no Help button showed past the From yesterday warm-up", file: file, line: line)
    }

    // MARK: Success cue (MDW-297 right-answer)

    func relaunch(extra: [String]) {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + extra
        app.launch()
    }

    /// How many cues the debug marker `cuePlayed` counts so far (its label is the kind and the count, "right 3"); 0 before the first.
    func cueCount() -> Int { CueHold.cues(app).count }

    func waitUntil(_ what: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line, _ condition: @escaping () -> Bool) {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: timeout), .completed, what, file: file, line: line)
    }

    func testARightAnswerPlaysTheCueHoldsTheCardThenTheNextCardArrives() {
        relaunch(extra: ["-uitest-hold", "4"])
        startSession()
        reachPractice()
        let cues = cueCount(), before = progress(), equation = app.staticTexts["equation"].label
        guard let answer = correctAnswer() else { return XCTFail("no equation on screen") }
        let main = app.buttons["checkTapped"].exists ? app.buttons["checkTapped"] : app.buttons["\(answer)"]
        answerCorrectly(waitHold: false)
        XCTAssertTrue(app.otherElements["cueHeld"].waitForExistence(timeout: 1), "the right answer is held while its cue plays")
        XCTAssertEqual(cueCount(), cues + 1, "the cue starts at once")
        XCTAssertEqual(app.otherElements["cuePlayed"].label, "right \(cues + 1)", "a last answer plays the full cue, not the step note")
        XCTAssertEqual(app.staticTexts["equation"].label, equation, "the answered card is still on screen")
        main.tap()
        XCTAssertEqual(cueCount(), cues + 1, "a second tap in the hold is ignored")
        XCTAssertFalse(app.otherElements["tutorSheet"].exists, "a second tap in the hold grades nothing against the next card")
        XCTAssertEqual(app.staticTexts["equation"].label, equation, "the held card does not move on at the second tap")
        CueHold.waitOut(app)
        waitUntil("the next card arrives after the hold") { self.progress() != before }
        XCTAssertFalse(app.otherElements["tutorSheet"].exists, "the next card opens clean")
        XCTAssertEqual(cueCount(), cues + 1, "still one cue after the hold")
        XCTAssertNotEqual(app.staticTexts["equation"].label, equation, "the next question")
    }

    /// The cue file loads from the app bundle and its player starts: every other UI test keeps the audio off.
    func testTheCueStartsFromTheAppBundle() {
        relaunch(extra: ["-uitest-cueaudio"])
        startSession()
        reachPractice()
        let sounded = { Int(self.app.otherElements["cueSounded"].exists ? self.app.otherElements["cueSounded"].label : "0") ?? 0 }
        let before = sounded()
        answerCorrectly()
        waitUntil("the audio player started the cue") { sounded() == before + 1 }
    }

    /// The "Show me you can do it" check chimes for a right answer and is silent for a wrong one.
    func testTheCheckChimesForARightAnswerAndNotAWrongOne() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["Show me you can do it"].exists && guardCount < 40 {
            guard app.state == .runningForeground else { return XCTFail("Meadow stopped running after \(guardCount) steps from Start, before the check") }
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        XCTAssertTrue(app.staticTexts["Show me you can do it"].exists, "reached the check")
        let cues = cueCount()
        answerWrong()
        XCTAssertEqual(cueCount(), cues, "a wrong answer in the check is silent")
        answerCorrectly()
        XCTAssertEqual(cueCount(), cues + 1, "a right answer in the check chimes")
    }

    /// A right count answer ("That's all") chimes and is held like a tile.
    func testARightCountAnswerPlaysTheCueAndIsHeld() {
        relaunch(extra: ["-uitest-skill", "count20", "-uitest-nosteps", "-uitest-hold", "4"])
        startSession()
        var guardCount = 0
        while !app.buttons["checkTapped"].exists && guardCount < 30 {
            guard app.state == .runningForeground else { return XCTFail("Meadow stopped running after \(guardCount) steps from Start, before a count question") }
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            _ = app.buttons["checkTapped"].waitForExistence(timeout: 1)
        }
        XCTAssertTrue(app.buttons["checkTapped"].exists, "reached a count question")
        let cues = cueCount()
        answerCorrectly(waitHold: false)
        XCTAssertTrue(app.otherElements["cueHeld"].waitForExistence(timeout: 1), "the count answer is held")
        XCTAssertEqual(cueCount(), cues + 1)
        CueHold.waitOut(app)
    }

    func testAWrongAnswerPlaysNoCue() {
        startSession()
        reachPractice()
        let cues = cueCount()
        answerWrong()
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3), "Bee answers the slip")
        XCTAssertEqual(cueCount(), cues, "a wrong answer is silent")
    }

    func testSoundsOffPlaysNoCueButTheNextCardStillArrives() {
        relaunch(extra: ["-meadow.soundsOn", "NO"])
        startSession()
        reachPractice()
        let before = progress()
        answerCorrectly()
        waitUntil("the next card arrives") { self.progress() != before }
        XCTAssertEqual(cueCount(), 0, "Sounds off plays no cue, not even through warm-up and the teach step")
    }

    // MARK: Flows

    func testCorrectPathSessionReachesDone() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["parentSentence"].exists, "nothing for the grown-up on the kid's close screen")
        XCTAssertFalse(app.staticTexts.allElementsBoundByIndex.contains { $0.label.lowercased().contains("grown-up") }, "no grown-up copy on the kid's close")
        XCTAssertTrue(app.staticTexts["streakLabel"].label.contains("1 day"))
        // The one-sentence summary lives under Grown-ups.
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["homeGrownUps"].waitForExistence(timeout: 5))
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.buttons["open-Maya"].waitForExistence(timeout: 5)); app.buttons["open-Maya"].tap()
        let sentence = app.staticTexts["lastSessionSentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 5))
        XCTAssertTrue(sentence.label.contains("passed Parts of 5"), sentence.label)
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
        WalkWait.forTheEnd(app)
        XCTAssertTrue(app.buttons["walkStep-2"].exists, "at least three distinct steps")
        XCTAssertEqual(app.buttons["tutorReply-0"].label, "Try again")
        app.buttons["tutorReply-0"].tap()
        XCTAssertFalse(app.otherElements["tutorSheet"].exists, "back to retrying the same item")
        XCTAssertFalse(app.staticTexts["walkCaption"].exists, "the walkthrough is gone")
        XCTAssertEqual(app.staticTexts["equation"].label, equation, "retry the same item")
        let before = progress()
        answerCorrectly()
        XCTAssertNotEqual(progress(), before, "progress moves when the kid fixes it")
    }

    /// Replay on the talk-through is a full 44 pt target (AGENTS.md). Its press only speaks, which a UI test cannot hear,
    /// so the reported frame is what this checks.
    func testReplayOnTheTalkThroughIsAFullSizeTarget() {
        startSession()
        reachPractice()
        app.buttons["hintButton"].tap()
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3))
        TapTarget.assertFullFrame(app.buttons["tutorReplay"], in: app, picture: "talk-through")
    }

    // MARK: The talk-through fits the screen, an iPhone SE included

    /// Where the top bar and the problem's title sit before the talk-through opens.
    struct TopOfScreen { var hint: CGRect; var title: CGRect }
    func topOfScreen() -> TopOfScreen { TopOfScreen(hint: app.buttons["hintButton"].frame, title: app.staticTexts["prompt"].frame) }

    /// Within half a point: frames read on a 3x screen land on thirds of a point.
    func isInside(_ inner: CGRect, _ outer: CGRect) -> Bool {
        inner.minX >= outer.minX - 0.5 && inner.maxX <= outer.maxX + 0.5 && inner.minY >= outer.minY - 0.5 && inner.maxY <= outer.maxY + 0.5
    }

    /// The talk-through as a kid on a small phone meets it: the whole sheet, Replay and both replies inside the screen
    /// and pressable, and the problem's title and the top bar below the status bar, where they were before it opened.
    func assertTalkThroughOnScreen(sameTopAs before: TopOfScreen, picture: String, file: StaticString = #filePath, line: UInt = #line) {
        let sheet = app.otherElements["tutorSheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 3), "the talk-through is open", file: file, line: line)
        TapTarget.save(app, picture)
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(isInside(sheet.frame, screen), "the whole sheet \(sheet.frame) is inside the screen \(screen)", file: file, line: line)
        for id in ["tutorReplay", "tutorReply-0", "tutorReply-1"] {
            let button = app.buttons[id]
            XCTAssertTrue(button.exists, id, file: file, line: line)
            XCTAssertTrue(isInside(button.frame, sheet.frame), "\(id) \(button.frame) is inside the sheet \(sheet.frame)", file: file, line: line)
            XCTAssertTrue(button.isHittable, "\(id) can be pressed", file: file, line: line)
        }
        // The label keeps the whole question even when the screen cuts it off, so the drawn words are read instead.
        let question = app.staticTexts["tutorText"]
        func words(_ text: String) -> [String] { text.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty } }
        let drawn = ScreenText.lines(in: question, of: app).joined(separator: " ")
        XCTAssertFalse(drawn.contains("…") || drawn.contains("..."), "the question is not cut off: \(drawn)", file: file, line: line)
        XCTAssertTrue(words(drawn).contains(words(question.label).last ?? ""), "the question's last word is drawn: \(drawn)", file: file, line: line)
        // SpringBoard draws the status bar; the app's own elements do not report it.
        let statusBar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        XCTAssertTrue(statusBar.exists, "the status bar can be read", file: file, line: line)
        let now = topOfScreen()
        XCTAssertGreaterThanOrEqual(now.title.minY, statusBar.frame.maxY, "the problem's title is clear of the status bar", file: file, line: line)
        XCTAssertGreaterThanOrEqual(now.hint.minY, statusBar.frame.maxY, "the hint button is clear of the status bar", file: file, line: line)
        XCTAssertEqual(now.title.minY, before.title.minY, accuracy: 0.5, "the title stays where it was before the talk-through", file: file, line: line)
        XCTAssertEqual(now.hint.minY, before.hint.minY, accuracy: 0.5, "the hint button stays where it was before the talk-through", file: file, line: line)
    }

    /// A reported defect: on an iPhone SE the talk-through from the hint pushed the title under the status bar and both
    /// replies below the screen. The answers stay reachable while it is open: a right answer closes it and moves progress.
    func testTalkThroughFromTheHintFitsOnTheScreen() {
        startSession()
        reachPractice()
        let before = topOfScreen()
        app.buttons["hintButton"].tap()
        assertTalkThroughOnScreen(sameTopAs: before, picture: "talk-through-hint")
        let progressBefore = progress()
        answerCorrectly()
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForNonExistence(timeout: 3), "a right answer closes the talk-through")
        XCTAssertNotEqual(progress(), progressBefore, "progress moves")
    }

    /// The same wrong choice tapped again, after looking, gets a new line each time, and a third tap opens the worked example.
    /// What the lines say is owned by the slip line tests. The waits keep each tap past the look-first window.
    func testTheSameWrongChoiceTappedAgainGetsANewLineThenTheWorkedExample() {
        startSession()
        reachPractice()
        guard let answer = correctAnswer() else { return XCTFail("no equation on screen") }
        guard let tile = (0..<4).map({ app.buttons["choice-\($0)"] }).first(where: { $0.exists && $0.label != "\(answer)" }) else { return XCTFail("no wrong choice found") }
        let label = tile.label
        var lines: [String] = []
        for tap in 1...2 {
            Thread.sleep(forTimeInterval: 1.5)
            app.buttons[label].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["tutorText"].waitForExistence(timeout: 3), "tap \(tap) brings Bee's line")
            lines.append(app.staticTexts["tutorText"].label)
            TapTarget.save(app, "slip-line-\(tap)")
        }
        XCTAssertNotEqual(lines[0], lines[1], "tapping the same choice again brings a new line")
        for line in lines { XCTAssertFalse(statesNumber(line, answer), "a line never states the answer: \(line)") }
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons[label].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 3), "a third tap of the same slip opens the worked example")
        TapTarget.save(app, "slip-line-3-worked-example")
    }

    /// The same reported defect after a wrong answer, where on an iPhone SE the worked example's Next button was below
    /// the screen too: every question and every step keeps its buttons on the screen, down to Try again.
    func testTalkThroughAfterAWrongAnswerFitsOnTheScreenThroughTheWorkedExample() {
        startSession()
        reachPractice()
        let before = topOfScreen()
        let equation = app.staticTexts["equation"].label
        answerWrong()
        var questions = 0
        while !app.staticTexts["walkCaption"].exists && questions < 6 {
            questions += 1
            assertTalkThroughOnScreen(sameTopAs: before, picture: "talk-through-wrong-\(questions)")
            app.buttons["tutorReply-0"].tap()
        }
        XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 3), "the replies lead to the worked example")
        TapTarget.save(app, "worked-example")
        let screen = app.windows.firstMatch.frame
        let play = app.buttons["walkPause"]
        XCTAssertTrue(isInside(play.frame, screen) && play.isHittable, "Play \(play.frame) is on the screen \(screen)")
        WalkWait.forTheEnd(app)
        let tryAgain = app.buttons["tutorReply-0"]
        XCTAssertEqual(tryAgain.label, "Try again")
        XCTAssertTrue(isInside(tryAgain.frame, screen) && tryAgain.isHittable, "Try again \(tryAgain.frame) is on the screen \(screen)")
        tryAgain.tap()
        XCTAssertEqual(app.staticTexts["equation"].label, equation, "back to the same problem")
    }

    func testDoItAloneHasNoHintButton() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["Show me you can do it"].exists && guardCount < 40 {
            guard app.state == .runningForeground else { return XCTFail("Meadow stopped running after \(guardCount) steps from Start, before the check") }
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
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
        /// A new question blur-fades in; a picture of it taken at once shows it mid-blur.
        func shotSettled(_ name: String) { Thread.sleep(forTimeInterval: 1); shot(name) }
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
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 3)); shotSettled("03-warmup")
        answerCorrectly()
        XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 3)); shot("04-teach")
        WalkWait.forTheEnd(app)
        XCTAssertTrue(app.buttons["teachDone"].waitForExistence(timeout: 3))
        app.buttons["teachDone"].tap()
        XCTAssertTrue(app.buttons["hintButton"].waitForExistence(timeout: 3)); shotSettled("05-practice")
        answerWrong()
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3)); shot("06-talk-through")
        app.buttons["tutorReply-0"].tap(); app.buttons["tutorReply-0"].tap()
        XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 3)); Thread.sleep(forTimeInterval: 1)   // the walkthrough fades in; a picture taken mid-fade shows the item through it
        shot("07-worked-example")
        WalkWait.forTheEnd(app)
        app.buttons["tutorReply-0"].tap()
        var count = 0
        while !app.staticTexts["Show me you can do it"].exists && count < 20 { count += 1; answerCorrectly() }
        shotSettled("08-do-it-alone")
        while !app.staticTexts["doneTitle"].exists && count < 40 { count += 1; answerCorrectly() }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 3)); shot("09-close")
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 3)); shot("10-meadow")
    }

    /// Writes bursts of frames through each motion of the session, to see them in motion, in this order: the question
    /// arriving, a wrong answer, a correct answer, two speaker taps, a Help tap and the Done screen. Skipped unless MEADOW_SCREENSHOT_DIR is set; MEADOW_FRAME_PREFIX names the run.
    func testCaptureMotionForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        let prefix = ProcessInfo.processInfo.environment["MEADOW_FRAME_PREFIX"] ?? "motion"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func burst(_ name: String, frames: Int = 6) {
            for i in 0..<frames {
                let png = app.screenshot().pngRepresentation
                try? png.write(to: URL(fileURLWithPath: "\(dir)/\(prefix)-\(name)-\(i).png"))
            }
        }
        startSession()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 3))
        answerCorrectly()
        WalkWait.forTheEnd(app)
        if app.buttons["teachDone"].waitForExistence(timeout: 2) { app.buttons["teachDone"].tap() }
        XCTAssertTrue(app.buttons["hintButton"].waitForExistence(timeout: 3))
        burst("question-arrives", frames: 4)
        answerWrong()
        burst("first-wrong")
        // The kid may answer with the sheet open; the correct answer fills a bud and the next question arrives.
        answerCorrectly()
        burst("correct-answer")
        XCTAssertTrue(app.buttons["speakButton"].firstMatch.waitForExistence(timeout: 3))
        app.buttons["speakButton"].firstMatch.tap()
        burst("speaker-tap-1", frames: 4)
        app.buttons["speakButton"].firstMatch.tap()
        burst("speaker-tap-2", frames: 4)
        if app.buttons["hintButton"].waitForExistence(timeout: 2) {
            app.buttons["hintButton"].tap()
            burst("help-tap")
        }
        var count = 0
        while !app.staticTexts["doneTitle"].exists && count < 40 { count += 1; answerCorrectly() }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        burst("done", frames: 8)
    }

    /// Paces the talk-through sheet's rungs for a screen recording: a wrong answer, the next hint rung replacing the
    /// sheet's turn, then the worked example. Skipped unless MEADOW_EVENT_LOG is set; writes beside it with ".rungs".
    func testRecordHintRungsForReview() throws {
        guard let base = ProcessInfo.processInfo.environment["MEADOW_EVENT_LOG"] else { throw XCTSkip("no event log") }
        let log = base + ".rungs"
        app.terminate()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
        app.launch()
        try? "".write(toFile: log, atomically: true, encoding: .utf8)
        func mark(_ name: String) {
            guard let h = FileHandle(forWritingAtPath: log) else { return }
            h.seekToEndOfFile(); h.write("\(Date().timeIntervalSince1970) \(name)\n".data(using: .utf8)!); try? h.close()
        }
        startSession()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 3))
        answerCorrectly()
        XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 3))
        WalkWait.forTheEnd(app)
        XCTAssertTrue(app.buttons["teachDone"].waitForExistence(timeout: 3))
        app.buttons["teachDone"].tap()
        XCTAssertTrue(app.buttons["hintButton"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1.5)
        mark("wrong"); answerWrong(); Thread.sleep(forTimeInterval: 2.5)
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3))
        mark("rung-2"); app.buttons["tutorReply-0"].tap(); Thread.sleep(forTimeInterval: 2.5)
        mark("worked-example"); app.buttons["tutorReply-0"].tap(); Thread.sleep(forTimeInterval: 2.5)
        mark("end")
    }

    /// Paces one session through every motion at real speed, writing a wall-clock line to MEADOW_EVENT_LOG at each
    /// step so a screen recording of the run can be cut at them: a held button press, a first wrong answer, a correct
    /// answer, two speaker taps, a Help tap, a Done screen where the streak rises, then a second session the same day.
    /// Skipped unless MEADOW_EVENT_LOG is set (pass it as TEST_RUNNER_MEADOW_EVENT_LOG).
    func testRecordMotionForReview() throws {
        guard let log = ProcessInfo.processInfo.environment["MEADOW_EVENT_LOG"] else { throw XCTSkip("no event log") }
        app.terminate()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-streak"]
        app.launch()
        try? "".write(toFile: log, atomically: true, encoding: .utf8)
        func mark(_ name: String) {
            guard let h = FileHandle(forWritingAtPath: log) else { return }
            h.seekToEndOfFile(); h.write("\(Date().timeIntervalSince1970) \(name)\n".data(using: .utf8)!); try? h.close()
        }
        func finishSession() {
            var count = 0
            while !app.staticTexts["doneTitle"].exists && count < 60 {
                count += 1
                if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
                if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
                if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
            }
        }
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        mark("press-start"); app.buttons["startButton"].press(forDuration: 1.5)
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 3))
        answerCorrectly()
        WalkWait.forTheEnd(app)
        if app.buttons["teachDone"].waitForExistence(timeout: 2) { app.buttons["teachDone"].tap() }
        XCTAssertTrue(app.buttons["hintButton"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1.5)
        mark("first-wrong"); answerWrong(); Thread.sleep(forTimeInterval: 2.5)
        mark("correct"); answerCorrectly(); Thread.sleep(forTimeInterval: 2.5)
        mark("speaker-1"); app.buttons["speakButton"].firstMatch.tap(); Thread.sleep(forTimeInterval: 2)
        mark("speaker-2"); app.buttons["speakButton"].firstMatch.tap(); Thread.sleep(forTimeInterval: 2)
        if app.buttons["hintButton"].exists { mark("help"); app.buttons["hintButton"].tap(); Thread.sleep(forTimeInterval: 2.5) }
        finishSession()
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        mark("done-1"); Thread.sleep(forTimeInterval: 3.5)
        app.buttons["meadowButton"].tap()
        startSession()
        finishSession()
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        mark("done-2"); Thread.sleep(forTimeInterval: 3.5)
        mark("end")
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

    /// The meadow's soft pop goes to the flowers that grew in the lesson just finished, and to no other.
    func testMeadowPopsOnlyTheFlowersThatGrewInTheLesson() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["popped-parts5"].waitForExistence(timeout: 3), "the skill passed today pops")
        XCTAssertTrue(app.otherElements["popped-make10"].exists, "the skill that just became today's pops as a new bud")
        XCTAssertTrue(app.otherElements["popped-count20"].exists, "the warm-up skill recalled with no help earns its bee")
        XCTAssertFalse(app.otherElements["popped-add3"].exists, "a flower the lesson did not touch stays still")
    }

    /// Picking another kid on the meadow that just popped pops nothing, for that kid or when coming back.
    func testSwitchingKidsAfterALessonPopsNoFlower() {
        app.terminate()
        app.launchArguments += ["-uitest-kids"]
        app.launch()
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.otherElements["popped-parts5"].waitForExistence(timeout: 5), "the lesson's flower pops on the meadow it returns to")
        let pops = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'popped-'"))
        for name in ["Leo", "Maya"] {
            app.buttons["profile-\(name)"].tap()
            XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertEqual(pops.count, 0, "switching to \(name) pops no flower")
        }
    }

    /// After finishing, the meadow shows the skill that was passed, and it is not a menu.
    func testMeadowAfterDoneShowsPassedSkillAndIsNotAMenu() {
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) { answerCorrectly() }
        }
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["flower-parts5"].firstMatch.value as? String, "passedAlone")
        XCTAssertEqual(app.buttons["flower-make10"].firstMatch.value as? String, "current")
        app.buttons["flower-make10"].firstMatch.tap()
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.exists, "tapping a flower does not start a lesson")
        XCTAssertTrue(app.buttons["homeStart"].exists, "the home is the meadow, with Let's go at the bottom")
        XCTAssertFalse(app.buttons["startButton"].exists, "tapping a flower never starts a lesson")
    }

    /// The daily plan: a due skill comes back as warm-up, and a clean recall makes it mastered.
    func testColdRecallMastersTheSkill() {
        startSession()
        XCTAssertTrue(app.staticTexts["From yesterday"].waitForExistence(timeout: 5), "a passed skill with no review date is due")
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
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
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-skill", skill, "-uitest-nosteps"]
        app.launch()
        startSession()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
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
            app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-skill", skill, "-uitest-nosteps"]
            app.launch()
            startSession()
            var guardCount = 0
            while !(app.buttons["hintButton"].exists && app.buttons["choice-0"].exists && !app.staticTexts["From yesterday"].exists) && guardCount < 20 { guardCount += 1; if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists { WalkWait.forTheEnd(app) } else if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap() } else if app.staticTexts["equation"].exists { answerCorrectly() } }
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
