import XCTest
@testable import MeadowEngine

/// Bee answers the slip a tap points to, and a tap before looking gets its own line.
final class SlipTutorTests: XCTestCase {
    final class Clock { var t = Date(timeIntervalSince1970: 1_800_000_000); func advance(_ s: Double) { t = t.addingTimeInterval(s) } }

    /// Lines for every slip on the make-ten skill's kind, in the reviewed form the app ships.
    func testLines(reviewed: String? = "test") -> SlipLines {
        var lines = Slip.allCases.filter { $0 != .tappedBeforeLooking }.flatMap { slip in (1...2).map { SlipLine(id: "\(slip).\($0)", kind: "fillTo", slip: slip, rung: $0, text: "\($0 == 1 ? "A" : "B") looks at \(slip.rawValue)", reviewed: reviewed) } }
        lines += (1...2).map { SlipLine(id: "any.\($0)", kind: "any", slip: .tappedBeforeLooking, rung: $0, text: "Look first \($0 == 1 ? "A" : "B")", reviewed: reviewed) }
        return SlipLines(lines: lines)
    }

    func session(clock: Clock, lines: SlipLines, answerSeconds: [String: [Double]] = [:]) throws -> SessionEngine {
        let g = try SkillGraph.loadBundled()
        let p = ChildProfile(nickname: "Test", records: [
            "count20": SkillRecord(state: .passedAlone),
            "parts5": SkillRecord(state: .passedAlone, lastCheck: clock.t),
            "make10": SkillRecord(state: .current, lastCheck: clock.t),
        ], answerSeconds: answerSeconds)
        var config = SessionConfig(); config.maxWarmUpItems = 0
        let s = try SessionEngine(skill: g.skill("make10")!, graph: g, profile: p, config: config, policy: ScriptedFallbackPolicy(lines: lines), seed: 42, now: { clock.t })
        try s.begin()
        return s
    }

    /// Bee says her line, taking `seconds`, as the app reports it.
    func beeSpeaks(_ s: SessionEngine, _ clock: Clock, seconds: Double = 3) {
        s.beeIsSpeaking(); clock.advance(seconds); s.beeStoppedSpeaking()
    }

    func wrongChoice(_ item: Item, slip: Slip? = nil) -> (Answer, Slip) {
        let i = item.choiceSlips.indices.first { $0 != item.correctChoice && (slip == nil || item.choiceSlips[$0] == slip) }!
        return (.choice(i), item.choiceSlips[i]!)
    }

    func text(_ outcome: SubmitOutcome) -> String? { if case .wrong(let turn?) = outcome { return turn.text } else { return nil } }

    func testASlowWrongTapGetsTheLookLineThenTheNamingLineThenTheExample() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        let item = s.currentItem!
        let (tap, slip) = wrongChoice(item)
        clock.advance(5)
        XCTAssertEqual(text(try s.submit(tap)), "A looks at \(slip.rawValue)")
        clock.advance(5)
        XCTAssertEqual(text(try s.submit(tap)), "B looks at \(slip.rawValue)")
        clock.advance(5)
        guard case .wrong(let third?) = try s.submit(tap) else { return XCTFail() }
        XCTAssertEqual(third.kind, .workedExample)
    }

    func testADifferentSlipStartsAgainAtTheLookLine() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        let item = s.currentItem!
        let first = wrongChoice(item), others = item.choiceSlips.indices.filter { $0 != item.correctChoice && item.choiceSlips[$0] != first.1 }
        let other = try XCTUnwrap(others.first, "the choices point to more than one slip")
        clock.advance(5); _ = try s.submit(first.0)
        clock.advance(5)
        XCTAssertEqual(text(try s.submit(.choice(other))), "A looks at \(item.choiceSlips[other]!.rawValue)")
    }

    func testAWrongTapFasterThanATenthOfTheUsualTimeIsTappedBeforeLooking() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        let (tap, slip) = wrongChoice(s.currentItem!)
        clock.advance(0.5)   // placeholder usual time 8 s, so a tenth is 0.8 s
        XCTAssertEqual(text(try s.submit(tap)), "Look first A")
        beeSpeaks(s, clock); clock.advance(0.5)
        XCTAssertEqual(text(try s.submit(tap)), "Look first B", "the same early tap again names it")
        beeSpeaks(s, clock); clock.advance(1.0)
        XCTAssertEqual(text(try s.submit(tap)), "A looks at \(slip.rawValue)", "after looking, the slip itself")
    }

    /// The app holds a right answer on screen while its cue plays; the next card's look is counted from when it shows, as before the hold existed.
    func testTheLookClockStartsWhenTheHeldCardGivesWayNotAtTheRightTap() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        clock.advance(5)
        guard case .correct = try s.submit(.choice(s.currentItem!.correctChoice)) else { return XCTFail("the right tile") }
        clock.advance(0.7)   // the hold
        s.cardShown()
        let (tap, _) = wrongChoice(s.currentItem!)
        clock.advance(0.5)   // under a tenth of the usual 8 s
        XCTAssertEqual(text(try s.submit(tap)), "Look first A", "a quick tap on the new card is still before looking")
    }

    func testCardShownKeepsTheLookClockOffWhileBeeSpeaks() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        guard case .correct = try s.submit(.choice(s.currentItem!.correctChoice)) else { return XCTFail("the right tile") }
        s.beeIsSpeaking()
        clock.advance(30)
        s.cardShown()
        let (tap, _) = wrongChoice(s.currentItem!)
        clock.advance(5)   // well past a tenth of the usual time: only the guard keeps this tap before looking
        XCTAssertEqual(text(try s.submit(tap)), "Look first A", "no time runs while Bee speaks")
    }

    func testATapWhileBeeIsSpeakingCountsFromWhenSheStops() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        let (tap, slip) = wrongChoice(s.currentItem!)
        clock.advance(30)
        s.beeIsSpeaking()
        XCTAssertEqual(text(try s.submit(tap)), "Look first A", "no time has run since Bee began")
        clock.advance(4)
        s.beeStoppedSpeaking()
        clock.advance(0.5)
        XCTAssertEqual(text(try s.submit(tap)), "Look first B")
        clock.advance(2)
        XCTAssertEqual(text(try s.submit(tap)), "A looks at \(slip.rawValue)")
    }

    func testUsualTimeComesFromTheChildOnceThereAreEnoughAnswers() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines(), answerSeconds: ["fillTo": [40, 40, 40, 40, 40]])
        let (tap, _) = wrongChoice(s.currentItem!)
        clock.advance(3)   // a tenth of 40 s is 4 s
        XCTAssertEqual(text(try s.submit(tap)), "Look first A")

        let c2 = Clock(), few = try session(clock: c2, lines: testLines(), answerSeconds: ["fillTo": [40, 40, 40, 40]])
        let (tap2, slip2) = wrongChoice(few.currentItem!)
        c2.advance(3)   // four answers are too few: the 0.8 s placeholder stays
        XCTAssertEqual(text(try few.submit(tap2)), "A looks at \(slip2.rawValue)")
    }

    func testARightFirstTryAnswerIsRememberedForTheKind() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        let item = s.currentItem!
        clock.advance(3)
        _ = try s.submit(.choice(item.correctChoice))
        XCTAssertEqual(s.profile.answerSeconds["fillTo"], [3])
    }

    func testARightAnswerAfterAWrongTapIsNotRemembered() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        let item = s.currentItem!
        clock.advance(3); _ = try s.submit(wrongChoice(item).0)
        clock.advance(3); _ = try s.submit(.choice(item.correctChoice))
        XCTAssertNil(s.profile.answerSeconds["fillTo"])
    }

    func testAHintWithNoTapKeepsTheOldLadder() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        let first = try XCTUnwrap(try s.requestHint())
        XCTAssertEqual(first.text, ScriptedFallbackPolicy(lines: SlipLines(lines: [])).nextTurn(for: TutorContext(item: s.currentItem!, skillName: "", attempts: [], priorTurns: [], nearbyExample: s.currentItem!, doNotState: "")).text)
    }

    func testUnreviewedLinesFallBackToTodaysScript() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines(reviewed: nil))
        clock.advance(5)
        XCTAssertEqual(text(try s.submit(wrongChoice(s.currentItem!).0)), "Look at the empty spots. Can you count them out loud with me?")
    }

    func testTheDoItAloneCheckStillHasNoLines() throws {
        let clock = Clock(), s = try session(clock: clock, lines: testLines())
        while s.phase == .practice { _ = try s.submit(.choice(s.currentItem!.correctChoice)) }
        XCTAssertEqual(s.phase, .doItAlone)
        XCTAssertEqual(try s.submit(wrongChoice(s.currentItem!).0), .wrong(nil))
    }

    func testAProfileSavedBeforeAnswerTimesStillDecodes() throws {
        let old = #"{"nickname":"Maya","records":{}}"#
        let p = try JSONDecoder().decode(ChildProfile.self, from: Data(old.utf8))
        XCTAssertEqual(p.answerSeconds, [:])
        var q = p; q.answerSeconds["fillTo"] = [2.5]
        XCTAssertEqual(try JSONDecoder().decode(ChildProfile.self, from: JSONEncoder().encode(q)).answerSeconds["fillTo"], [2.5])
    }
}
