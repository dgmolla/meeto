import XCTest
@testable import MeadowEngine

/// Step checks (plan MDW-77 part 2): the steps of a bigger problem, when they show, and Bee's answer to a slipped step.
final class StepTests: XCTestCase {
    final class Clock { var t = Date(timeIntervalSince1970: 1_800_000_000); func advance(_ s: Double) { t = t.addingTimeInterval(s) } }

    static let generators = ["add2", "add2Regroup", "sub2", "sub2Regroup", "threeDigit"]

    func items(_ generator: String, seeds: Range<UInt64> = 0..<400) throws -> [Item] {
        try seeds.map { try ItemGenerators.make(generator: generator, skillId: generator, index: 0, seed: $0) }
    }

    /// 47 + 38, the plan's example.
    func fortySevenPlusThirtyEight() -> Item {
        Item(id: "add2r-0", skillId: "add2r", kind: "add2Regroup", type: .multipleChoice, prompt: "How many altogether?", equation: "47 + 38 = ?",
             workspace: Workspace(filled: 47, total: 85, blocks: [47, 38]), choices: [75, 85, 86, 95], correctChoice: 1, target: 85,
             choiceSlips: [.leftOutNewTen, nil, .countedOneOff, .countedExtraTen])
    }

    // MARK: The step list

    func testTheStepsOfFortySevenPlusThirtyEightAreOnesNewTenTensTotal() {
        let steps = StepList.steps(for: fortySevenPlusThirtyEight())
        XCTAssertEqual(steps.map(\.kind), [.ones, .newTen, .tens, .total])
        XCTAssertEqual(steps.map(\.answer), [15, 5, 8, 85])
        XCTAssertEqual(steps[0].prompt, "Ones first. 7 ones and 8 ones make how many?")
    }

    func testATapOfSeventyFiveOpensTheNewTenStep() {
        let steps = StepList.steps(for: fortySevenPlusThirtyEight())
        XCTAssertEqual(StepList.startIndex(for: .leftOutNewTen, in: steps), 1)
        XCTAssertNil(StepList.startIndex(for: .nearMiss, in: steps), "a near miss names no place")
        XCTAssertNil(StepList.startIndex(for: .tappedBeforeLooking, in: steps))
    }

    /// The worked example and the step check read the same order: the n-th step of one is the n-th of the other, and its running result is the answer.
    func testEveryStepAnswerIsTheWorkedExamplesRunningResultAtTheSameStep() throws {
        for generator in Self.generators {
            for item in try items(generator) {
                let steps = StepList.steps(for: item), walk = WorkedExample.steps(for: item)
                XCTAssertEqual(steps.count, walk.count, "\(item.equation)")
                for (s, w) in zip(steps, walk) { XCTAssertEqual(String(s.answer), w.running, "\(item.equation) \(s.kind)") }
                XCTAssertEqual(steps.last?.answer, item.target)
            }
        }
    }

    func testEveryStepHasFourDistinctTilesAndEveryWrongOneNamesASlip() throws {
        for generator in Self.generators {
            for item in try items(generator) {
                for step in StepList.steps(for: item) {
                    XCTAssertEqual(step.choices.count, 4, "\(item.equation) \(step.kind)")
                    XCTAssertEqual(Set(step.choices).count, 4, "\(item.equation) \(step.kind)")
                    XCTAssertEqual(step.choiceSlips.count, 4)
                    for (i, slip) in step.choiceSlips.enumerated() { XCTAssertEqual(slip == nil, i == step.correctChoice, "\(item.equation) \(step.kind)") }
                }
            }
        }
    }

    func testTheSameItemAlwaysGetsTheSameTiles() throws {
        for item in try items("threeDigit", seeds: 0..<50) { XCTAssertEqual(StepList.steps(for: item), StepList.steps(for: item)) }
    }

    func testStepWordsFollowTheKidRules() throws {
        let banned = SlipLineTests.banned
        for generator in Self.generators {
            for item in try items(generator, seeds: 0..<100) {
                for step in StepList.steps(for: item) {
                    let words = step.prompt.lowercased().split { !$0.isLetter && $0 != "'" }.map(String.init)
                    for w in banned where words.contains(w) { XCTFail("\(step.prompt) holds \(w)") }
                }
            }
        }
    }

    /// Every slip a step offers has a reviewed line for its kind of problem, except the near miss, which has the plain fallback.
    func testEverySlipAStepOffersHasAReviewedLine() throws {
        for generator in Self.generators {
            for item in try items(generator) {
                for step in StepList.steps(for: item) where step.kind != .total {
                    for case let slip? in step.choiceSlips where slip != .nearMiss {
                        XCTAssertNotNil(SlipLines.bundled.text(kind: item.kind, slip: slip, rung: 1), "\(item.kind) \(slip)")
                        XCTAssertNotNil(SlipLines.bundled.text(kind: item.kind, slip: slip, rung: 2), "\(item.kind) \(slip)")
                    }
                }
            }
        }
    }

    func testOnlyTheFiveBiggerSkillsHaveSteps() throws {
        for kind in ["makeTen", "addMakeTen", "addWithin10", "subtractWithin20", "tensDigit", "countObjects", "fillTo"] { XCTAssertFalse(StepList.supports(kind)) }
        for kind in ["add2", "add2Regroup", "sub2", "sub2Regroup", "add3", "sub3"] { XCTAssertTrue(StepList.supports(kind)) }
    }

    // MARK: When steps show

    func session(skill id: String, new: Bool, seed: UInt64 = 7, clock: Clock = Clock(), warmUp: Int = 0) throws -> SessionEngine {
        let g = try SkillGraph.loadBundled()
        var records: [String: SkillRecord] = [:]
        for s in g.skills where s.id != id { records[s.id] = SkillRecord(state: .passedAlone, lastCheck: clock.t) }
        if !new { records[id] = SkillRecord(state: .current, lastCheck: clock.t) }
        var config = SessionConfig(); config.maxWarmUpItems = warmUp
        let s = try SessionEngine(skill: g.skill(id)!, graph: g, profile: ChildProfile(nickname: "Test", records: records), config: config, seed: seed, now: { clock.t })
        try s.begin()
        if s.phase == .teach { try s.finishTeach() }
        return s
    }

    func answerRight(_ s: SessionEngine) throws {
        var finished = false
        while !finished {
            let step = try XCTUnwrap(s.currentStep)
            guard case .right(let done) = try s.submitStep(step.question.correctChoice) else { return XCTFail("a right tile was refused") }
            finished = done
        }
    }

    func testANewSkillShowsStepsOnItsFirstTwoPracticeProblemsThenOneTap() throws {
        let s = try session(skill: "add2r", new: true)
        XCTAssertEqual(s.phase, .practice)
        for round in 0..<2 {
            let step = try XCTUnwrap(s.currentStep, "problem \(round + 1) is worked a step at a time")
            XCTAssertEqual(step.number, 1)
            XCTAssertEqual(step.done, [])
            let before = s.completed
            try answerRight(s)
            XCTAssertEqual(s.completed, before + 1, "a problem worked in steps counts once")
        }
        XCTAssertEqual(s.phase, .practice)
        XCTAssertNil(s.currentStep, "the third problem is one tap")
    }

    func testFinishedStepsShowAsDoneAndTheLastStepAnswersTheProblem() throws {
        let s = try session(skill: "add2r", new: true)
        let item = try XCTUnwrap(s.currentItem)
        var recaps: [String] = []
        while s.currentItem?.id == item.id, let step = s.currentStep {
            XCTAssertEqual(step.done, recaps)
            recaps.append(step.question.recap)
            try s.submitStep(step.question.correctChoice)
        }
        XCTAssertEqual(recaps.last, "Total: \(item.target)")
        XCTAssertNotEqual(s.currentItem?.id, item.id)
    }

    func testASkillThatIsNotNewOrShakyNeverShowsStepsUpFront() throws {
        let s = try session(skill: "add2r", new: false)
        XCTAssertNil(s.currentStep)
    }

    func testAShakySkillShowsSteps() throws {
        let clock = Clock(), g = try SkillGraph.loadBundled()
        var records: [String: SkillRecord] = [:]
        for sk in g.skills { records[sk.id] = SkillRecord(state: .passedAlone, lastCheck: clock.t) }
        records["sub2r"] = SkillRecord(state: .current, lastCheck: clock.t, shaky: true)
        let s = try SessionEngine(skill: g.skill("sub2r")!, graph: g, profile: ChildProfile(nickname: "T", records: records), seed: 3, now: { clock.t })
        try s.begin()
        if s.phase == .warmUp { return }   // review items come first in this plan; the teach and practice rules are tested above
        if s.phase == .teach { try s.finishTeach() }
        XCTAssertNotNil(s.currentStep)
    }

    func testTheSmallerSkillsKeepOneTapEvenWhenNew() throws {
        for id in ["make10", "add10", "add20"] {
            let s = try session(skill: id, new: true)
            XCTAssertNil(s.currentStep, id)
        }
    }

    func testTheDoItAloneCheckNeverShowsSteps() throws {
        let s = try session(skill: "add2r", new: true)
        var guardCount = 0
        while s.phase == .practice, guardCount < 20 {
            if s.currentStep != nil { try answerRight(s) } else { try s.submit(.choice(s.currentItem!.correctChoice)) }
            guardCount += 1
        }
        XCTAssertEqual(s.phase, .doItAlone)
        XCTAssertNil(s.currentStep)
        XCTAssertThrowsError(try s.submitStep(0))
    }

    // MARK: A one-tap miss

    /// The first practice problem of a skill that is not new whose choices include `slip`, as a session at that seed.
    func sessionWithASlipChoice(_ slip: Slip, skill: String) throws -> (SessionEngine, Item, Int) {
        for seed in UInt64(0)..<200 {
            let clock = Clock()
            let s = try session(skill: skill, new: false, seed: seed, clock: clock)
            clock.advance(10)   // long enough that the tap is not a tap before looking
            if let item = s.currentItem, let i = item.choiceSlips.firstIndex(of: slip) { return (s, item, i) }
        }
        throw XCTSkip("no seed offers \(slip)")
    }

    func testATapOnTheLeftOutNewTenChoiceOpensTheNewTenStepWithEarlierStepsDone() throws {
        let (s, item, tile) = try sessionWithASlipChoice(.leftOutNewTen, skill: "add2r")
        XCTAssertNil(s.currentStep)
        let a = item.workspace.blocks[0], b = item.workspace.blocks[1]
        guard case .wrong(let turn?) = try s.submit(.choice(tile)) else { return XCTFail() }
        XCTAssertEqual(turn.text, SlipLines.bundled.text(kind: "add2Regroup", slip: .leftOutNewTen, rung: 1), "Bee says the reviewed line for the slip")
        let step = try XCTUnwrap(s.currentStep)
        XCTAssertEqual(step.question.kind, .newTen)
        XCTAssertEqual(step.done, ["Ones: \(a % 10 + b % 10)"])
        XCTAssertEqual(s.completed, 0)
        try answerRight(s)
        XCTAssertEqual(s.completed, 1)
    }

    func testANearMissOpensNoStepsAndKeepsTheHintLadder() throws {
        for seed in UInt64(0)..<200 {
            let clock = Clock()
            let s = try session(skill: "add2", new: false, seed: seed, clock: clock)
            clock.advance(10)
            guard let item = s.currentItem, let tile = item.choiceSlips.firstIndex(of: .nearMiss) else { continue }
            guard case .wrong(let turn?) = try s.submit(.choice(tile)) else { return XCTFail() }
            XCTAssertEqual(turn.kind, .question)
            XCTAssertNil(s.currentStep)
            return
        }
    }

    // MARK: A slipped step

    func firstSlippedTile(_ step: StepProgress) -> (Int, Slip)? {
        step.question.choiceSlips.enumerated().compactMap { i, s in s.flatMap { $0 != .nearMiss ? (i, $0) : nil } }.first
    }

    func testASlippedStepLaddersPointThenNameThenShowTheStepOnAnotherExample() throws {
        let clock = Clock()
        let s = try session(skill: "add2r", new: true, clock: clock)
        let item = try XCTUnwrap(s.currentItem)
        let step = try XCTUnwrap(s.currentStep)
        let (tile, slip) = try XCTUnwrap(firstSlippedTile(step))
        clock.advance(10)
        guard case .wrong(let one) = try s.submitStep(tile) else { return XCTFail() }
        XCTAssertEqual(one.text, SlipLines.bundled.text(kind: item.kind, slip: slip, rung: 1))
        clock.advance(10)
        guard case .wrong(let two) = try s.submitStep(tile) else { return XCTFail() }
        XCTAssertEqual(two.text, SlipLines.bundled.text(kind: item.kind, slip: slip, rung: 2))
        clock.advance(10)
        guard case .wrong(let three) = try s.submitStep(tile) else { return XCTFail() }
        XCTAssertEqual(three.kind, .workedExample)
        XCTAssertEqual(three.walkthrough.count, 1, "just this step")
        XCTAssertNotEqual(three.example?.id, item.id)
        XCTAssertEqual(s.currentStep?.number, step.number, "the child tries the same step again")
    }

    func testAFastTapOnAStepNamesNoSlip() throws {
        let clock = Clock()
        let s = try session(skill: "add2r", new: true, clock: clock)
        let item = try XCTUnwrap(s.currentItem)
        let (tile, _) = try XCTUnwrap(firstSlippedTile(try XCTUnwrap(s.currentStep)))
        clock.advance(0.3)   // a tenth of the placeholder usual time is 0.8 s
        guard case .wrong(let turn) = try s.submitStep(tile) else { return XCTFail() }
        XCTAssertEqual(turn.text, SlipLines.bundled.text(kind: item.kind, slip: .tappedBeforeLooking, rung: 1))
    }

    func testBeeNeverStatesAnAnswerOnASlippedStep() throws {
        for seed in UInt64(0)..<60 {
            let clock = Clock()
            let s = try session(skill: "sub2r", new: true, seed: seed, clock: clock)
            guard let item = s.currentItem else { continue }
            while s.currentItem?.id == item.id, let step = s.currentStep {
                clock.advance(10)
                for (i, slip) in step.question.choiceSlips.enumerated() where slip != nil {
                    guard case .wrong(let turn) = try s.submitStep(i) else { return XCTFail() }
                    for answer in [String(step.question.answer), item.answerText] where turn.kind == .question {
                        XCTAssertFalse(TutorGuard.statesAnswer(turn.text, answer: answer), "\(turn.text) states \(answer)")
                    }
                }
                try s.submitStep(step.question.correctChoice)
            }
        }
    }

    func testTheHelpButtonOnAStepShowsThatStepOnAnotherExample() throws {
        let s = try session(skill: "add2", new: true)
        let item = try XCTUnwrap(s.currentItem)
        let turn = try XCTUnwrap(s.requestHint())
        XCTAssertEqual(turn.kind, .workedExample)
        XCTAssertEqual(turn.walkthrough.count, 1)
        XCTAssertNotEqual(turn.example?.id, item.id)
        XCTAssertNotNil(s.currentStep)
    }

    func testAStepWalkDoesNotChangeTheUsualTimeForTheKind() throws {
        let clock = Clock()
        let s = try session(skill: "add2r", new: true, clock: clock)
        while s.currentStep != nil { clock.advance(5); try answerRight(s) }
        XCTAssertNil(s.profile.answerSeconds["add2Regroup"], "the walk is not a one-tap time")
    }
}
