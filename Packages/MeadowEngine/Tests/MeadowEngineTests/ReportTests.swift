import XCTest
@testable import MeadowEngine

/// The weekly report and the monthly conference view. Computed on the device, in plain words, for the parent only.
final class ReportTests: XCTestCase {
    let base = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 12))!   // a Sunday
    func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: base)! }
    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }

    func entry(_ d: Int, _ skill: String, minutes: Int = 10, passed: Bool = false) -> SessionLogEntry {
        SessionLogEntry(day: Rewards.dayKey(day(d)), skillId: skill, minutes: minutes, problems: 12, firstTry: 9, passedAlone: passed)
    }

    func profile() -> ChildProfile {
        var p = ChildProfile(nickname: "Maya", ageGuess: 7, records: [
            "count20": SkillRecord(state: .passedAlone), "parts5": SkillRecord(state: .passedAlone), "make10": SkillRecord(state: .current, shaky: true)])
        for d in [-6, -5, -3, -2, -1, 0] { _ = p.rewards.finishSession(on: day(d)) }
        p.rewards.grantRestDay(day(-4))
        p.sessionLog = [entry(-6, "count20", minutes: 8), entry(-5, "parts5", minutes: 12, passed: true), entry(-3, "make10", minutes: 10), entry(-1, "make10", minutes: 14)]
        return p
    }

    func testWeeklyReportCountsDaysMinutesAndSkillsFromWhatHappened() throws {
        let r = WeeklyReport(profile: profile(), graph: try graph(), now: day(0))
        XCTAssertEqual(r.daysDone, 6); XCTAssertEqual(r.restDays, 1)
        XCTAssertEqual(r.week.count, 7)
        let g = try graph()
        XCTAssertEqual(r.practiced, ["count20", "parts5", "make10"].map { g.skill($0)!.parentName })
        XCTAssertEqual(r.minutesPerDay, 11, "44 minutes over 4 practice days")
        XCTAssertEqual(r.passedAlone, [try graph().skill("parts5")!.parentName])
        XCTAssertEqual(r.shaky, [try graph().skill("make10")!.parentName])
        XCTAssertTrue(r.thisWeek.hasPrefix("This week: "))
        XCTAssertTrue(r.next.hasPrefix("Next: "))
    }

    /// MDW-132 piece 3: Share the week sends plain text without the nickname.
    func testTheSharedWeekHoldsTheWeekButNeverTheNickname() throws {
        let g = try graph()
        let text = WeeklyReport(profile: profile(), graph: g, now: day(0)).shareText
        XCTAssertFalse(text.contains("Maya"))
        XCTAssertEqual(text, """
            My child's week with Meadow
            Done on 6 days, 1 rest day.
            About 11 minutes a day.
            Practiced: \(["count20", "parts5", "make10"].map { g.skill($0)!.parentName }.joined(separator: ", ")).
            Done on their own: \(g.skill("parts5")!.parentName).
            Needs more practice: \(g.skill("make10")!.parentName).
            \(WeeklyReport(profile: profile(), graph: g, now: day(0)).next)
            """)
    }

    func testTheSharedWeekCarriesTheRecheckGainOnceThereIsOne() throws {
        let g = try graph()
        var p = profile()
        p.placement = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: nil, startedBelowAgeGuess: false, ageGuess: 7, date: day(-30))
        XCTAssertFalse(WeeklyReport(profile: p, graph: g, now: day(0)).shareText.contains("Re-check"))
        p.recheck = PlacementResult(shown: ["count20", "parts5", "make10"], inferred: [], unverified: [], startSkillId: nil, startedBelowAgeGuess: false, ageGuess: 7, date: day(0))
        let text = WeeklyReport(profile: p, graph: g, now: day(0)).shareText
        XCTAssertTrue(text.contains("Re-check: 2 more skills on their own than at the start."), text)
        XCTAssertFalse(text.contains("Maya"))
        p.recheck = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: nil, startedBelowAgeGuess: false, ageGuess: 7, date: day(0))
        let flat = WeeklyReport(profile: p, graph: g, now: day(0)).shareText
        XCTAssertTrue(flat.contains("Re-check: about the same as at the start. Daily practice is still adding up."), flat)
    }

    func testTheWeeklyReportOnlyLooksAtTheLastSevenDays() throws {
        var p = profile(); p.sessionLog.append(entry(-9, "add10", minutes: 30, passed: true)); _ = p.rewards.finishSession(on: day(-9))
        let r = WeeklyReport(profile: p, graph: try graph(), now: day(0))
        XCTAssertEqual(r.daysDone, 6, "an older day does not count")
        XCTAssertFalse(r.passedAlone.contains(try graph().skill("add10")!.parentName))
    }

    func testThePraiseIsSpecificEffortBasedAndNeverAboutAMistake() throws {
        let g = try graph()
        XCTAssertTrue(WeeklyReport(profile: profile(), graph: g, now: day(0)).praise.contains("on your own"))
        var noPass = profile(); noPass.sessionLog = noPass.sessionLog.map { var e = $0; e.passedAlone = false; return e }
        XCTAssertTrue(WeeklyReport(profile: noPass, graph: g, now: day(0)).praise.contains("kept going"))
        let empty = WeeklyReport(profile: ChildProfile(nickname: "Maya"), graph: g, now: day(0))
        XCTAssertTrue(empty.praise.contains("fresh start"), "even an empty week gets something warm")
        for text in [empty.praise, WeeklyReport(profile: profile(), graph: g, now: day(0)).praise] {
            for word in ["wrong", "failed", "behind", "mistake", "worse"] { XCTAssertFalse(text.lowercased().contains(word)) }
        }
        XCTAssertNil(empty.minutesPerDay, "no minutes are invented for a week with no sessions")
    }

    func testTheReportDayIsSunday() {
        XCTAssertTrue(WeeklyReport.isReportDay(base))
        XCTAssertFalse(WeeklyReport.isReportDay(day(1)))
    }

    func testMonthlyShowsProgressSinceStartAndTheRecheckAfterFourWeeks() throws {
        let g = try graph()
        var p = profile()
        p.placement = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: "parts5", startedBelowAgeGuess: true, ageGuess: 7, date: day(-30))
        let m = MonthlyReport(profile: p, graph: g, now: day(0))
        XCTAssertEqual(m.startedOn, g.skill("parts5")!.parentName)
        XCTAssertEqual(m.passedAtStart, 1); XCTAssertEqual(m.passedNow, 2)
        XCTAssertTrue(m.recheckAvailable, "30 days since placement")
        XCTAssertNil(m.recheckGain)
        p.recheck = PlacementResult(shown: ["count20", "parts5", "make10"], inferred: [], unverified: [], startSkillId: nil, startedBelowAgeGuess: false, ageGuess: 7, date: day(0))
        XCTAssertEqual(MonthlyReport(profile: p, graph: g, now: day(0)).recheckGain, 2, "shown skills after, minus at placement")
        p.placement?.date = day(-10)
        XCTAssertFalse(MonthlyReport(profile: p, graph: g, now: day(0)).recheckAvailable, "not yet four weeks")
    }

    func testMonthlyLevelComparisonIsForTheParentAndNeverClaimsMoreThanItKnows() throws {
        let g = try graph()
        let noAge = MonthlyReport(profile: ChildProfile(nickname: "N"), graph: g, now: day(0))
        XCTAssertEqual(noAge.level, .unknown)
        var older = ChildProfile(nickname: "N", ageGuess: 12, records: ["count20": SkillRecord(state: .current)])
        XCTAssertEqual(MonthlyReport(profile: older, graph: g, now: day(0)).level, .below)
        older.ageGuess = 5
        older.records = Dictionary(uniqueKeysWithValues: g.skills.map { ($0.id, SkillRecord(state: .passedAlone)) }); older.records["add3"] = SkillRecord(state: .current)
        XCTAssertEqual(MonthlyReport(profile: older, graph: g, now: day(0)).level, .ahead)
    }

    func testMonthlyPlanAndTalkingPointComeFromRealData() throws {
        let g = try graph()
        let m = MonthlyReport(profile: profile(), graph: g, now: day(0))
        XCTAssertFalse(m.planNextMonth.isEmpty); XCTAssertLessThanOrEqual(m.planNextMonth.count, 3)
        XCTAssertTrue(m.talkAbout.contains("tricky"), "no missed days: the default talking point")
        var gaps = ChildProfile(nickname: "Maya")
        for d in [-13, -12, -2, -1] { _ = gaps.rewards.finishSession(on: day(d)) }
        XCTAssertTrue(MonthlyReport(profile: gaps, graph: g, now: day(0)).talkAbout.contains("days were missed"))
    }

    func testSessionsAreLoggedWithMinutesForTheParentOnly() throws {
        let g = try graph()
        var clock = base
        let p0 = ChildProfile(nickname: "Maya", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: day(30)), "parts5": SkillRecord(state: .current)])
        let s = try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: p0, seed: 1, now: { clock })
        try s.begin()
        clock = base.addingTimeInterval(9 * 60)
        while s.phase != .close {
            if s.phase == .teach { try s.finishTeach(); continue }
            let item = s.currentItem!
            try s.submit(item.type == .multipleChoice ? .choice(item.correctChoice) : .tapped(item.target))
        }
        let log = s.profile.sessionLog
        XCTAssertEqual(log.count, 1)
        XCTAssertEqual(log[0].minutes, 9); XCTAssertEqual(log[0].skillId, "parts5"); XCTAssertEqual(log[0].problems, s.summary!.totalItems)
    }

    func testOlderProfilesDecodeWithoutALogOrRecheck() throws {
        let p = try JSONDecoder().decode(ChildProfile.self, from: #"{"nickname":"Old","streak":0,"records":{}}"#.data(using: .utf8)!)
        XCTAssertTrue(p.sessionLog.isEmpty); XCTAssertNil(p.recheck)
    }
}
