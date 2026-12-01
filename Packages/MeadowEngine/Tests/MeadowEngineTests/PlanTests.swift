import XCTest
@testable import MeadowEngine

/// The daily plan: due review drives the warm-up, cold recall makes mastered, and the plan adjusts.
/// All intervals and counts are placeholders, tuned in the pilot.
final class PlanTests: XCTestCase {
    let day0 = Date(timeIntervalSince1970: 1_800_000_000)
    func days(_ n: Int, from d: Date? = nil) -> Date { Calendar.current.date(byAdding: .day, value: n, to: d ?? day0)! }

    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }

    func engine(skill: String, records: [String: SkillRecord], at now: Date, config: SessionConfig = SessionConfig(), seed: UInt64 = 7) throws -> SessionEngine {
        let g = try graph()
        return try SessionEngine(skill: g.skill(skill)!, graph: g, profile: ChildProfile(nickname: "T", records: records), config: config, seed: seed, now: { now })
    }

    func right(_ item: Item) -> Answer { item.type == .multipleChoice ? .choice(item.correctChoice) : .tapped(item.target) }
    func wrong(_ item: Item) -> Answer { item.type == .multipleChoice ? .choice((item.correctChoice + 1) % item.choices.count) : .tapped(item.target + 1) }

    /// Plays a whole session. `missPractice` and `missCheck` pick which items get a wrong answer first.
    func play(_ s: SessionEngine, missWarmUp: Bool = false, hintInWarmUp: Bool = false, missPractice: Bool = false, passCheck: Bool = true) throws {
        try s.begin()
        while s.phase != .close {
            if s.phase == .teach { try s.finishTeach(); continue }
            let item = s.currentItem!
            switch s.phase {
            case .warmUp:
                if hintInWarmUp { _ = try s.requestHint() }
                if missWarmUp { try s.submit(wrong(item)) }
                try s.submit(right(item))
            case .practice:
                if missPractice { try s.submit(wrong(item)) }
                try s.submit(right(item))
            case .doItAlone: try s.submit(passCheck ? right(item) : wrong(item))
            default: XCTFail("unexpected phase")
            }
        }
    }

    // MARK: Scheduling

    func testPassingTheCheckSchedulesTheFirstColdRecallThreeDaysOut() throws {
        let s = try engine(skill: "make10", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: days(10)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(10)), "make10": SkillRecord(state: .current)], at: day0)
        try play(s)
        let r = s.profile.records["make10"]!
        XCTAssertEqual(r.state, .passedAlone)
        XCTAssertEqual(r.reviewDue, days(ReviewSchedule.intervalsInDays[0]))
    }

    func testAPassedSkillShowsInReviewOnceItsDateComes() throws {
        let g = try graph()
        let p = ChildProfile(nickname: "T", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: days(3))])
        XCTAssertEqual(g.state(of: "count20", in: p, now: days(2)), .passedAlone)
        XCTAssertEqual(g.state(of: "count20", in: p, now: days(3)), .inReview)
        XCTAssertTrue(g.state(of: "count20", in: p, now: days(3)).countsAsPassed, "in review still counts as passed")
    }

    func testOnlyDueSkillsAppearInTheWarmUp() throws {
        let records = ["count20": SkillRecord(state: .passedAlone, reviewDue: days(1)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(9)), "make10": SkillRecord(state: .current)]
        let early = try engine(skill: "make10", records: records, at: day0)
        try early.begin(); XCTAssertNotEqual(early.phase, .warmUp, "nothing is due yet")
        let later = try engine(skill: "make10", records: records, at: days(2))
        try later.begin(); XCTAssertEqual(later.phase, .warmUp)
        XCTAssertEqual(later.currentItem?.skillId, "count20", "only the due skill is reviewed")
    }

    func testMostOverdueIsReviewedFirstAndANeverScheduledPassedSkillIsDue() throws {
        let g = try graph()
        let p = ChildProfile(nickname: "T", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: days(2)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(1)), "make10": SkillRecord(state: .passedAlone)])
        XCTAssertEqual(g.dueReviewSkills(for: p, now: days(5)).map(\.id), ["make10", "parts5", "count20"])
    }

    // MARK: Cold recall

    func testColdRecallWithoutHelpMakesMasteredAndLengthensTheInterval() throws {
        var records = ["count20": SkillRecord(state: .passedAlone, reviewDue: days(1)), "parts5": SkillRecord(state: .current)]
        records["count20"]!.reviewCount = 0
        let s = try engine(skill: "parts5", records: records, at: days(2))
        try play(s)
        let r = s.profile.records["count20"]!
        XCTAssertEqual(r.state, .mastered)
        XCTAssertEqual(r.reviewCount, 1)
        XCTAssertEqual(r.reviewDue, days(ReviewSchedule.intervalsInDays[0 + 1], from: days(2)), "the second wait is longer")
    }

    func testAHintOrAMissInTheWarmUpMovesTheSkillBackToCurrentWithNothingLost() throws {
        for (miss, hint) in [(true, false), (false, true)] {
            let s = try engine(skill: "parts5", records: ["count20": SkillRecord(state: .mastered, reviewDue: days(1), reviewCount: 2), "parts5": SkillRecord(state: .current)], at: days(2))
            try play(s, missWarmUp: miss, hintInWarmUp: hint)
            let r = s.profile.records["count20"]!
            XCTAssertEqual(r.state, .current); XCTAssertTrue(r.shaky); XCTAssertEqual(r.reviewCount, 0); XCTAssertNil(r.reviewDue)
        }
    }

    // MARK: Adjustments

    func testAShakyWarmUpShrinksTodaysNewWork() throws {
        let records = ["count20": SkillRecord(state: .passedAlone, reviewDue: days(1)), "parts5": SkillRecord(state: .current)]
        let steady = try engine(skill: "parts5", records: records, at: days(2))
        let shaky = try engine(skill: "parts5", records: records, at: days(2))
        try steady.begin(); try steady.submit(right(steady.currentItem!))
        try shaky.begin(); try shaky.submit(wrong(shaky.currentItem!)); try shaky.submit(right(shaky.currentItem!))
        XCTAssertLessThan(shaky.totalCount, steady.totalCount)
        XCTAssertEqual(shaky.totalCount, 1 + SessionConfig().shrunkPracticeItems + 3)
    }

    func testFlyingMovesOnToTheCheckSooner() throws {
        let records = ["count20": SkillRecord(state: .passedAlone, reviewDue: days(30)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(30)), "make10": SkillRecord(state: .current)]
        let s = try engine(skill: "make10", records: records, at: day0)
        let planned = s.totalCount
        try s.begin()
        if s.phase == .teach { try s.finishTeach() }
        for _ in 0..<SessionConfig().flyingAfter { try s.submit(right(s.currentItem!)) }
        XCTAssertEqual(s.phase, .doItAlone, "three clean answers in a row skip the rest of practice")
        XCTAssertLessThan(s.totalCount, planned)
    }

    func testAMissedPracticeItemMeansNoFlying() throws {
        let records = ["count20": SkillRecord(state: .passedAlone, reviewDue: days(30)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(30)), "make10": SkillRecord(state: .current)]
        let s = try engine(skill: "make10", records: records, at: day0)
        try s.begin()
        if s.phase == .teach { try s.finishTeach() }
        try s.submit(wrong(s.currentItem!)); try s.submit(right(s.currentItem!))
        for _ in 1..<SessionConfig().flyingAfter { try s.submit(right(s.currentItem!)) }
        XCTAssertEqual(s.phase, .practice)
    }

    func testAskingForAHintMeansNoFlying() throws {
        let records = ["count20": SkillRecord(state: .passedAlone, reviewDue: days(30)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(30)), "make10": SkillRecord(state: .current)]
        let s = try engine(skill: "make10", records: records, at: day0)
        try s.begin()
        if s.phase == .teach { try s.finishTeach() }
        _ = try s.requestHint(); try s.submit(right(s.currentItem!))
        for _ in 1..<SessionConfig().flyingAfter { try s.submit(right(s.currentItem!)) }
        XCTAssertEqual(s.phase, .practice, "help on the first item is not flying")
    }

    func testAMissedCheckOnADueReviewSkillMovesItBackToCurrent() throws {
        let g = try graph()
        var records: [String: SkillRecord] = [:]
        for skill in g.skills { records[skill.id] = SkillRecord(state: .mastered, reviewDue: days(1), reviewCount: 1) }
        let p = ChildProfile(nickname: "T", records: records)
        let today = g.todaySkill(for: p, now: days(5))!
        let s = try SessionEngine(skill: today, graph: g, profile: p, seed: 4, now: { self.days(5) })
        try play(s, passCheck: false)
        XCTAssertEqual(s.profile.records[today.id]?.state, .current)
        XCTAssertEqual(s.profile.records[today.id]?.shaky, true)
    }

    func testStayingOnTheSkillAfterOneMissAndSteppingBackAfterTwo() throws {
        let g = try graph()
        var profile = ChildProfile(nickname: "T", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: days(40)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(40)), "make10": SkillRecord(state: .current)])
        // First miss: stay on make10 tomorrow.
        var s = try SessionEngine(skill: g.skill("make10")!, graph: g, profile: profile, seed: 1, now: { self.day0 })
        try play(s, passCheck: false); profile = s.profile
        XCTAssertEqual(g.todaySkill(for: profile, now: days(1))?.id, "make10")
        XCTAssertEqual(profile.records["make10"]?.missedChecks, 1)
        // Second miss in a row: step back one prerequisite, to be taught again.
        s = try SessionEngine(skill: g.skill("make10")!, graph: g, profile: profile, seed: 2, now: { self.days(1) })
        try play(s, passCheck: false); profile = s.profile
        XCTAssertEqual(profile.records["parts5"]?.state, .current)
        XCTAssertEqual(profile.records["parts5"]?.shaky, true)
        XCTAssertEqual(g.todaySkill(for: profile, now: days(2))?.id, "parts5")
        XCTAssertEqual(profile.records["make10"]?.missedChecks, 0)
    }

    func testPassingClearsTheMissCount() throws {
        let g = try graph()
        let profile = ChildProfile(nickname: "T", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: days(40)), "parts5": SkillRecord(state: .passedAlone, reviewDue: days(40)), "make10": SkillRecord(state: .current, missedChecks: 1)])
        let s = try SessionEngine(skill: g.skill("make10")!, graph: g, profile: profile, seed: 3, now: { self.day0 })
        try play(s)
        XCTAssertEqual(s.profile.records["make10"]?.missedChecks, 0)
    }

    // MARK: Review never runs dry

    func testWhenNothingIsCurrentTodayIsTheMostOverdueReviewAndPassingItMastersIt() throws {
        let g = try graph()
        var records: [String: SkillRecord] = [:]
        for skill in g.skills { records[skill.id] = SkillRecord(state: .passedAlone, reviewDue: days(1)) }
        let p = ChildProfile(nickname: "T", records: records)
        let today = g.todaySkill(for: p, now: days(5))
        XCTAssertNotNil(today)
        let s = try SessionEngine(skill: today!, graph: g, profile: p, seed: 4, now: { self.days(5) })
        try play(s)
        XCTAssertEqual(s.profile.records[today!.id]?.state, .mastered)
    }

    func testLegacyRecordsWithoutTheNewFieldsStillDecode() throws {
        let json = #"{"state":"passedAlone","shaky":false}"#.data(using: .utf8)!
        let r = try JSONDecoder().decode(SkillRecord.self, from: json)
        XCTAssertEqual(r.reviewCount, 0); XCTAssertEqual(r.missedChecks, 0)
    }
}
