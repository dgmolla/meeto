import XCTest
@testable import MeadowEngine

final class EngineTests: XCTestCase {
    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }

    func makeSession(skill id: String = "make10", profile: ChildProfile? = nil, seed: UInt64 = 42,
                     policy: TutorPolicy = ScriptedFallbackPolicy(), warmUp: Int = 0) throws -> SessionEngine {
        let g = try graph()
        let p = profile ?? ChildProfile(nickname: "Test", records: [
            "count20": SkillRecord(state: .passedAlone),
            "parts5": SkillRecord(state: .passedAlone, lastCheck: Date()),
            "make10": SkillRecord(state: .current, lastCheck: Date()),
        ])
        var config = SessionConfig()
        config.maxWarmUpItems = warmUp
        return try SessionEngine(skill: g.skill(id)!, graph: g, profile: p, config: config, policy: policy, seed: seed)
    }

    func wrongAnswer(for item: Item) -> Answer {
        switch item.type {
        case .multipleChoice: return .choice((item.correctChoice + 1) % item.choices.count)
        case .workspaceTap: return .tapped(item.target + 1)
        }
    }
    func rightAnswer(for item: Item) -> Answer {
        switch item.type {
        case .multipleChoice: return .choice(item.correctChoice)
        case .workspaceTap: return .tapped(item.target)
        }
    }

    // MARK: Content and determinism

    func testBundledContentLoadsAsData() throws {
        let g = try graph()
        XCTAssertEqual(g.skills.map(\.id), ["count20", "parts5", "make10", "compare", "add10", "sub10", "add20", "sub20", "place1", "add2", "sub2", "add2r", "sub2r", "place2", "add3"])
        XCTAssertTrue(g.skills.allSatisfy { $0.draft == true }, "the nodes are the draft map")
        XCTAssertEqual(g.skill("make10")?.prerequisites, ["parts5"])
    }

    func testGenerationIsSeededAndRepeatable() throws {
        for skill in try graph().skills {
            let a = try (0..<5).map { try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: $0, seed: 7) }
            let b = try (0..<5).map { try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: $0, seed: 7) }
            XCTAssertEqual(a, b)
        }
    }

    func testCheckingIsDeterministicForEveryItemType() throws {
        for skill in try graph().skills {
            for i in 0..<20 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: i, seed: UInt64(i))
                XCTAssertTrue(item.check(rightAnswer(for: item)))
                XCTAssertFalse(item.check(wrongAnswer(for: item)))
                if item.type == .multipleChoice {
                    XCTAssertEqual(item.choices[item.correctChoice], item.target)
                    XCTAssertEqual(Set(item.choices).count, item.choices.count, "choices are distinct")
                }
            }
        }
    }

    // MARK: Hint ladder and the tutor seam

    func testWrongAnswerNeverShowsTheSolutionAndLaddersInOrder() throws {
        let s = try makeSession(seed: 1)
        try s.begin()
        XCTAssertEqual(s.phase, .practice)
        let item = s.currentItem!
        var kinds: [TurnKind] = []
        for _ in 0..<4 {
            guard case .wrong(let turn?) = try s.submit(wrongAnswer(for: item)) else { return XCTFail("expected a tutor turn") }
            kinds.append(turn.kind)
            XCTAssertEqual(s.currentItem, item, "the kid retries the same item")
        }
        XCTAssertEqual(kinds, [.question, .question, .workedExample, .workedExample])
        XCTAssertEqual(try s.submit(rightAnswer(for: item)), .correct)
        XCTAssertNotEqual(s.currentItem, item)
    }

    func testScriptedTurnsNeverStateTheAnswerAcrossManySeeds() throws {
        for skill in try graph().skills {
            for seed in 0..<200 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: 0, seed: UInt64(seed))
                let example = try ItemGenerators.nearby(of: item, generator: skill.generator, seed: UInt64(seed))
                XCTAssertNotEqual(example.target, item.target)
                XCTAssertFalse(example.allNumbers.contains(item.target), "\(skill.id) seed \(seed): the example shows the answer")
                var prior: [TutorTurn] = []
                for _ in 0..<4 {
                    let ctx = TutorContext(item: item, skillName: skill.kidName, attempts: [], priorTurns: prior, nearbyExample: example, doNotState: item.answerText)
                    let turn = ScriptedFallbackPolicy().nextTurn(for: ctx)
                    XCTAssertTrue(TutorGuard.isSafe(turn, answer: item.answerText), "\(skill.id) seed \(seed) answer \(item.answerText) filled \(item.workspace.filled) example \(example.workspace.filled)/\(example.target): \(turn.text)")
                    prior.append(turn)
                }
            }
        }
    }

    struct LeakyPolicy: TutorPolicy {
        func nextTurn(for context: TutorContext) -> TutorTurn {
            TutorTurn(kind: .question, text: "The answer is \(context.doNotState).", chips: [])
        }
    }
    struct WordLeakyPolicy: TutorPolicy {
        func nextTurn(for context: TutorContext) -> TutorTurn {
            let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]
            return TutorTurn(kind: .question, text: "It is \(words[Int(context.doNotState)!]).", chips: [])
        }
    }

    func testGuardReplacesATurnThatStatesTheAnswer() throws {
        for policy in [LeakyPolicy() as TutorPolicy, WordLeakyPolicy()] {
            let s = try makeSession(policy: policy)
            try s.begin()
            let item = s.currentItem!
            guard case .wrong(let turn?) = try s.submit(wrongAnswer(for: item)) else { return XCTFail() }
            XCTAssertFalse(TutorGuard.statesAnswer(turn.text, answer: item.answerText))
            XCTAssertEqual(turn.text, ScriptedFallbackPolicy().nextTurn(for: TutorContext(item: item, skillName: "", attempts: [], priorTurns: [], nearbyExample: item, doNotState: item.answerText)).text)
        }
    }

    func testTutorContextCarriesAttemptsAndPriorTurnsAndTheConstraint() throws {
        final class Spy: TutorPolicy {
            var seen: [TutorContext] = []
            func nextTurn(for context: TutorContext) -> TutorTurn {
                seen.append(context)
                return ScriptedFallbackPolicy().nextTurn(for: context)
            }
        }
        let spy = Spy()
        let s = try makeSession(policy: spy)
        try s.begin()
        let item = s.currentItem!
        _ = try s.submit(wrongAnswer(for: item))
        _ = try s.submit(wrongAnswer(for: item))
        XCTAssertEqual(spy.seen.count, 2)
        XCTAssertEqual(spy.seen[1].attempts.count, 2)
        XCTAssertEqual(spy.seen[1].priorTurns.count, 1)
        XCTAssertEqual(spy.seen[1].doNotState, item.answerText)
        XCTAssertEqual(spy.seen[1].item, item)
    }

    // MARK: Session

    func testSixPartsInOrderAndNoHintInTheDoItAloneCheck() throws {
        let g = try graph()
        // parts5 is current and new, and count20 is passed: warm-up and teach both appear.
        let session = try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: PlacementStub.synthetic(), seed: 3)
        var order: [SessionPhase] = [session.phase]
        try session.begin()
        order.append(session.phase)
        while session.phase == .warmUp { try session.submit(rightAnswer(for: session.currentItem!)) }
        order.append(session.phase)
        XCTAssertNotNil(session.teachExample)
        try session.finishTeach()
        order.append(session.phase)
        while session.phase == .practice { try session.submit(rightAnswer(for: session.currentItem!)) }
        order.append(session.phase)
        XCTAssertFalse(session.hintAvailable, "no hint button in the do-it-alone check")
        XCTAssertNil(try session.requestHint())
        XCTAssertEqual(try session.submit(wrongAnswer(for: session.currentItem!)), .wrong(nil))
        while session.phase == .doItAlone { try session.submit(rightAnswer(for: session.currentItem!)) }
        order.append(session.phase)
        XCTAssertEqual(order, [.open, .warmUp, .teach, .practice, .doItAlone, .close])
    }

    func testTeachOnlyWhenTheSkillIsNew() throws {
        XCTAssertNil(try makeSession().teachExample)
        let g = try graph()
        let fresh = ChildProfile(nickname: "N", records: ["parts5": SkillRecord(state: .current)])
        XCTAssertNotNil(try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: fresh, seed: 1).teachExample)
    }

    func runWholeSession(_ s: SessionEngine, checkAnswers: (Item) -> Answer) throws {
        try s.begin()
        if s.phase == .teach { try s.finishTeach() }
        while s.phase != .close {
            let item = s.currentItem!
            switch s.phase {
            case .doItAlone: try s.submit(checkAnswers(item))
            default: try s.submit(rightAnswer(for: item))
            }
            if s.phase == .teach { try s.finishTeach() }
        }
    }

    func testPassingTheCheckMakesPassedAloneAndWritesAParentSentence() throws {
        let s = try makeSession()
        try runWholeSession(s) { self.rightAnswer(for: $0) }
        XCTAssertEqual(s.phase, .close)
        XCTAssertTrue(s.summary!.passedAlone)
        XCTAssertEqual(s.profile.records["make10"]?.state, .passedAlone)
        XCTAssertTrue(s.summary!.parentSentence.hasSuffix("passed Make 10 on their own."))
        XCTAssertEqual(s.profile.streak, 1)
    }

    func testMissingTheCheckStaysOnTheSkillWithNoStreakPenalty() throws {
        var p = ChildProfile(nickname: "N", records: [
            "count20": SkillRecord(state: .passedAlone), "parts5": SkillRecord(state: .passedAlone, lastCheck: Date()),
            "make10": SkillRecord(state: .current, lastCheck: Date())], streak: 4,
            lastStreakDay: Rewards.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: Date())!))
        let s = try makeSession(profile: p)
        try runWholeSession(s) { self.wrongAnswer(for: $0) }
        XCTAssertFalse(s.summary!.passedAlone)
        XCTAssertEqual(s.profile.records["make10"]?.state, .current)
        XCTAssertEqual(s.profile.streak, 5, "finishing counts, a miss costs nothing")
        XCTAssertTrue(s.summary!.parentSentence.contains("still working on Make 10"))
    }

    func testProgressIsCountedInProblems() throws {
        let s = try makeSession()
        try s.begin()
        XCTAssertEqual(s.completed, 0)
        let total = s.totalCount
        XCTAssertGreaterThan(total, 0)
        try s.submit(rightAnswer(for: s.currentItem!))
        XCTAssertEqual(s.completed, 1)
    }

    // MARK: Skill graph

    func testAnUncheckedSkillIsNeverShownAsPassed() throws {
        let g = try graph()
        let empty = ChildProfile(nickname: "N")
        XCTAssertEqual(g.state(of: "count20", in: empty), .notChecked)
        XCTAssertEqual(g.state(of: "make10", in: empty), .locked)
        for skill in g.skills { XCTAssertFalse(g.state(of: skill.id, in: empty).countsAsPassed) }
    }

    func testColdRecallPromotesAndAFailedOneMovesTheSkillBackWithoutLoss() throws {
        var p = PlacementStub.synthetic()
        p.recordColdRecall(skillId: "count20", correct: true)
        XCTAssertEqual(p.records["count20"]?.state, .mastered)
        p.recordColdRecall(skillId: "count20", correct: false)
        XCTAssertEqual(p.records["count20"]?.state, .current)
        p.recordColdRecall(skillId: "make10", correct: true)
        XCTAssertNil(p.records["make10"], "an unchecked skill cannot be mastered by a recall check")
    }

    func testTodaySkillIsTheFirstCurrentOne() throws {
        let g = try graph()
        XCTAssertEqual(g.todaySkill(for: PlacementStub.synthetic())?.id, "parts5")
        XCTAssertNil(g.todaySkill(for: ChildProfile(nickname: "N")))
    }

    func testProfileRoundTripsAsJSON() throws {
        let p = PlacementStub.synthetic()
        let data = try JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(ChildProfile.self, from: data), p)
    }

    func testCheckItemsAreFreshAndDistinctFromPractice() throws {
        let g = try graph()
        for seed in 0..<100 {
            let s = try SessionEngine(skill: g.skill("make10")!, graph: g, profile: PlacementStub.synthetic(), seed: UInt64(seed))
            try s.begin()
            if s.phase == .warmUp { while s.phase == .warmUp { try s.submit(rightAnswer(for: s.currentItem!)) } }
            if s.phase == .teach { try s.finishTeach() }
            var practice: [String] = []
            while s.phase == .practice { practice.append(s.currentItem!.equation); try s.submit(rightAnswer(for: s.currentItem!)) }
            var check: [String] = []
            while s.phase == .doItAlone { check.append(s.currentItem!.equation); try s.submit(rightAnswer(for: s.currentItem!)) }
            XCTAssertTrue(Set(practice).isDisjoint(with: check), "seed \(seed)")
            XCTAssertEqual(Set(check).count, check.count, "seed \(seed)")
        }
    }

    func testTeachAppearsAgainAfterAMissedCheckButNotAfterAPass() throws {
        let missed = try makeSession()
        try runWholeSession(missed) { self.wrongAnswer(for: $0) }
        XCTAssertEqual(missed.profile.records["make10"]?.shaky, true)
        let g = try graph()
        let next = try SessionEngine(skill: g.skill("make10")!, graph: g, profile: missed.profile, seed: 9)
        XCTAssertNotNil(next.teachExample, "teach again for a skill that was shaky")

        let passed = try makeSession()
        try runWholeSession(passed) { self.rightAnswer(for: $0) }
        XCTAssertEqual(passed.profile.records["make10"]?.shaky, false)
        XCTAssertNil(try SessionEngine(skill: g.skill("make10")!, graph: g, profile: passed.profile, seed: 9).teachExample)
    }

    func testAProfileSavedBeforeTheShakyFieldStillDecodes() throws {
        let json = #"{"nickname":"N","streak":0,"records":{"parts5":{"state":"current"}}}"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(ChildProfile.self, from: json)
        XCTAssertEqual(p.records["parts5"]?.shaky, false)
    }

    func testPassingAddsTheNextStepAndAMissDoesNot() throws {
        let g = try graph()
        let start = PlacementStub.synthetic()   // count20 passed, parts5 current, make10 not checked
        let passed = try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: start, seed: 4)
        try runWholeSession(passed) { self.rightAnswer(for: $0) }
        XCTAssertEqual(passed.profile.records["make10"]?.state, .current)
        XCTAssertEqual(g.todaySkill(for: passed.profile)?.id, "make10")

        let missed = try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: start, seed: 4)
        try runWholeSession(missed) { self.wrongAnswer(for: $0) }
        XCTAssertNil(missed.profile.records["make10"])
        XCTAssertEqual(g.todaySkill(for: missed.profile)?.id, "parts5")
    }

    func testFinishingTwiceInOneDayCountsTheStreakOnce() throws {
        let g = try graph()
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        func session(_ profile: ChildProfile, now: Date) throws -> SessionEngine {
            try SessionEngine(skill: g.skill("make10")!, graph: g, profile: profile, seed: 2, now: { now })
        }
        let base = ChildProfile(nickname: "N", records: ["count20": SkillRecord(state: .passedAlone), "parts5": SkillRecord(state: .passedAlone, lastCheck: day), "make10": SkillRecord(state: .current, lastCheck: day)])
        let first = try session(base, now: day)
        try runWholeSession(first) { self.rightAnswer(for: $0) }
        XCTAssertEqual(first.profile.streak, 1)
        let second = try session(first.profile, now: day.addingTimeInterval(3600))
        try runWholeSession(second) { self.rightAnswer(for: $0) }
        XCTAssertEqual(second.profile.streak, 1, "same day")
        let nextDay = try session(second.profile, now: day.addingTimeInterval(86_400 * 1.5))
        try runWholeSession(nextDay) { self.rightAnswer(for: $0) }
        XCTAssertEqual(nextDay.profile.streak, 2)
    }

    // MARK: Content validation

    private func skill(_ id: String, _ pre: [String] = []) -> Skill {
        Skill(id: id, kidName: id, parentName: id, prerequisites: pre, itemTypes: [.multipleChoice], generator: "makeTen", doItAlone: DoItAloneSpec(items: 3, required: 3), draft: nil, parentTip: nil)
    }

    func testBundledGraphIsValid() throws { try graph().validate() }

    func testValidationRejectsDuplicatesUnknownPrerequisitesAndCycles() throws {
        XCTAssertThrowsError(try SkillGraph(skills: [skill("a"), skill("a")]).validate())
        XCTAssertThrowsError(try SkillGraph(skills: [skill("a", ["zzz"])]).validate())
        XCTAssertThrowsError(try SkillGraph(skills: [skill("a", ["b"]), skill("b", ["a"])]).validate())
        XCTAssertNoThrow(try SkillGraph(skills: [skill("a"), skill("b", ["a"]), skill("c", ["a", "b"])]).validate())
    }

    // MARK: Profiles (up to three, local, nickname and age guess only)

    func testProfileBookAllowsThreeAndNoMore() throws {
        var book = ProfileBook()
        for n in ["Maya", "Leo", "Ana"] { try book.add(nickname: n, ageGuess: 7) }
        XCTAssertFalse(book.canAdd)
        XCTAssertThrowsError(try book.add(nickname: "Zed", ageGuess: 7)) { XCTAssertEqual($0 as? ProfileBook.BookError, .full) }
        XCTAssertEqual(book.profiles.count, 3)
        XCTAssertEqual(book.active?.nickname, "Maya", "the first profile is active")
    }

    func testProfileBookValidatesNicknameAndAge() throws {
        var book = ProfileBook()
        XCTAssertThrowsError(try book.add(nickname: "   ", ageGuess: 7))
        XCTAssertThrowsError(try book.add(nickname: String(repeating: "a", count: 21), ageGuess: 7))
        XCTAssertThrowsError(try book.add(nickname: "Maya", ageGuess: 2))
        XCTAssertThrowsError(try book.add(nickname: "Maya", ageGuess: 40))
        XCTAssertEqual(try book.add(nickname: "  Maya  ", ageGuess: nil).nickname, "Maya", "trimmed; the age guess is optional")
    }

    func testProfileBookSelectRemoveAndUpdate() throws {
        var book = ProfileBook()
        let a = try book.add(nickname: "A", ageGuess: 6)
        let b = try book.add(nickname: "B", ageGuess: 8)
        try book.select(id: b.id)
        XCTAssertEqual(book.active?.nickname, "B")
        var changed = b; changed.streak = 3
        try book.update(changed)
        XCTAssertEqual(book.active?.streak, 3)
        try book.remove(id: b.id)
        XCTAssertEqual(book.active?.id, a.id, "removing the active profile falls back to another")
        XCTAssertThrowsError(try book.select(id: "nope"))
    }

    func testProfilesKeepTheirOwnProgress() throws {
        var book = ProfileBook()
        let a = try book.add(nickname: "A", ageGuess: 6, records: ["count20": SkillRecord(state: .passedAlone)])
        let b = try book.add(nickname: "B", ageGuess: 8)
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertEqual(book.profiles[0].records["count20"]?.state, .passedAlone)
        XCTAssertTrue(book.profiles[1].records.isEmpty)
        let data = try JSONEncoder().encode(book)
        XCTAssertEqual(try JSONDecoder().decode(ProfileBook.self, from: data), book)
    }

    func testOldSingleProfileStillDecodesWithAnIdAndNoAge() throws {
        let json = #"{"nickname":"N","streak":2,"records":{}}"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(ChildProfile.self, from: json)
        XCTAssertFalse(p.id.isEmpty); XCTAssertNil(p.ageGuess); XCTAssertEqual(p.streak, 2)
    }

    // MARK: v1 facts within 20

    func testGeneratedArithmeticIsCorrectForEveryKind() throws {
        for skill in try graph().skills {
            for i in 0..<120 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: i, seed: UInt64(i) &* 31)
                let nums = item.equation.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
                switch item.kind {
                case "addWithin10", "addMakeTen":
                    XCTAssertEqual(nums[0] + nums[1], item.target, item.equation)
                    XCTAssertEqual(item.workspace.groups, [nums[0], nums[1]])
                    if item.kind == "addMakeTen" { XCTAssertTrue(item.target > 10 && item.target <= 20, item.equation) } else { XCTAssertTrue(item.target <= 10, item.equation) }
                case "subtractWithin10", "subtractWithin20":
                    XCTAssertEqual(nums[0] - nums[1], item.target, item.equation)
                    XCTAssertTrue(item.workspace.takeAway)
                    XCTAssertGreaterThanOrEqual(item.target, 0)
                    if item.kind == "subtractWithin10" { XCTAssertTrue(nums[0] <= 10) } else { XCTAssertTrue(nums[0] > 10 && nums[0] <= 20) }
                case "compareMore", "compareLess":
                    XCTAssertNotEqual(nums[0], nums[1])
                    XCTAssertEqual(item.target, item.kind == "compareMore" ? max(nums[0], nums[1]) : min(nums[0], nums[1]))
                    XCTAssertEqual(Set(item.choices), Set(nums))
                case "add2", "add2Regroup":
                    XCTAssertEqual(nums[0] + nums[1], item.target, item.equation)
                    XCTAssertTrue(item.target <= 99)
                    let carries = nums[0] % 10 + nums[1] % 10 >= 10
                    XCTAssertEqual(carries, item.kind == "add2Regroup", item.equation)
                    XCTAssertEqual(item.workspace.blocks, [nums[0], nums[1]])
                case "sub2", "sub2Regroup":
                    XCTAssertEqual(nums[0] - nums[1], item.target, item.equation)
                    XCTAssertGreaterThan(item.target, 0)
                    let borrows = nums[0] % 10 < nums[1] % 10
                    XCTAssertEqual(borrows, item.kind == "sub2Regroup", item.equation)
                case "tensDigit":
                    XCTAssertEqual(nums[0] / 10, item.target)
                case "onesDigit":
                    XCTAssertEqual(nums[0] % 10, item.target)
                default: break
                }
            }
        }
    }

    /// A safe worked example must exist for every skill across many seeds, so a session never fails to teach.
    func testANearbyExampleExistsForEverySkillAcrossManySeeds() throws {
        for skill in try graph().skills {
            for seed in UInt64(1)...1500 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: Int(seed % 12), seed: seed)
                let example = try ItemGenerators.nearby(of: item, generator: skill.generator, seed: seed)
                XCTAssertFalse(example.allNumbers.contains(item.target), "\(skill.id) seed \(seed)")
            }
        }
    }

    func testEveryNewKindHasAuthoredHintsAtEveryRung() throws {
        for skill in try graph().skills {
            let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: 0, seed: 3)
            let example = try ItemGenerators.nearby(of: item, generator: skill.generator, seed: 3)
            var prior: [TutorTurn] = []
            var kinds: [TurnKind] = []
            for _ in 0..<3 {
                let turn = ScriptedFallbackPolicy().nextTurn(for: TutorContext(item: item, skillName: skill.kidName, attempts: [], priorTurns: prior, nearbyExample: example, doNotState: item.answerText))
                XCTAssertFalse(turn.text.isEmpty); XCTAssertFalse(turn.chips.isEmpty)
                kinds.append(turn.kind); prior.append(turn)
            }
            XCTAssertEqual(kinds, [.question, .question, .workedExample], skill.id)
        }
    }

    func testThreeDigitItemsAreCorrectAndKeepTheirBounds() throws {
        var kinds = Set<String>()
        for seed in UInt64(1)...400 {
            let item = try ItemGenerators.make(generator: "threeDigit", skillId: "add3", index: 0, seed: seed)
            kinds.insert(item.kind)
            let o = item.operands
            if item.kind == "add3" {
                XCTAssertEqual(item.target, o[0] + o[1]); XCTAssertLessThanOrEqual(item.target, 999)
            } else {
                XCTAssertEqual(item.kind, "sub3"); XCTAssertEqual(item.target, o[0] - o[1]); XCTAssertGreaterThan(item.target, 0)
            }
            XCTAssertEqual(item.choices.count, 4); XCTAssertEqual(Set(item.choices).count, 4)
            XCTAssertEqual(item.choices[item.correctChoice], item.target)
            let p = try ItemGenerators.make(generator: "placeValue3", skillId: "place2", index: 0, seed: seed)
            let n = p.operands[0]
            let expected = p.kind == "hundredsDigit" ? n / 100 : (p.kind == "tens3Digit" ? n / 10 % 10 : n % 10)
            XCTAssertEqual(p.target, expected); XCTAssertEqual(p.choices[p.correctChoice], expected)
            XCTAssertEqual(Set([n / 100, n / 10 % 10, n % 10]).count, 3, "distinct digits so a digit cannot be mistaken for another place")
        }
        XCTAssertEqual(kinds, ["add3", "sub3"], "the skill mixes adding and taking away")
    }

    /// Every number a worked example states is in allNumbers, so the example cannot show the answer.
    func testThreeDigitWorkedExamplesNeverStateTheAnswer() throws {
        for (skill, gen) in [("place2", "placeValue3"), ("add3", "threeDigit")] {
            for seed in UInt64(1)...600 {
                let item = try ItemGenerators.make(generator: gen, skillId: skill, index: Int(seed % 12), seed: seed)
                let example = try ItemGenerators.nearby(of: item, generator: gen, seed: seed)
                let turn = ScriptedFallbackPolicy().nextTurn(for: TutorContext(item: item, skillName: skill, attempts: [], priorTurns: [], nearbyExample: example, doNotState: item.answerText))
                XCTAssertFalse(turn.text.isEmpty)
                let worked = ScriptedFallbackPolicy().nextTurn(for: TutorContext(item: item, skillName: skill, attempts: [], priorTurns: [turn, turn], nearbyExample: example, doNotState: item.answerText))
                let numbers = worked.text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
                XCTAssertFalse(numbers.contains(item.target), "\(skill) seed \(seed): \(worked.text)")
            }
        }
    }

    func testEveryGeneratorIsKnownAndEverySkillRuns() throws {
        for skill in try graph().skills {
            XCTAssertTrue(ItemGenerators.known.contains(skill.generator), skill.id)
            let s = try SessionEngine(skill: skill, graph: try graph(), profile: ChildProfile(nickname: "N", records: skill.prerequisites.reduce(into: [String: SkillRecord]()) { $0[$1] = SkillRecord(state: .passedAlone) }.merging([skill.id: SkillRecord(state: .current)]) { a, _ in a }), seed: 1)
            try runWholeSession(s) { self.rightAnswer(for: $0) }
            XCTAssertTrue(s.summary!.passedAlone, skill.id)
        }
    }
}
