import XCTest

/// The worked example plays on one page: it lights, fills and crosses off the picture one part at a time as Bee says it (MDW-210 piece 1).
final class WalkthroughUITests: XCTestCase {
    var app: XCUIApplication!

    /// `rate` is the walkthrough's clock speed: 1 plays in real time (a test that looks at a moment of it), the default skips ahead to the end.
    func launch(skill: String, rate: Double = 40, seed: Int = 5, extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-walkrate", "\(rate)", "-uitest-seed", "\(seed)", "-uitest-skill", skill, "-uitest-teach", "-uitest-autostart"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["walkCaption"].waitForExistence(timeout: 8), "a new skill opens with the walkthrough")
    }

    /// The big number under the picture, or nil while it is empty: it is hidden from VoiceOver (and so from the tests) until Bee has said a number.
    func bigNumber() -> String? {
        // One snapshot: `exists` then `label` are two reads, and the number can leave the page between them.
        return (try? app.staticTexts["walkRunning"].snapshot())?.label
    }

    var stepCount: Int {
        var n = 0
        while app.buttons["walkStep-\(n)"].exists { n += 1 }
        return n
    }

    /// Every distinct reading of something on the page while a walkthrough plays, in order, until it ends on the child's turn.
    func seen(timeout: TimeInterval, _ read: () -> String?) -> [String] {
        var out: [String] = []
        let end = Date().addingTimeInterval(timeout)
        while Date() < end, !app.buttons["teachDone"].exists, !app.staticTexts["teachPrompt"].exists {
            // A crashed app answers every query with nothing, so the loop would poll an empty page until its time ran out.
            guard app.state == .runningForeground else { XCTFail("Meadow stopped running or left the foreground during the walkthrough"); break }
            if let now = read(), now != out.last, now != " " { out.append(now) }
            usleep(50_000)
        }
        return out
    }

    /// Every distinct caption the page shows while a walkthrough plays in real time, in order. The caption follows Bee's beat, so a step's later
    /// sentences are only seen by watching it.
    func captionsSeen(timeout: TimeInterval = 150) -> [String] { seen(timeout: timeout) { app.staticTexts["walkCaption"].label } }

    /// Every distinct reading of the blocks' picture (VoiceOver's value for it). The clock runs at a quarter speed, since a cross-off lasts a fraction
    /// of a second and a poll at full speed misses some.
    func blocksSeen(timeout: TimeInterval = 400) -> [String] { seen(timeout: timeout) { app.otherElements["walkBlocks"].value as? String } }

    func testCountingPlaysOnItsOwnAndEndsOnMyTurn() {
        launch(skill: "count20")
        WalkWait.forTheEnd(app)
        XCTAssertEqual(app.staticTexts["walkCaption"].label.prefix(9), "There are", "the last beat is the answer; \"All counted.\" came before it")
        XCTAssertGreaterThanOrEqual(stepCount, 3)
        XCTAssertFalse(app.staticTexts["equation"].exists, "the walkthrough is not the kid's own problem")
        XCTAssertEqual(app.buttons["teachDone"].label, "My turn")
        app.buttons["teachDone"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 5), "then the kid's own item")
    }

    func testThereIsNoBackOrNextOnlyPlayReplayAndAStepDotEach() {
        launch(skill: "add20")
        XCTAssertFalse(app.buttons["walkNext"].exists)
        XCTAssertFalse(app.buttons["walkBack"].exists)
        XCTAssertEqual(stepCount, 4)
        for i in 0..<4 { XCTAssertEqual(app.buttons["walkStep-\(i)"].label, "Watch step \(i + 1) of 4") }
        XCTAssertEqual(app.buttons["walkReplay"].label, "Watch again from the start")
        XCTAssertTrue(["Play", "Pause"].contains(app.buttons["walkPause"].label))
    }

    func testRegroupingExampleShowsTheTradeStepByStep() {
        launch(skill: "sub2r", rate: 1)
        let captions = captionsSeen()
        XCTAssertGreaterThanOrEqual(captions.count, 4)
        XCTAssertTrue(captions.contains { $0.contains("Trade a ten for ten ones") }, captions.joined(separator: " | "))
        XCTAssertTrue(captions.last!.contains("is left") || captions.last!.contains("are left"), captions.last!)
        XCTAssertFalse(captions.contains { $0.contains("worked out") }, "the old generic wording is gone")
    }

    /// MDW-210 piece 2: ten ones join into a new ten as Bee says to trade, and the new ten sits in the tens, marked as new, for the steps after.
    func testAddingWithANewTenJoinsTheOnesAndTheTenMovesToTheTens() {
        launch(skill: "add2r", rate: 0.25)
        let seen = blocksSeen()
        guard let way = seen.firstIndex(where: { $0.contains("a new ten on the way") }) else { return XCTFail(seen.joined(separator: " | ")) }
        let made = seen.firstIndex { $0.contains("1 new ten made") && !$0.contains("on the way") }
        XCTAssertNotNil(made, seen.joined(separator: " | "))
        XCTAssertGreaterThan(made ?? 0, way, "the stick is made before it sits in the tens")
        XCTAssertFalse(seen[..<way].contains { $0.contains("new ten") }, "nothing is new before the trade")
        XCTAssertTrue(seen.last!.contains("1 new ten made"), "the new ten stays for the steps after: \(seen.last!)")
    }

    /// A ten breaks into ten ones as Bee says to trade, and the ones that are taken away are crossed off over several pictures, never all at once.
    /// `WalkBlocksTests` owns that the crossing starts at one and goes one by one: a poll sees only the pictures it lands on, and on a GitHub
    /// runner one read took 2.4 s and the first reading was 4 ones.
    func testTakingAwayWithATradeBreaksATenThenCrossesTheOnesOffNeverAllAtOnce() {
        launch(skill: "sub2r", rate: 0.25)
        let seen = blocksSeen()
        guard let way = seen.firstIndex(where: { $0.contains("ten new ones on the way") }) else { return XCTFail(seen.joined(separator: " | ")) }
        XCTAssertTrue(seen[(way + 1)...].contains { $0.contains("10 new ones made") && !$0.contains("on the way") }, seen.joined(separator: " | "))
        let crossed = seen.compactMap { $0.components(separatedBy: ", ").first { $0.hasSuffix("ones crossed off") || $0 == "1 one crossed off" } }
        XCTAssertGreaterThanOrEqual(crossed.count, 2, "the ones are crossed over more than one picture: \(seen.joined(separator: " | "))")
        let counts = crossed.compactMap { Int($0.prefix { $0.isNumber }) }
        XCTAssertEqual(counts, counts.sorted(), "the crossed ones only count up: \(crossed.joined(separator: ", "))")
        XCTAssertLessThan(counts.first ?? 0, counts.last ?? 0, "some ones are crossed before all of them: \(crossed.joined(separator: ", "))")
    }

    func testPauseHoldsThePageAndPlayCarriesOn() {
        launch(skill: "count20", rate: 1)
        let pause = app.buttons["walkPause"]
        XCTAssertEqual(pause.label, "Pause", "it plays on its own")
        pause.tap()
        XCTAssertEqual(pause.label, "Play")
        let held = app.staticTexts["walkCaption"].label
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertEqual(app.staticTexts["walkCaption"].label, held, "the picture holds while it is paused")
        pause.tap()
        XCTAssertEqual(pause.label, "Pause")
    }

    func testReplayStartsOverAndAStepDotStartsFromItsStep() {
        launch(skill: "add20", rate: 1)
        app.buttons["walkStep-2"].tap()
        app.buttons["walkPause"].tap()
        let third = app.staticTexts["walkCaption"].label
        app.buttons["walkReplay"].tap()
        app.buttons["walkPause"].tap()
        let first = app.staticTexts["walkCaption"].label
        XCTAssertNotEqual(first, third)
        XCTAssertTrue(first.hasPrefix("Start with"), first)
    }

    /// The big number under the picture grows with Bee's count, one number to a beat, and holds where it is when paused. The clock runs at a quarter speed because each label read takes about as long as a real-time beat, so a poll at full speed sometimes misses the 1.
    func testTheBigNumberCountsUpWithBeeAndHoldsWhenPaused() {
        launch(skill: "count20", rate: 0.25)
        var seen: [String] = []
        let end = Date().addingTimeInterval(90)
        while Date() < end, seen.last != "4" {
            if let now = bigNumber(), now != seen.last, now != " " { seen.append(now) }
            usleep(50_000)
        }
        XCTAssertEqual(seen, ["1", "2", "3", "4"], "one number to a beat, in order, none skipped")
        app.buttons["walkPause"].tap()
        let held = bigNumber()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(bigNumber(), held, "it holds while paused")
        app.buttons["walkPause"].tap()
        XCTAssertEqual(app.buttons["walkPause"].label, "Pause")
    }

    /// A tens-and-ones number: paused in the middle of counting its tens, the big number and the caption are the count so far and the answer
    /// is not up yet. The clock runs at a quarter speed, since a label read can take as long as a beat at full speed.
    func testPlaceValuePausedMidCountShowsTheCountSoFarNotTheResult() {
        launch(skill: "place1", rate: 0.25, seed: 4)
        var now = ""
        let end = Date().addingTimeInterval(60)
        while Date() < end {
            now = bigNumber() ?? ""
            if now == "2" { break }
            usleep(50_000)
        }
        app.buttons["walkPause"].tap()
        let held = bigNumber() ?? ""
        XCTAssertEqual(held, "2", "paused on the second number counted")
        XCTAssertEqual(app.staticTexts["walkCaption"].label, "1, 2", "the caption is the count so far, not \"There are 7.\"")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(bigNumber(), held)
        app.buttons["walkPause"].tap()
        let more = Date().addingTimeInterval(30)
        while Date() < more, bigNumber() != "3" { usleep(50_000) }
        XCTAssertEqual(bigNumber(), "3", "Play carried on counting")
    }

    /// 79: seven tens, then nine ones counted the same way. Bee names the kind, counts it, then says how many; the caption is that line, then the
    /// numbers so far, and the big number counts up with her and is the answer only at "There are N."
    func testPlaceValueCountsTheTensThenTheOnes() {
        launch(skill: "place1", rate: 0.5, seed: 4)
        var captions: [String] = [], running: [String] = []
        let end = Date().addingTimeInterval(240)
        while Date() < end, !(captions.last ?? "").hasPrefix("There are 9") {
            let c = app.staticTexts["walkCaption"].label
            if c != captions.last, c != " " { captions.append(c) }
            if let r = bigNumber(), r != running.last, r != " " { running.append(r) }
            usleep(60_000)
        }
        let tens = captions.firstIndex(of: "There are 7.") ?? -1, onesLine = captions.firstIndex(of: "The little dots are ones.") ?? -1
        XCTAssertGreaterThan(tens, 0, captions.joined(separator: " | "))
        XCTAssertGreaterThan(onesLine, tens, "the ones come after the tens")
        XCTAssertTrue(captions[..<tens].contains { $0.hasPrefix("1, 2") }, "the tens are counted before \"There are 7.\": \(captions)")
        XCTAssertTrue(captions[onesLine...].contains { $0.hasPrefix("1, 2") }, "the ones are counted the same way: \(captions)")
        XCTAssertFalse(captions[..<tens].contains { $0.contains("There are") }, "no answer is given before the count")
        XCTAssertEqual(running.last, "9")
    }

    func testEveryWalkthroughControlIsABigTarget() {
        launch(skill: "add10")
        for id in ["walkReplay", "walkPause", "walkStep-0", "walkStep-1"] {
            let f = app.buttons[id].frame
            XCTAssertGreaterThanOrEqual(f.width, 44 - 0.001, id); XCTAssertGreaterThanOrEqual(f.height, 44 - 0.001, id)
        }
    }

    /// Review screenshots of each step for several kinds. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureWalkthroughsForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let device = ProcessInfo.processInfo.environment["MEADOW_DEVICE"] ?? "dev"
        for skill in ["count20", "compare", "add10", "add20", "sub10", "place1", "add2r", "sub2r", "add3"] {
            launch(skill: skill, rate: 1)
            for i in 0..<stepCount {
                app.buttons["walkStep-\(i)"].tap()
                app.buttons["walkPause"].tap()
                try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/after-\(device)-walk-\(skill)-\(i + 1).png"))
            }
            app.terminate()
        }
    }
}
