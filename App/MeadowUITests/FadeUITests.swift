import XCTest

/// The faded worked example (plan MDW-77 part 3): watch one, finish its last step, finish its last two, then practice.
final class FadeUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(skill: String = "add2r", extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-skill", skill, "-uitest-teach", "-uitest-fade", "-uitest-autostart", "-uitest-hold", "3"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 8), "a new skill opens with the walkthrough")
    }

    struct Played { var yourTurns = 0; var slips = 0 }

    /// Plays the example on screen: what Bee plays, then one tap of tile `firstTile` on each of the child's steps. Returns once the button that ends the example is on screen.
    func play(firstTile: Int = 0, tapEnd: Bool = true) -> Played {
        var played = Played()
        for _ in 0..<40 {
            if app.otherElements["teachYourTurn"].exists || app.staticTexts["teachYourTurn"].exists {
                played.yourTurns += 1
                let prompt = app.staticTexts["teachPrompt"].label
                let cues = CueHold.cues(app).count
                app.buttons["teachChoice-\(firstTile)"].tap()
                // The cue counter moves in the tap's own update, so one read right after the tap tells a right tile from a slip.
                if CueHold.cues(app).count > cues {
                    XCTAssertEqual(CueHold.cues(app).count, cues + 1, "one note for a right step")
                    XCTAssertEqual(CueHold.cues(app).kind, "step", "a right step plays the softer note")
                    XCTAssertTrue(app.staticTexts["teachPrompt"].exists, "the answered question stays on screen while its tile is green")
                } else {
                    played.slips += 1
                    if app.staticTexts["teachLine"].waitForExistence(timeout: 1) {
                        XCTAssertFalse(app.staticTexts["teachLine"].label.isEmpty, "Bee answers a slipped tile with a line")
                        XCTAssertFalse(app.buttons["teachChoice-0"].exists, "a slipped step is shown worked, not asked again")
                        XCTAssertNotEqual(app.staticTexts["walkCaption"].label, prompt)
                    }
                    XCTAssertEqual(CueHold.cues(app).count, cues, "a slipped step plays no cue")
                }
                // The wait looks for the old prompt by its words rather than reading the prompt. On a GitHub runner a read of the
                // prompt just after it had gone retried, and then the test process stalled for 16 s, past an 8 s deadline, though the
                // step had moved on 3 s after the tap. The 30 s covers the 3 s hold and such a stall.
                let asked = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "teachPrompt", prompt)).firstMatch
                XCTAssertTrue(asked.waitForNonExistence(timeout: 30), "one tap answers the step")
            }
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachNextExample"].exists || app.buttons["teachDone"].exists { break }
        }
        if tapEnd {
            if app.buttons["teachNextExample"].exists { app.buttons["teachNextExample"].tap() }
            else if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap() }
        }
        return played
    }

    func testANewSkillWatchesThenFinishesTheLastStepThenPractises() {
        launch()
        let watch = play()
        XCTAssertEqual(watch.yourTurns, 0, "the first example is only watched")
        XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 3))
        var total = 1
        // The second example leaves the child its last step; whatever the child does, practice arrives within four examples.
        var sawOne = false
        while !app.staticTexts["equation"].exists, total < 5 {
            let played = play()
            if played.yourTurns == 1 { sawOne = true }
            XCTAssertLessThanOrEqual(played.yourTurns, 2)
            total += 1
            _ = app.staticTexts["equation"].waitForExistence(timeout: 2)
        }
        XCTAssertTrue(sawOne, "a next example asks for the last step")
        XCTAssertLessThanOrEqual(total, 4, "never more than four teach examples")
        XCTAssertTrue(app.staticTexts["equation"].exists, "then the child's own problem")
    }

    /// One launch taps the first tile and another the second, so one of them slips on the first step the child owns.
    func testASlippedStepIsShownWorkedWithBeesLineAndTheLevelRepeats() {
        var slips = 0
        for tile in [0, 1] {
            launch(extra: ["-uitest-fadelevel", "1"])
            XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 5))
            let first = play(firstTile: tile, tapEnd: false)
            XCTAssertEqual(first.yourTurns, 1, "level one leaves the last step")
            slips += first.slips
            if first.slips > 0 {
                XCTAssertTrue(app.buttons["teachNextExample"].exists, "the same level repeats once with a new example")
                app.buttons["teachNextExample"].tap()
                XCTAssertTrue(app.buttons["teachNextExample"].waitForNonExistence(timeout: 3), "a new example starts")
                XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 3))
                let second = play(firstTile: tile)
                XCTAssertEqual(second.yourTurns, 1, "the repeat is the same level")
            }
            app.terminate()
        }
        XCTAssertGreaterThan(slips, 0, "one of the two first tiles is not the answer")
    }

    func testASkillThatReachedLevelTwoStartsItsNextTeachStepThere() {
        launch(extra: ["-uitest-fadelevel", "2"])
        let first = play()
        XCTAssertEqual(first.yourTurns, 2, "the last two steps are the child's from the start")
    }

    /// A wrong pick at real speed: the question stays up with the tile gone honey while Bee says her line, then the step plays.
    func testAWrongPickKeepsTheTilesAndHoneyLineUpUntilBeeHasSaidItThenPlaysTheStep() {
        var seenHold = false
        for tile in [0, 1] where !seenHold {
            launch(extra: ["-uitest-fadelevel", "1", "-uitest-walkrate", "1"])
            let prompt = app.staticTexts["teachPrompt"]
            XCTAssertTrue(prompt.waitForExistence(timeout: 60), "the page holds on the child's step")
            app.buttons["teachChoice-\(tile)"].tap()
            guard app.staticTexts["teachLine"].waitForExistence(timeout: 1) else { app.terminate(); continue }
            seenHold = true
            XCTAssertTrue(app.buttons["teachChoice-\(tile)"].exists, "the tiles stay up while Bee says her line")
            XCTAssertTrue(prompt.exists, "the question stays up")
            // A second tap while Bee talks is ignored: it must not answer the next question or crash the page.
            app.buttons["teachChoice-\(1 - tile)"].tap()
            XCTAssertTrue(prompt.exists, "a tap during the hold changes nothing")
            // Pause in the middle of Bee's line: the page holds on the question, and Play has her say it again and then plays the step.
            let pause = app.buttons["walkPause"]
            pause.tap()
            XCTAssertEqual(pause.label, "Play")
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertTrue(prompt.exists && app.staticTexts["teachLine"].exists, "the hold stays up while it is paused")
            pause.tap()
            XCTAssertEqual(pause.label, "Pause")
            // Play has Bee say the line again from its first word: about a second on, the question and her line are still up and the step has not begun.
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(prompt.exists && app.staticTexts["teachLine"].exists, "Bee says her line again before the step plays")
            XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 15), "then the step plays")
            XCTAssertFalse(app.buttons["teachChoice-\(tile)"].exists, "a slipped step is shown worked, not asked again")
        }
        XCTAssertTrue(seenHold, "one of the first two tiles is not the answer")
    }

    /// The tiles being the problem's own is the engine test's claim; this shows the screen asks one step for a smaller skill.
    func testASmallerSkillAsksOneStepInItsFadedExample() {
        launch(skill: "add10")
        _ = play()
        var asked = 0
        for _ in 0..<3 where !app.staticTexts["equation"].exists { asked = max(asked, play().yourTurns) }
        XCTAssertEqual(asked, 1)
    }

    /// The child's step at the largest text size on a small phone: the tiles are full targets and the page scrolls to them.
    func testTheChildsStepFitsOrScrollsAtTheLargestTextSize() {
        launch(extra: ["-uitest-fadelevel", "2", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        WalkWait.forTheEnd(app)
        XCTAssertTrue(app.staticTexts["teachPrompt"].waitForExistence(timeout: 3), "the child's step asks a question")
        TapTarget.save(app, "xxxl-your-turn")
        for tile in 0..<4 {
            TapTarget.assertFullFrame(app.buttons["teachChoice-\(tile)"], in: app)
        }
    }

    /// Review pictures of the watch step, the child's own step and a slipped step shown worked. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureFadedExampleForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        let device = ProcessInfo.processInfo.environment["MEADOW_DEVICE"] ?? "dev"
        launch()
        XCTAssertTrue(app.buttons["walkPause"].waitForExistence(timeout: 3))
        TapTarget.save(app, "after-\(device)-fade-watch")
        app.terminate()
        launch(extra: ["-uitest-fadelevel", "2"])
        var saved = false, slipped = false
        for _ in 0..<30 where !slipped {
            if app.staticTexts["teachPrompt"].exists {
                if !saved { TapTarget.save(app, "after-\(device)-fade-yourturn"); saved = true }
                for tile in 0..<4 {
                    app.buttons["teachChoice-\(tile)"].tap()
                    if app.staticTexts["teachLine"].waitForExistence(timeout: 1) { TapTarget.save(app, "after-\(device)-fade-slip"); slipped = true; break }
                    if !app.staticTexts["teachPrompt"].exists { break }
                }
            } else if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app) }
            else { break }
        }
        XCTAssertTrue(saved && slipped, "the pictures were taken")
    }
}
