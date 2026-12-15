import XCTest
@testable import MeadowEngine

/// The faded worked example (plan MDW-77 part 3): the teach step runs watch, finish one, finish two, then practice,
/// a missed step repeats its level once, and each skill keeps the level it reached.
final class FadeTests: XCTestCase {
    final class Clock { var t = Date(timeIntervalSince1970: 1_800_000_000); func advance(_ s: Double) { t = t.addingTimeInterval(s) } }

    /// A session whose skill is new (or shaky at `fadeLevel`) with every other skill passed and not due, so teach is the first phase.
    func teachSession(_ id: String, seed: UInt64 = 7, shakyAt fade: Int? = nil, clock: Clock = Clock(), config: SessionConfig = SessionConfig()) throws -> SessionEngine {
        let g = try SkillGraph.loadBundled()
        var records: [String: SkillRecord] = [:]
        for s in g.skills where s.id != id { records[s.id] = SkillRecord(state: .passedAlone, lastCheck: clock.t, reviewDue: clock.t.addingTimeInterval(30 * 86_400)) }
        if let fade { records[id] = SkillRecord(state: .current, lastCheck: clock.t, shaky: true, fadeLevel: fade) }
        let s = try SessionEngine(skill: g.skill(id)!, graph: g, profile: ChildProfile(nickname: "Test", records: records), config: config, seed: seed, now: { clock.t })
        try s.begin()
        XCTAssertEqual(s.phase, .teach)
        return s
    }

    /// Answers every step the child owns in the example on screen, right or with one slip first.
    func answer(_ s: SessionEngine, slipAt: Int? = nil) throws {
        let example = try XCTUnwrap(s.teach)
        for (i, q) in example.questions.enumerated() {
            if i == slipAt, let wrong = q.choices.indices.first(where: { $0 != q.correctChoice }) {
                guard case .missed = try s.submitTeachStep(wrong) else { return XCTFail("a slipped tile was taken as right") }
            } else {
                XCTAssertEqual(try s.submitTeachStep(q.correctChoice), .right)
            }
        }
    }

    func testANewBigSkillWatchesThenFinishesOneThenFinishesTwoThenPractises() throws {
        let s = try teachSession("add2r")
        var fades: [Int] = []
        while s.phase == .teach {
            let example = try XCTUnwrap(s.teach)
            fades.append(example.questions.count)
            try answer(s)
            try s.finishTeachExample()
        }
        XCTAssertEqual(fades, [0, 1, 2], "the plan's watch, finish one, finish two")
        XCTAssertEqual(s.phase, .practice)
        XCTAssertNil(s.teach)
    }

    func testTheChildsStepsAreTheLastStepsOfTheWorkedExampleAndTheirAnswersAreItsRunningResults() throws {
        let s = try teachSession("add2r")
        try answer(s); try s.finishTeachExample()
        for expected in [1, 2] {
            let example = try XCTUnwrap(s.teach)
            XCTAssertEqual(example.questions.count, expected)
            XCTAssertEqual(example.firstFaded, example.steps.count - expected)
            for (q, step) in zip(example.questions, example.steps.suffix(expected)) {
                XCTAssertEqual(String(q.answer), step.running, "the step the child answers is the one the walkthrough would have shown")
                XCTAssertEqual(q.caption, step.caption)
            }
            try answer(s); try s.finishTeachExample()
        }
    }

    func testEveryExampleIsADifferentProblemAndNoneIsTheFirstPracticeProblem() throws {
        for seed in UInt64(1)...12 {
            let s = try teachSession("add2r", seed: seed)
            var equations: [String] = []
            while s.phase == .teach {
                equations.append(try XCTUnwrap(s.teach).item.equation)
                try answer(s); try s.finishTeachExample()
            }
            XCTAssertEqual(Set(equations).count, equations.count, "seed \(seed): an example repeated")
            XCTAssertFalse(equations.contains(try XCTUnwrap(s.currentItem).equation), "seed \(seed): an example is the first practice problem")
        }
    }

    func testAMissedStepIsShownWorkedWithBeesLineAndItsLevelRepeatsOnceWithANewExample() throws {
        let s = try teachSession("add2r")
        try answer(s); try s.finishTeachExample()
        let first = try XCTUnwrap(s.teach)
        XCTAssertEqual(first.questions.count, 1)
        let wrong = try XCTUnwrap(first.questions[0].choices.indices.first { $0 != first.questions[0].correctChoice })
        guard case .missed(let turn) = try s.submitTeachStep(wrong) else { return XCTFail("a slipped tile was taken as right") }
        XCTAssertFalse(turn.text.isEmpty)
        XCTAssertEqual(s.teachAnswered, 1, "the missed step is shown worked: the child goes on from it")
        XCTAssertTrue(s.teachContinues, "the level repeats once")
        try s.finishTeachExample()
        let again = try XCTUnwrap(s.teach)
        XCTAssertEqual(again.questions.count, 1, "the same level")
        XCTAssertNotEqual(again.item.equation, first.item.equation)
        // A second slip at the same level ends the teach step: practice carries the steps on.
        try answer(s, slipAt: 0)
        XCTAssertFalse(s.teachContinues)
        try s.finishTeachExample()
        XCTAssertEqual(s.phase, .practice)
    }

    func testAMissThenACleanRepeatMovesOnToLevelTwoAndNeverShowsMoreThanFourExamples() throws {
        let s = try teachSession("add2r")
        var levels: [Int] = []
        // Watch, a miss at one, a clean repeat of one, then level two: the fourth example is the last.
        while s.phase == .teach {
            levels.append(try XCTUnwrap(s.teach).questions.count)
            try answer(s, slipAt: levels.count == 2 ? 0 : nil)
            try s.finishTeachExample()
        }
        XCTAssertEqual(levels, [0, 1, 1, 2])
        // A miss at the fourth example has no fifth to repeat in.
        let t = try teachSession("add2r")
        var count = 0
        while t.phase == .teach {
            count += 1
            try answer(t, slipAt: count == 2 || count == 4 ? 0 : nil)
            try t.finishTeachExample()
        }
        XCTAssertEqual(count, 4)
    }

    func testAShorterProblemFadesItsLastStepOnlyAndASmallerSkillFadesItsLastStepToo() throws {
        // Adding without a new ten has three steps: ones, tens, total.
        let g = try SkillGraph.loadBundled()
        for id in ["add2", "add10", "add20", "sub10", "sub20", "place1", "compare"] {
            let s = try teachSession(id)
            var fades: [Int] = []
            while s.phase == .teach {
                fades.append(try XCTUnwrap(s.teach).questions.count)
                try answer(s); try s.finishTeachExample()
            }
            XCTAssertEqual(fades.first, 0, "\(id) starts by watching")
            XCTAssertEqual(fades.last, 1, "\(id) fades its last step")
            XCTAssertLessThanOrEqual(fades.max() ?? 0, 1, "\(id) fades only one step, as it has fewer than four")
            XCTAssertNotNil(g.skill(id))
        }
    }

    func testAnExampleWithNoTilesIsOnlyWatched() throws {
        let s = try teachSession("count20")
        XCTAssertEqual(try XCTUnwrap(s.teach).questions.count, 0)
        XCTAssertFalse(s.teachContinues)
        try s.finishTeachExample()
        XCTAssertEqual(s.phase, .practice)
    }

    func testTheLastStepOfASmallerSkillIsAnsweredOnTheProblemsOwnTiles() throws {
        let s = try teachSession("add10")
        try answer(s); try s.finishTeachExample()
        let example = try XCTUnwrap(s.teach)
        let q = try XCTUnwrap(example.questions.first)
        XCTAssertEqual(q.choices, example.item.choices)
        XCTAssertEqual(q.answer, example.item.target)
        XCTAssertEqual(q.choiceSlips.count, q.choices.count)
    }

    // MARK: The level a skill keeps

    func testTheLevelReachedIsKeptInTheRecordAndAShakySkillStartsThere() throws {
        let s = try teachSession("add2r", shakyAt: 0)
        while s.phase == .teach { try answer(s); try s.finishTeachExample() }
        XCTAssertEqual(s.profile.records["add2r"]?.fadeLevel, 2)
        let next = try teachSession("add2r", shakyAt: 2)
        XCTAssertEqual(try XCTUnwrap(next.teach).questions.count, 2, "the next teach step starts at the level the skill reached")
        XCTAssertFalse(next.teachContinues, "a clean example at the top level is the whole teach step")
    }

    func testAMissedLevelIsKeptOneLessAndACleanWatchKeepsZero() throws {
        let s = try teachSession("add2r", shakyAt: 2)
        while s.phase == .teach { try answer(s, slipAt: 0); try s.finishTeachExample() }
        XCTAssertEqual(s.profile.records["add2r"]?.fadeLevel, 1, "two slips at level two: back one level")
        let watch = try teachSession("count20", shakyAt: 0)
        try answer(watch); try watch.finishTeachExample()
        XCTAssertEqual(watch.profile.records["count20"]?.fadeLevel, 0)
    }

    func testALevelAboveWhatTheSkillCanFadeStartsAtTheTop() throws {
        let s = try teachSession("add2", shakyAt: 2)
        XCTAssertEqual(try XCTUnwrap(s.teach).questions.count, 1)
    }

    func testTheLevelReachedSurvivesTheEndOfASessionForANewSkill() throws {
        let clock = Clock()
        let s = try teachSession("add2r", clock: clock)
        while s.phase == .teach { try answer(s); try s.finishTeachExample() }
        // Practice and the check, all right.
        var guardCount = 0
        while s.phase != .close, guardCount < 60 {
            guardCount += 1
            if let step = s.currentStep { try s.submitStep(step.question.correctChoice) }
            else if let item = s.currentItem { try s.submit(.choice(item.correctChoice)) }
        }
        XCTAssertEqual(s.phase, .close)
        XCTAssertEqual(s.profile.records["add2r"]?.fadeLevel, 2)
    }

    func testAProfileStoredBeforeFadeLevelsLoadsAtZero() throws {
        let json = #"{"state":"current","shaky":true,"reviewCount":0,"missedChecks":1}"#
        let record = try JSONDecoder().decode(SkillRecord.self, from: Data(json.utf8))
        XCTAssertEqual(record.fadeLevel, 0)
        let round = try JSONDecoder().decode(SkillRecord.self, from: JSONEncoder().encode(SkillRecord(state: .current, fadeLevel: 2)))
        XCTAssertEqual(round.fadeLevel, 2)
    }

    // MARK: Leaving early and tapping fast

    func testFinishingTeachEarlyGoesToPracticeAndKeepsTheLevel() throws {
        let s = try teachSession("add2r", shakyAt: 1)
        try s.finishTeach()
        XCTAssertEqual(s.phase, .practice)
        XCTAssertEqual(s.profile.records["add2r"]?.fadeLevel, 1)
    }

    func testAStepAnsweredBeforeLookingGetsTheLookFirstLine() throws {
        let clock = Clock()
        let s = try teachSession("add2r", clock: clock)
        try answer(s); try s.finishTeachExample()
        let q = try XCTUnwrap(s.teach?.questions.first)
        let wrong = try XCTUnwrap(q.choices.indices.first { $0 != q.correctChoice })
        s.beeIsSpeaking()   // Bee is still talking: a tap now is before looking
        guard case .missed(let turn) = try s.submitTeachStep(wrong) else { return XCTFail("a slipped tile was taken as right") }
        XCTAssertEqual(turn.text, SlipLines.bundled.text(kind: "add2Regroup", slip: .tappedBeforeLooking, rung: 1))
    }

    /// The plan's rule that Bee answers every wrong tap with a line a person reviewed, on the faded steps of every skill's teach step.
    /// A missed step is shown worked and the child goes on, so each seed misses every step with a different wrong tile, slowly or with no time to look.
    /// A missed example never moves the level on, so the sweep starts a shaky skill at each level: started new, it only ever met the last step,
    /// and a near-miss tile on the tens step of a sum with a new ten, which gets the teach fallback, was never tapped.
    func testBeeAnswersEveryWrongTileOnAFadedStepWithALineAPersonRead() throws {
        let read = StepTests.readLines()
        var unread: [String: String] = [:]
        var missed = 0
        for skill in try SkillGraph.loadBundled().skills {
            for level in 0...SessionConfig().maxFadeLevel {
                for seed in UInt64(0)..<24 {
                    let clock = Clock()
                    let s = try teachSession(skill.id, seed: seed, shakyAt: level, clock: clock)
                    var examples = 0
                    while s.phase == .teach, let example = s.teach, examples < 8 {
                        examples += 1
                        while s.teachAnswered < example.questions.count {
                            let q = example.questions[s.teachAnswered]
                            let wrongs = q.choices.indices.filter { $0 != q.correctChoice }
                            guard !wrongs.isEmpty else { try s.submitTeachStep(q.correctChoice); continue }
                            let tile = wrongs[Int(seed / 2) % wrongs.count]
                            if seed % 2 == 0 { clock.advance(10) }
                            guard case .missed(let turn) = try s.submitTeachStep(tile) else { return XCTFail("a wrong tile on \(example.item.equation) was taken as right") }
                            missed += 1
                            if let line = StepTests.unreadLine(turn, read: read) { unread[line] = "\(skill.id) teach, \(example.item.equation), \(q.kind), tile \(q.choices[tile])" }
                        }
                        try s.finishTeachExample()
                    }
                }
            }
        }
        XCTAssertGreaterThan(missed, 0, "the sweep taps faded steps")
        XCTAssertEqual(unread, [:], "lines Bee answers a wrong tile on a faded step with that no person read, with where she says them")
    }

    func testTeachStepsAreRefusedOutsideTeachAndPastTheLastStep() throws {
        let s = try teachSession("add2r")
        XCTAssertThrowsError(try s.submitTeachStep(0), "the watch example has no steps for the child")
        try s.finishTeachExample()
        XCTAssertThrowsError(try s.finishTeachExample(), "the child's own step comes before the next example")
        try s.finishTeach()
        XCTAssertThrowsError(try s.submitTeachStep(0))
    }
}
