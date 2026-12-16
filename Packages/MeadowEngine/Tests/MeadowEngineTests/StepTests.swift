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

    /// A child reads these prompts aloud, so a count of one is "1 ten", never "1 tens" (the captain read the step words with this fix noted).
    func testAPromptSaysOneTenAndNotOneTens() {
        let item = Item(id: "add2-0", skillId: "add2", kind: "add2", type: .multipleChoice, prompt: "How many altogether?", equation: "23 + 14 = ?",
                        workspace: Workspace(filled: 23, total: 37, blocks: [23, 14]), choices: [36, 37, 38, 27], correctChoice: 1, target: 37,
                        choiceSlips: [.countedOneOff, nil, .countedOneOff, .tensOffByOne])
        let tens = StepList.steps(for: item).first { $0.kind == .tens }
        XCTAssertEqual(tens?.prompt, "Tens next. 2 tens and 1 ten make how many?")
        // 47 + 34: the ones make 11, so one one is left after the trade.
        let item2 = Item(id: "add2r-1", skillId: "add2r", kind: "add2Regroup", type: .multipleChoice, prompt: "How many altogether?", equation: "47 + 34 = ?",
                     workspace: Workspace(filled: 47, total: 81, blocks: [47, 34]), choices: [71, 81, 82, 91], correctChoice: 1, target: 81,
                     choiceSlips: [.leftOutNewTen, nil, .countedOneOff, .countedExtraTen])
        let trade = StepList.steps(for: item2).first { $0.kind == .newTen }
        XCTAssertEqual(trade?.recap, "1 one left")
        XCTAssertEqual(trade?.caption, "That is ten or more. Trade ten ones for a new ten. 1 one is left.")
    }

    func testATapOfSeventyFiveOpensTheNewTenStep() {
        let steps = StepList.steps(for: fortySevenPlusThirtyEight())
        XCTAssertEqual(StepList.startIndex(for: .leftOutNewTen, in: steps), 1)
        XCTAssertNil(StepList.startIndex(for: .nearMiss, in: steps), "a near miss names no place")
        XCTAssertNil(StepList.startIndex(for: .tappedBeforeLooking, in: steps))
    }

    /// The worked example of these kinds is the step list: one walkthrough step per question, ending on the problem's own answer.
    func testTheWorkedExampleIsBuiltFromTheStepList() throws {
        for generator in Self.generators {
            for item in try items(generator, seeds: 0..<100) {
                let steps = StepList.steps(for: item), walk = WorkedExample.steps(for: item)
                XCTAssertEqual(walk.count, steps.count, item.equation)
                XCTAssertEqual(walk.last?.running, String(item.target), item.equation)
            }
        }
    }

    /// 652 - 381 trades only a hundred for ten tens, and 305 - 168 trades both: each slip points to its own place.
    func testThreeDigitTakingAwayPointsEachSlipAtItsOwnPlace() throws {
        func sub(_ a: Int, _ b: Int) throws -> [StepQuestion] {
            let item = Item(id: "s-\(a)", skillId: "add3", kind: "sub3", type: .multipleChoice, prompt: "How many are left?", equation: "\(a) \u{2212} \(b) = ?",
                            workspace: Workspace(filled: a - b, total: a, takeAway: true, blocks: [a]), choices: [a - b, 1, 2, 3], correctChoice: 0, target: a - b,
                            choiceSlips: [nil, .countedOneOff, .tensOffByOne, .hundredsOffByOne])
            return StepList.steps(for: item)
        }
        let tens = try sub(652, 381)
        XCTAssertEqual(tens.map(\.kind), [.ones, .tradeHundred, .tens, .hundreds, .total])
        XCTAssertEqual(StepList.startIndex(for: .smallerFromLarger, in: tens), 1, "the first trade, not the ones")
        XCTAssertEqual(StepList.startIndex(for: .keptTheTen, in: tens), 3, "the hundreds were not brought down")
        let both = try sub(305, 168)
        XCTAssertEqual(both.map(\.kind), [.tradeHundred, .tradeTen, .ones, .tens, .hundreds, .total])
        XCTAssertEqual(StepList.startIndex(for: .smallerFromLarger, in: both), 1, "the ones were short: their trade, not the hundred traded first for the empty tens")
        XCTAssertEqual(StepList.startIndex(for: .keptTheTen, in: both), 3, "the ten was kept in the tens, even though a hundred was traded first")
    }

    /// Bee's line for a trade slip on a step names the place that step lights (MDW-87): the hundreds when a kept hundred is tapped on the
    /// hundreds step, the tens when the tens are not traded on 652 - 381, never the tens or ones line kind-wide.
    func testATradeSlipOnAThreeDigitStepGetsTheLineForThatStepsPlace() throws {
        func sub(_ a: Int, _ b: Int) -> Item {
            Item(id: "s-\(a)", skillId: "add3", kind: "sub3", type: .multipleChoice, prompt: "How many are left?", equation: "\(a) \u{2212} \(b) = ?",
                 workspace: Workspace(filled: a - b, total: a, takeAway: true, blocks: [a]), choices: [a - b, 1, 2, 3], correctChoice: 0, target: a - b,
                 choiceSlips: [nil, .countedOneOff, .tensOffByOne, .hundredsOffByOne])
        }
        func line(_ item: Item, _ kind: StepKind, _ value: Int) throws -> String? {
            let step = try XCTUnwrap(StepList.steps(for: item).first { $0.kind == kind }, "\(item.equation) has a \(kind) step")
            let index = try XCTUnwrap(step.choices.firstIndex(of: value), "\(item.equation) \(kind) offers \(value)")
            let slip = try XCTUnwrap(step.choiceSlips[index])
            return SlipLines.bundled.text(kind: item.kind, slip: slip, rung: 1, place: step.place(of: slip, on: item))
        }
        let tens = sub(652, 381)
        XCTAssertEqual(try line(tens, .tradeHundred, 5), "Look at the tens. Can you take the bottom from the top?", "5 tens, not traded")
        XCTAssertEqual(try line(tens, .hundreds, 3), "Think about the trade. Did the hundreds go down by one hundred?", "the traded hundred kept")
        let both = sub(305, 168)
        XCTAssertEqual(try line(both, .tradeTen, 5), "Look at the ones. Can you take the bottom from the top?", "5 ones, not traded")
        XCTAssertEqual(try line(both, .tens, 4), "Think about the trade. Did the tens go down by one ten?", "the ten traded to the ones kept")
        XCTAssertEqual(try line(both, .hundreds, 2), "Think about the trade. Did the hundreds go down by one hundred?", "the hundred traded to the tens kept")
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
                        let place = step.place(of: slip, on: item)
                        XCTAssertNotNil(SlipLines.bundled.text(kind: item.kind, slip: slip, rung: 1, place: place), "\(item.equation) \(step.kind) \(slip)")
                        XCTAssertNotNil(SlipLines.bundled.text(kind: item.kind, slip: slip, rung: 2, place: place), "\(item.equation) \(step.kind) \(slip)")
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
        // Passed with a review not yet due, so there is no warm-up.
        for sk in g.skills { records[sk.id] = SkillRecord(state: .passedAlone, lastCheck: clock.t, reviewDue: clock.t.addingTimeInterval(30 * 86_400)) }
        records["sub2r"] = SkillRecord(state: .current, lastCheck: clock.t, shaky: true)
        let s = try SessionEngine(skill: g.skill("sub2r")!, graph: g, profile: ChildProfile(nickname: "T", records: records), seed: 3, now: { clock.t })
        try s.begin()
        XCTAssertEqual(s.phase, .teach, "a shaky skill is taught first")
        try s.finishTeach()
        XCTAssertEqual(s.phase, .practice)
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
    func sessionWithASlipChoice(_ slip: Slip, skill: String) throws -> (SessionEngine, Item, Int, Clock) {
        for seed in UInt64(0)..<200 {
            let clock = Clock()
            let s = try session(skill: skill, new: false, seed: seed, clock: clock)
            clock.advance(10)   // long enough that the tap is not a tap before looking
            if let item = s.currentItem, let i = item.choiceSlips.firstIndex(of: slip) { return (s, item, i, clock) }
        }
        throw XCTSkip("no seed offers \(slip)")
    }

    func testATapOnTheLeftOutNewTenChoiceOpensTheNewTenStepWithEarlierStepsDone() throws {
        let (s, item, tile, clock) = try sessionWithASlipChoice(.leftOutNewTen, skill: "add2r")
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

    func testATapBeforeLookingOpensNoStepsAndKeepsTheHintLadder() throws {
        let s = try session(skill: "add2", new: false, seed: 4)   // the clock has not moved: a tap before looking names no place
        let item = try XCTUnwrap(s.currentItem)
        guard case .wrong(let turn?) = try s.submit(.choice((item.correctChoice + 1) % 4)) else { return XCTFail() }
        XCTAssertEqual(turn.kind, .question)
        XCTAssertEqual(turn.text, SlipLines.bundled.text(kind: item.kind, slip: .tappedBeforeLooking, rung: 1))
        XCTAssertNil(s.currentStep)
    }

    func testAnOpenedStepAnswersTheSameSlipAgainWithTheLineThatNamesItAndOffersNoOneTapChips() throws {
        let (s, item, tile, clock) = try sessionWithASlipChoice(.leftOutNewTen, skill: "add2r")
        guard case .wrong(let first?) = try s.submit(.choice(tile)) else { return XCTFail() }
        XCTAssertEqual(first.chips, [], "tiles answer a step, not reply chips")
        let step = try XCTUnwrap(s.currentStep)
        let again = try XCTUnwrap(step.question.choiceSlips.firstIndex(of: .leftOutNewTen))
        clock.advance(10)
        guard case .wrong(let second) = try s.submitStep(again) else { return XCTFail() }
        XCTAssertEqual(second.text, SlipLines.bundled.text(kind: item.kind, slip: .leftOutNewTen, rung: 2))
        XCTAssertNotEqual(second.text, first.text)
    }

    /// The first practice problem of a not-new three-digit session that takes away with both trade slips among its choices, trading only a hundred
    /// for ten tens (654 - 383) or only a ten for ones (542 - 128).
    func sessionWithATakeAway(tradingOnlyInTheTens: Bool) throws -> (SessionEngine, Item, Clock) {
        for seed in UInt64(0)..<400 {
            let clock = Clock()
            let s = try session(skill: "add3", new: false, seed: seed, clock: clock)
            clock.advance(10)   // long enough that the tap is not a tap before looking
            guard let item = s.currentItem, item.kind == "sub3", item.choiceSlips.contains(.keptTheTen), item.choiceSlips.contains(.smallerFromLarger) else { continue }
            let a = item.operands[0], b = item.operands[1]
            let onesShort = a % 10 < b % 10, tensShort = a / 10 % 10 < b / 10 % 10 + (onesShort ? 1 : 0)
            if tradingOnlyInTheTens ? (!onesShort && tensShort) : (onesShort && !tensShort) { return (s, item, clock) }
        }
        XCTFail("no seed gives such a take-away"); throw EngineError.invalidPhase
    }

    func tap(_ s: SessionEngine, _ slip: Slip, on item: Item) throws -> TutorTurn {
        let index = try XCTUnwrap(item.choiceSlips.firstIndex(of: slip))
        guard case .wrong(let turn?) = try s.submit(.choice(index)) else { throw EngineError.invalidPhase }
        return turn
    }

    func tapStep(_ s: SessionEngine, _ slip: Slip, clock: Clock) throws -> TutorTurn {
        let step = try XCTUnwrap(s.currentStep)
        let index = try XCTUnwrap(step.question.choiceSlips.firstIndex(of: slip), "\(step.question.kind) offers \(slip)")
        clock.advance(10)
        guard case .wrong(let turn) = try s.submitStep(index) else { throw EngineError.invalidPhase }
        return turn
    }

    /// 652 - 381 = 271 trades only a hundred for ten tens: 371 kept the hundred, and Bee points at the hundreds, never the tens (MDW-87).
    func testAKeptHundredIsNamedAsTheHundredsAndOpensTheHundredsStep() throws {
        let (s, item, clock) = try sessionWithATakeAway(tradingOnlyInTheTens: true)
        XCTAssertEqual(try tap(s, .keptTheTen, on: item).text, "Think about the trade. Did the hundreds go down by one hundred?", item.equation)
        let step = try XCTUnwrap(s.currentStep)
        XCTAssertEqual(step.question.kind, .hundreds)
        XCTAssertEqual(step.question.highlight, .place(.hundreds), "the lit place is the one Bee names")
        XCTAssertEqual(try tapStep(s, .keptTheTen, clock: clock).text, "You traded, but forgot the hundreds go down by one hundred.", "the same slip again names it")
    }

    /// On 652 - 381 the smaller digit came from the larger in the tens (331): Bee points at the tens and the tens' trade opens.
    func testSmallerFromLargerInTheTensIsNamedAsTheTensAndOpensTheirTrade() throws {
        let (s, item, clock) = try sessionWithATakeAway(tradingOnlyInTheTens: true)
        XCTAssertEqual(try tap(s, .smallerFromLarger, on: item).text, "Look at the tens. Can you take the bottom from the top?", item.equation)
        let step = try XCTUnwrap(s.currentStep)
        XCTAssertEqual(step.question.kind, .tradeHundred)
        XCTAssertEqual(step.question.highlight, .place(.tens))
        XCTAssertEqual(try tapStep(s, .smallerFromLarger, clock: clock).text, "You took the small number from the big one. Trade first.", "the same slip again names it")
    }

    /// A take-away that trades only a ten for ones keeps the lines Bee said before: the tens for a kept ten, the ones for smaller from larger.
    func testATenForOnesTradeKeepsTheTensAndOnesLines() throws {
        var (s, item, _) = try sessionWithATakeAway(tradingOnlyInTheTens: false)
        XCTAssertEqual(try tap(s, .keptTheTen, on: item).text, "Think about the trade. Did the tens go down by one ten?", item.equation)
        XCTAssertEqual(s.currentStep?.question.kind, .tens)
        (s, item, _) = try sessionWithATakeAway(tradingOnlyInTheTens: false)
        XCTAssertEqual(try tap(s, .smallerFromLarger, on: item).text, "Look at the ones. Can you take the bottom from the top?", item.equation)
        XCTAssertEqual(s.currentStep?.question.kind, .tradeTen)
    }

    /// The step example is the same operation and has this kind of step, whichever way the mixed skill's generator falls.
    func testTheStepExampleIsTheSameKindAndHasTheStep() throws {
        for seed in UInt64(0)..<40 {
            let s = try session(skill: "add3", new: true, seed: seed)
            guard let item = s.currentItem else { continue }
            let turn = try XCTUnwrap(s.requestHint())
            let example = try XCTUnwrap(turn.example)
            XCTAssertEqual(example.kind, item.kind)
            XCTAssertEqual(turn.walkthrough.count, 1)
            let kind = try XCTUnwrap(s.currentStep).question.kind
            XCTAssertTrue(StepList.steps(for: example).contains { $0.kind == kind }, "\(item.kind) \(kind)")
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

    /// Every line a person read, by its words, with who read it: the reviewed slip lines and the fallbacks.
    static func readLines() -> [String: String] {
        var out = FixedLines.fallbackReaders.filter { !$0.value.isEmpty }
        for line in SlipLines.bundled.lines { if let who = line.reviewed, !who.isEmpty { out[line.text] = who } }
        return out
    }

    /// The line Bee answers a wrong tile with, if it is one no person read. A worked example says no line of its own: its walkthrough plays
    /// the worked example's own words, which this check leaves alone.
    static func unreadLine(_ turn: TutorTurn, read: [String: String]) -> String? {
        if turn.kind == .workedExample, turn.text.isEmpty, !turn.walkthrough.isEmpty { return nil }
        return read[turn.text] == nil ? turn.text : nil
    }

    /// A near-miss tile is a filler with no slip line of its own; the tens step of a sum with a new ten always has one.
    func testANearMissTileOnAStepGetsTheFallbackTheCaptainRead() throws {
        let clock = Clock()
        let s = try session(skill: "add2r", new: true, clock: clock)
        while let step = s.currentStep, step.question.kind != .tens { try s.submitStep(step.question.correctChoice) }
        let step = try XCTUnwrap(s.currentStep)
        let tile = try XCTUnwrap(step.question.choiceSlips.firstIndex(of: .nearMiss))
        clock.advance(10)
        guard case .wrong(let turn) = try s.submitStep(tile) else { return XCTFail("a near-miss tile was taken as right") }
        XCTAssertEqual(turn.kind, .question)
        XCTAssertEqual(turn.text, FixedLines.stepSlipFallback)
        XCTAssertEqual(FixedLines.fallbackReaders[turn.text], "captain", "the captain read the words Bee says")
    }

    /// The plan's rule that Bee answers every wrong tap with a line a person reviewed, on every step of every bigger skill.
    /// Each wrong tile is tapped three times slowly, so each slip gets its first line, its second line and then the worked step,
    /// and twice with no time to look, which gets the look-first lines.
    func testBeeAnswersEveryWrongTileOnAStepWithALineAPersonRead() throws {
        let read = Self.readLines()
        var unread: [String: String] = [:]
        for skill in ["add2", "add2r", "sub2", "sub2r", "add3"] {
            for seed in UInt64(0)..<30 {
                let clock = Clock()
                let s = try session(skill: skill, new: true, seed: seed, clock: clock)
                var steps = 0
                while let step = s.currentStep, steps < 20 {
                    steps += 1
                    let item = try XCTUnwrap(s.currentItem)
                    let q = step.question
                    let wrongs = q.choices.indices.filter { $0 != q.correctChoice }
                    func hear(_ tile: Int) throws {
                        guard case .wrong(let turn) = try s.submitStep(tile) else { return XCTFail("a wrong tile on \(item.equation) was taken as right") }
                        if let line = Self.unreadLine(turn, read: read) { unread[line] = "\(item.equation), \(q.kind), tile \(q.choices[tile])" }
                    }
                    for tile in wrongs { for _ in 0..<3 { clock.advance(10); try hear(tile) } }
                    for _ in 0..<2 { try hear(wrongs[0]) }
                    try s.submitStep(q.correctChoice)
                }
                XCTAssertGreaterThan(steps, 0, "\(skill) at seed \(seed) starts in steps")
            }
        }
        XCTAssertEqual(unread, [:], "lines Bee answers a wrong tile on a step with that no person read, with where she says them")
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

    /// A clock that moves a little on every read, as the real one does.
    func testAStepWalkLeavesNoAnswerTimeInTheProfile() throws {
        var ticks = 0.0
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let g = try SkillGraph.loadBundled()
        var records: [String: SkillRecord] = [:]
        for sk in g.skills where sk.id != "add2r" { records[sk.id] = SkillRecord(state: .passedAlone, lastCheck: base, reviewDue: base.addingTimeInterval(30 * 86_400)) }
        let s = try SessionEngine(skill: g.skill("add2r")!, graph: g, profile: ChildProfile(nickname: "T", records: records), seed: 7,
                                  now: { ticks += 0.000_01; return base.addingTimeInterval(ticks) })
        try s.begin(); try s.finishTeach()
        while s.currentStep != nil { try answerRight(s) }
        XCTAssertEqual(s.profile.answerSeconds["add2Regroup"] ?? [], [], "a walk is not a one-tap time")
    }
}
