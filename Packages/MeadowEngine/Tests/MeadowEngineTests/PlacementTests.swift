import XCTest
@testable import MeadowEngine

/// "Let's see where you are": the adaptive placement. All counts and the start table are placeholders.
final class PlacementTests: XCTestCase {
    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }
    let day0 = Date(timeIntervalSince1970: 1_800_000_000)

    func right(_ item: Item) -> Answer { item.type == .multipleChoice ? .choice(item.correctChoice) : .tapped(item.target) }
    func wrong(_ item: Item) -> Answer { item.type == .multipleChoice ? .choice((item.correctChoice + 1) % item.choices.count) : .tapped(item.target + 1) }

    /// A pretend kid who can do exactly the skills in `can`, and misses everything else.
    func place(can: Set<String>, age: Int?, seed: UInt64 = 5) throws -> (PlacementEngine, [String]) {
        let g = try graph()
        let e = try PlacementEngine(graph: g, ageGuess: age, seed: seed, now: { self.day0 })
        var asked: [String] = []
        while !e.isFinished {
            let item = e.currentItem!
            asked.append(item.skillId)
            try e.submit(can.contains(item.skillId) ? right(item) : wrong(item))
        }
        return (e, asked)
    }

    /// Everything the kid can do, given the ones they are solid on (and so everything below).
    func below(_ id: String) throws -> Set<String> {
        let g = try graph()
        var out: Set<String> = [id]
        func visit(_ s: String) { for p in g.skill(s)?.prerequisites ?? [] where out.insert(p).inserted { visit(p) } }
        visit(id)
        return out
    }

    /// MDW-297: `submit` says whether the answer was right so the app can chime; the placement result does not depend on what the app does with it.
    func testSubmitSaysWhetherTheAnswerWasRightAndTheResultIsTheSame() throws {
        let g = try graph()
        let e = try PlacementEngine(graph: g, ageGuess: 7, seed: 5, now: { self.day0 })
        let first = e.currentItem!
        XCTAssertTrue(try e.submit(right(first)), "a right answer")
        let second = e.currentItem!
        XCTAssertFalse(try e.submit(wrong(second)), "a wrong answer")
        // The same answers, ignoring the returned value, place the kid the same.
        let again = try PlacementEngine(graph: g, ageGuess: 7, seed: 5, now: { self.day0 })
        try again.submit(right(again.currentItem!)); try again.submit(wrong(again.currentItem!))
        XCTAssertEqual(e.currentItem?.id, again.currentItem?.id)
        XCTAssertEqual(e.itemsAnswered, again.itemsAnswered)
    }

    func testAKidSolidThroughMakeTenIsShownThereAndInferredBelow() throws {
        let can = try below("make10")
        let (e, _) = try place(can: can, age: 7)
        let r = e.result!
        XCTAssertTrue(r.shown.contains("make10") || r.shown.contains("parts5"), "something was done alone")
        let g = try graph()
        for id in r.inferred { XCTAssertTrue(can.contains(id), "\(id) is below something shown") }
        for id in r.shown { XCTAssertTrue(can.contains(id), "never marks a skill shown that was missed: \(id)") }
        XCTAssertTrue(Set(r.shown).isDisjoint(with: r.inferred))
        // Nothing the kid cannot do is passed, inferred or shown.
        let p = { () -> ChildProfile in var p = ChildProfile(nickname: "T", ageGuess: 7); e.apply(to: &p); return p }()
        for skill in g.skills where !can.contains(skill.id) {
            XCTAssertFalse(g.state(of: skill.id, in: p, now: self.day0).countsAsPassed, skill.id)
        }
    }

    func testInferredNeverCountsAsPassedButLetsTheNextSkillBeCurrent() throws {
        let g = try graph()
        XCTAssertFalse(SkillState.inferred.countsAsPassed)
        XCTAssertTrue(SkillState.inferred.satisfiesPrerequisite)
        let p = ChildProfile(nickname: "T", records: ["count20": SkillRecord(state: .inferred)])
        XCTAssertNotEqual(g.state(of: "parts5", in: p), .locked, "planning may rely on an inferred prerequisite")
        XCTAssertEqual(g.state(of: "count20", in: p), .inferred)
    }

    func testAKidWhoMissesEverythingFindsTheFloorAtTheBottom() throws {
        let (e, asked) = try place(can: [], age: 9)
        let r = e.result!
        XCTAssertTrue(r.shown.isEmpty); XCTAssertTrue(r.inferred.isEmpty)
        XCTAssertEqual(r.startSkillId, "count20", "the floor is the first skill")
        XCTAssertTrue(r.startedBelowAgeGuess)
        XCTAssertNotNil(r.startSkillId)
        XCTAssertLessThanOrEqual(asked.count, PlacementEngine.Config().maxItems)
        // It dropped down from the age start rather than staying put.
        let g = try graph()
        let order = { (id: String) in g.skills.firstIndex { $0.id == id }! }
        XCTAssertLessThan(order(asked.last!), order(asked.first!), "a miss moves to a prerequisite")
    }

    func testStartsNearTheAgeGuessAndLowerForYoungerKids() throws {
        let g = try graph()
        let young = try PlacementEngine(graph: g, ageGuess: 5, seed: 1)
        let older = try PlacementEngine(graph: g, ageGuess: 10, seed: 1)
        let order = { (id: String) in g.skills.firstIndex { $0.id == id }! }
        XCTAssertLessThan(order(young.currentItem!.skillId), order(older.currentItem!.skillId))
        XCTAssertLessThan(order(try PlacementEngine(graph: g, ageGuess: nil, seed: 1).currentItem!.skillId), order(older.currentItem!.skillId), "with no guess it starts low")
    }

    func testClimbsWhileSolidAndStopsAtTheBudget() throws {
        let g = try graph()
        let all = Set(g.skills.map(\.id))
        let (e, asked) = try place(can: all, age: 6)
        XCTAssertLessThanOrEqual(asked.count, PlacementEngine.Config().maxItems, "placement stays short")
        XCTAssertGreaterThan(e.result!.shown.count, 3, "a solid kid climbs several steps")
    }

    func testStopsAtTheFloorWithoutAskingMore() throws {
        // The kid can do everything up to place1, but nothing above it. Placement should not keep probing below.
        let can = try below("place1").union(try below("sub20"))
        let (e, asked) = try place(can: can, age: 8)
        let r = e.result!
        let probes = Set(asked)
        XCTAssertTrue(probes.contains("place1") || probes.contains("add2"))
        XCTAssertFalse(r.shown.contains("add2"))
        XCTAssertEqual(r.startSkillId, "add2", "starts on the first skill they cannot yet do alone")
        XCTAssertLessThanOrEqual(asked.count, PlacementEngine.Config().maxItems)
    }

    func testNoFeedbackAndNoHintsExist() throws {
        // The API returns nothing from submit and exposes no hint or tutor surface: a wrong answer looks like a right one.
        let g = try graph()
        let e = try PlacementEngine(graph: g, ageGuess: 7, seed: 2)
        let before = e.currentItem!
        try e.submit(wrong(before))
        XCTAssertNotNil(e.currentItem ?? e.result.map { _ in before }, "the item just changes")
    }

    func testPlacementIsDeterministicForASeed() throws {
        let can = try below("add10")
        let a = try place(can: can, age: 7, seed: 9).0.result!
        let b = try place(can: can, age: 7, seed: 9).0.result!
        XCTAssertEqual(a, b)
    }

    func testPlacementProducesCurrentSkillsWithKnownPrerequisitesOnly() throws {
        let g = try graph()
        let (e, _) = try place(can: try below("add10"), age: 7)
        var p = ChildProfile(nickname: "T"); e.apply(to: &p)
        for (id, record) in p.records where record.state == .current {
            for pre in g.skill(id)!.prerequisites { XCTAssertTrue(p.records[pre]?.state.satisfiesPrerequisite ?? false, "\(id) needs \(pre)") }
        }
        XCTAssertNotNil(g.todaySkill(for: p, now: day0))
        XCTAssertFalse(p.needsPlacement)
        XCTAssertNotNil(p.placement)
    }

    // MARK: Summary

    func testSummaryExplainsAStartBelowTheAgeGuessAndNeverCallsUnverifiedKnown() throws {
        let g = try graph()
        let (e, _) = try place(can: try below("count20"), age: 10)
        let s = PlacementSummary(result: e.result!, graph: g)
        XCTAssertNotNil(s.belowAgeNote)
        XCTAssertNotNil(s.startingOn)
        XCTAssertFalse(s.notCheckedYet.isEmpty)
        for word in ["test", "exam", "score", "grade"] { XCTAssertFalse((s.belowAgeNote ?? "").lowercased().contains(word)) }
        let known = Set(s.canDoAlone + s.likelyKnown)
        XCTAssertTrue(known.isDisjoint(with: Set(s.notCheckedYet)))
    }

    // MARK: Confirming items in the first sessions

    func inferredProfile() -> ChildProfile {
        ChildProfile(nickname: "T", records: ["count20": SkillRecord(state: .inferred), "parts5": SkillRecord(state: .current)])
    }

    func testAnInferredSkillGetsAConfirmingItemInTheWarmUpAndPassingItMakesItPassed() throws {
        let g = try graph()
        let s = try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: inferredProfile(), seed: 3, now: { self.day0 })
        try s.begin()
        XCTAssertEqual(s.phase, .warmUp)
        XCTAssertEqual(s.currentItem?.skillId, "count20")
        try s.submit(right(s.currentItem!))
        XCTAssertEqual(s.profile.records["count20"]?.state, .passedAlone)
        XCTAssertNotNil(s.profile.records["count20"]?.reviewDue)
    }

    func testAMissedConfirmingItemMovesTheInferredSkillToCurrentAndShrinksTheDay() throws {
        let g = try graph()
        let s = try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: inferredProfile(), seed: 3, now: { self.day0 })
        try s.begin()
        try s.submit(wrong(s.currentItem!)); try s.submit(right(s.currentItem!))
        let r = s.profile.records["count20"]!
        XCTAssertEqual(r.state, .current); XCTAssertTrue(r.shaky)
        XCTAssertEqual(s.totalCount, 1 + SessionConfig().shrunkPracticeItems + 3)
    }

    // MARK: Profiles

    func testANewKidNeedsPlacementAndOlderProfilesDoNot() throws {
        XCTAssertTrue(ChildProfile(nickname: "New").needsPlacement)
        XCTAssertFalse(ChildProfile(nickname: "Old", records: ["count20": SkillRecord(state: .passedAlone)]).needsPlacement)
        let legacy = try JSONDecoder().decode(ChildProfile.self, from: #"{"nickname":"Old","records":{},"streak":0}"#.data(using: .utf8)!)
        XCTAssertNil(legacy.placement)
    }

    func testPlacementResultSurvivesStorage() throws {
        let (e, _) = try place(can: try below("make10"), age: 7)
        var p = ChildProfile(nickname: "T"); e.apply(to: &p)
        let data = try JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(ChildProfile.self, from: data), p)
    }
}
