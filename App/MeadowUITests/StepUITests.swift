import XCTest

/// Step checks: a bigger problem worked one question at a time with tiles, while the skill is new.
final class StepUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(skill: String = "add2r", seed: String = "5", extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", seed, "-uitest-skill", skill, "-uitest-teach", "-uitest-autostart"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 8), "a new skill opens with the walkthrough")
        WalkWait.forTheEnd(app)
        app.buttons["teachDone"].tap()
        if extra.contains("-uitest-nosteps") {
            XCTAssertTrue(app.staticTexts["prompt"].waitForExistence(timeout: 5), "the first practice problem is one tap")
        } else {
            XCTAssertTrue(app.staticTexts["stepPrompt"].waitForExistence(timeout: 5), "the first practice problem is worked in steps")
        }
    }

    /// Taps tiles in order until the step moves on, the way a child who is not sure would. Returns how many tiles slipped.
    @discardableResult
    func answerStep() -> Int {
        let prompt = app.staticTexts["stepPrompt"]
        let old = prompt.label
        let item = app.staticTexts["equation"].label
        var slipped = 0
        for index in 0..<4 {
            app.buttons["stepChoice-\(index)"].tap()
            let end = Date().addingTimeInterval(2)
            while Date() < end {
                if !prompt.exists || prompt.label != old || app.staticTexts["equation"].label != item { return slipped }
                usleep(100_000)
            }
            XCTAssertTrue(app.otherElements["tutorSheet"].exists, "a tile that did not move on gets Bee's line")
            slipped += 1
        }
        XCTFail("no tile moved the step on")
        return slipped
    }

    /// MDW-297: a step that is not the last plays the softer note, the last step the full cue, and a slipped tile plays nothing.
    func testStepsPlayTheSoftNoteAndTheLastPlaysTheFullCue() {
        launch()
        let buds = app.otherElements["progressBar"]
        let start = buds.value as? String
        var kinds: [String] = []
        while app.staticTexts["stepPrompt"].exists, buds.value as? String == start, kinds.count < 8 {
            let before = CueHold.cues(app).count
            answerStep()
            let after = CueHold.cues(app)
            XCTAssertEqual(after.count, before + 1, "one cue for the right tile; a slipped tile before it was silent")
            kinds.append(after.kind)
        }
        XCTAssertGreaterThanOrEqual(kinds.count, 3)
        XCTAssertEqual(Array(kinds.dropLast()), Array(repeating: "step", count: kinds.count - 1), "every step before the last plays the softer note")
        XCTAssertEqual(kinds.last, "right", "the last step plays the full cue")
    }

    func testAProblemWorkedInStepsFillsOneBudAndTheThirdIsOneTap() {
        launch()
        let buds = app.otherElements["progressBar"]
        let total = ((buds.value as? String) ?? "").components(separatedBy: " of ").last ?? ""
        XCTAssertEqual(buds.value as? String, "0 of \(total)")
        XCTAssertFalse(total.isEmpty)
        XCTAssertEqual(app.staticTexts["stepCount"].label, "Step 1 of 4")
        XCTAssertFalse(app.staticTexts["prompt"].exists, "the question is the step's, not the problem's")
        var seen = 1
        while app.staticTexts["stepPrompt"].exists, buds.value as? String == "0 of \(total)" {
            let before = app.staticTexts["stepCount"].label
            answerStep()
            if app.staticTexts["stepCount"].exists, app.staticTexts["stepCount"].label != before { seen += 1 }
            if seen > 8 { break }
        }
        XCTAssertGreaterThanOrEqual(seen, 3, "ones, tens and the total at least")
        XCTAssertEqual(buds.value as? String, "1 of \(total)", "a problem worked in steps fills one bud")
        XCTAssertTrue(app.staticTexts["stepPrompt"].waitForExistence(timeout: 3), "the second problem is worked in steps too")
        while buds.value as? String == "1 of \(total)" { answerStep() }
        XCTAssertEqual(buds.value as? String, "2 of \(total)")
        XCTAssertTrue(app.staticTexts["prompt"].waitForExistence(timeout: 3), "the third problem is one tap")
        XCTAssertFalse(app.staticTexts["stepPrompt"].exists)
        XCTAssertTrue(app.buttons["choice-0"].exists)
    }

    func testAFinishedStepStaysInTheRecapAndASlippedTileShowsBeesLine() {
        launch()
        XCTAssertFalse(app.staticTexts["stepRecap"].exists, "nothing is done yet")
        // The last tile of each step is the first to be tried, so a slip happens somewhere along the way.
        var sawLine = false
        while app.staticTexts["stepPrompt"].exists {
            for index in (0..<4).reversed() {
                app.buttons["stepChoice-\(index)"].tap()
                if app.otherElements["tutorSheet"].waitForExistence(timeout: 1) {
                    sawLine = true
                    XCTAssertFalse(app.staticTexts["tutorText"].label.isEmpty)
                    XCTAssertTrue(app.staticTexts["stepPrompt"].exists, "the step stays until it is answered")
                    break
                }
            }
            if sawLine { break }
        }
        XCTAssertTrue(sawLine)
        answerStep()
        XCTAssertTrue(app.staticTexts["stepRecap"].waitForExistence(timeout: 3), "the finished step sits above the next question")
    }

    /// Three-digit problems have the most steps and the longest questions: they fit or scroll, and every tile is a full target.
    func testStepsFitAndEveryTileIsAFullTarget() {
        launch(skill: "add3", extra: largestText)
        TapTarget.save(app, "step-first")
        for index in 0..<4 { TapTarget.assertFullFrame(app.buttons["stepChoice-\(index)"], in: app) }
        for index in 0..<4 { XCTAssertFalse(app.buttons["stepChoice-\(index)"].label.isEmpty, "tile \(index) has a VoiceOver label") }
        XCTAssertFalse(app.staticTexts["stepPrompt"].label.isEmpty, "the prompt is read aloud")
        TapTarget.assertFullFrame(app.buttons["speakButton"], in: app)
        TapTarget.assertFullFrame(app.buttons["hintButton"], in: app)
        let statusBar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        XCTAssertGreaterThanOrEqual(app.buttons["hintButton"].frame.minY, statusBar.frame.maxY, "Help stays below the clock")
        var steps = 0
        while app.staticTexts["stepPrompt"].exists && steps < 12 {
            steps += 1
            let tile = app.buttons["stepChoice-0"]
            let prompt = app.staticTexts["stepPrompt"].label
            TapTarget.assertFullTarget(tile, in: app) { CueHold.waitOut(app); return app.otherElements["tutorSheet"].exists || !app.staticTexts["stepPrompt"].exists || app.staticTexts["stepPrompt"].label != prompt || app.otherElements["tutorSheet"].waitForExistence(timeout: 2) }
            if steps == 3 { usleep(800_000); TapTarget.save(app, "step-third") }   // after the step has settled
            if app.otherElements["tutorSheet"].exists { TapTarget.save(app, "step-slip"); answerStep() }
        }
    }

    /// A skill that is not new is one tap; a tap whose slip names a place opens the steps there, Bee's line sits on the sheet with no one-tap chips,
    /// and finishing the steps fills one bud.
    func testAOneTapMissThatNamesAPlaceOpensTheSteps() {
        launch()
        let buds = app.otherElements["progressBar"]
        // Two problems are worked in steps; the third is one tap.
        for _ in 0..<2 {
            let before = buds.value as? String
            while buds.value as? String == before { answerStep() }
            XCTAssertTrue(app.staticTexts["prompt"].waitForExistence(timeout: 3) || app.staticTexts["stepPrompt"].waitForExistence(timeout: 3))
        }
        XCTAssertTrue(app.staticTexts["prompt"].waitForExistence(timeout: 3), "the third problem is one tap")
        XCTAssertFalse(app.staticTexts["stepPrompt"].exists)
        let start = buds.value as? String
        guard let answer = ProblemReader.answer(app) else { return XCTFail("no equation") }
        XCTAssertTrue(app.buttons["choice-0"].waitForExistence(timeout: 5))
        for index in 0..<4 where app.buttons["choice-\(index)"].label != "\(answer)" {
            app.buttons["choice-\(index)"].tap()
            if app.staticTexts["stepPrompt"].waitForExistence(timeout: 3) { break }
            // A slip that names no place talks it through the one-tap way: close that and try the next tile.
            if app.buttons["tutorReply-0"].waitForExistence(timeout: 1) { app.buttons["tutorReply-0"].tap() }
        }
        XCTAssertTrue(app.staticTexts["stepPrompt"].exists, "a tap that names a place opened the steps")
        XCTAssertTrue(app.otherElements["tutorSheet"].exists, "Bee's line for the slip")
        XCTAssertFalse(app.buttons["tutorReply-0"].exists, "no one-tap reply chips on a step")
        XCTAssertEqual(buds.value as? String, start, "a miss fills no bud")
        let item = app.staticTexts["equation"].label
        while app.staticTexts["equation"].label == item, app.staticTexts["stepPrompt"].exists { answerStep() }
        XCTAssertNotEqual(buds.value as? String, start, "the problem finished and filled one bud")
    }

    /// The largest text size when MEADOW_LARGEST_TEXT is set, for a second run of these tests at that size.
    var largestText: [String] {
        ProcessInfo.processInfo.environment["MEADOW_LARGEST_TEXT"] == nil ? [] : GateLayoutUITests.largestTextSize
    }

    /// Waits until the tiles and Bee's sheet stop moving, as the sheet slides up and the page moves with it: two reads a tenth of a second apart agree.
    func settle() {
        let watched = (0..<4).map { app.buttons["stepChoice-\($0)"] } + [app.otherElements["tutorSheet"]]
        var last: [CGRect] = []
        let end = Date().addingTimeInterval(3)
        while Date() < end {
            let now = watched.map(\.frame)
            if now == last { return }
            last = now
            usleep(100_000)
        }
    }

    func assertEveryTileShowsAboveTheSheet(file: StaticString = #filePath, line: UInt = #line) {
        let sheet = app.otherElements["tutorSheet"]
        for index in 0..<4 {
            let tile = app.buttons["stepChoice-\(index)"]
            XCTAssertTrue(TapTarget.isShown(tile, coveredBy: sheet, in: app),
                          "\(tile.identifier) \(tile.frame) shows above Bee's sheet \(sheet.frame) with no drag", file: file, line: line)
        }
    }

    /// On an iPhone SE a slip on a step opened Bee's sheet over the lower row of tiles, and the child had to scroll to answer.
    /// Once the sheet opens every tile shows above it, whether a step tile slipped or a one-tap miss opened the steps, and
    /// a press where a tile shows answers it with no drag.
    func testASlipLeavesEveryStepTileAboveBeesSheet() {
        launch(extra: largestText)
        let sheet = app.otherElements["tutorSheet"]
        // The last tile of each step is tried first, so the slip is in the lower row, the one the sheet covered.
        var slipped = false
        while !slipped && app.staticTexts["stepPrompt"].exists {
            for index in (0..<4).reversed() {
                app.buttons["stepChoice-\(index)"].tap()
                if sheet.waitForExistence(timeout: 1) { slipped = true; break }
            }
        }
        XCTAssertTrue(slipped, "a tile slipped and Bee's sheet opened")
        settle()
        TapTarget.save(app, "step-slip-tiles")
        let prompt = app.staticTexts["stepPrompt"]
        let old = prompt.label
        var moved = false
        // Each slip on the way changes Bee's line, and with it the sheet's height.
        for index in 0..<4 where !moved {
            let tile = app.buttons["stepChoice-\(index)"]
            if sheet.exists { settle(); assertEveryTileShowsAboveTheSheet() }
            // A finger presses where it sees the tile, at its center.
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: tile.frame.midX, dy: tile.frame.midY)).tap()
            moved = TapTarget.labelChanges(prompt, from: old, timeout: 2)
        }
        XCTAssertTrue(moved, "a press where a tile shows moved the step on")
        app.terminate()

        // At seed 38 the first problem is 654 − 383, and 371 kept the hundred: that slip opens the steps at the hundreds with Bee's line.
        launch(skill: "add3", seed: "38", extra: ["-uitest-nosteps"] + largestText)
        guard let choice = (0..<4).map({ app.buttons["choice-\($0)"] }).first(where: { $0.label == "371" }) else { return XCTFail("no 371 tile") }
        choice.tap()
        XCTAssertTrue(app.staticTexts["stepPrompt"].waitForExistence(timeout: 3), "371 opens the steps")
        XCTAssertTrue(sheet.waitForExistence(timeout: 3), "with Bee's line")
        settle()
        TapTarget.save(app, "one-tap-miss-tiles")
        assertEveryTileShowsAboveTheSheet()
    }

    /// On three-digit taking away, Bee's line for a trade slip names the place where it happened, in the words the captain read
    /// ("go down by one ten or down by one hundred"), and the steps open at that place. At seed 38 the first problem is 654 − 383,
    /// whose only trade is a hundred for ten tens: 371 kept the hundred, and 331 took the smaller tens digit from the larger.
    func testATradeSlipOnAHundredTradeNamesThePlaceItHappened() {
        let taps = [("371", "Think about the trade. Did the hundreds go down by one hundred?", "Hundreds:", "kept-hundred"),
                    ("331", "Look at the tens. Can you take the bottom from the top?", "Trade a hundred for ten tens.", "smaller-tens")]
        for (tile, line, step, name) in taps {
            launch(skill: "add3", seed: "38", extra: ["-uitest-nosteps"])
            XCTAssertEqual(ProblemReader.numbers(app.staticTexts["equation"].label), [654, 383])
            guard let choice = (0..<4).map({ app.buttons["choice-\($0)"] }).first(where: { $0.label == tile }) else { return XCTFail("no \(tile) tile") }
            choice.tap()
            XCTAssertTrue(app.staticTexts["stepPrompt"].waitForExistence(timeout: 3), "\(tile) opens the steps")
            XCTAssertEqual(app.staticTexts["tutorText"].label, line, "\(tile) gets the line for its place")
            XCTAssertTrue(app.staticTexts["stepPrompt"].label.contains(step), "\(tile) opens the step for its place: \(app.staticTexts["stepPrompt"].label)")
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name; shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }
}
