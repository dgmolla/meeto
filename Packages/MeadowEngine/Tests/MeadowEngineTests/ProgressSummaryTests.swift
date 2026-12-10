import XCTest
@testable import MeadowEngine

/// MDW-100 part 3: the week as minutes, a learning path that never shows an unchecked skill as known,
/// and a since-the-start view that says "too early" instead of a pair of equal numbers.
final class ProgressSummaryTests: XCTestCase {
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12))!
    func ago(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: now)! }
    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }
    func log(_ n: Int, _ skill: String, _ minutes: Int, passed: Bool = false) -> SessionLogEntry {
        SessionLogEntry(day: Rewards.dayKey(ago(n)), skillId: skill, minutes: minutes, problems: 12, firstTry: 9, passedAlone: passed)
    }

    func testTheWeekHasSevenBarsWithEachDaysMinutesAndTwoSessionsOnADayAdd() throws {
        var p = ChildProfile(nickname: "Maya")
        p.sessionLog = [log(5, "count20", 8), log(2, "parts5", 12), log(2, "count20", 5), log(9, "count20", 30)]
        let week = DayMinutes.week(profile: p, now: now)
        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.map(\.minutes), [0, 8, 0, 0, 17, 0, 0], "oldest first; the session nine days ago is outside the week")
        XCTAssertTrue(week.last!.isToday)
    }

    func testAWeekWithNoSessionsInventsNoMinutes() {
        XCTAssertEqual(DayMinutes.week(profile: ChildProfile(nickname: "Maya"), now: now).map(\.minutes), Array(repeating: 0, count: 7))
    }

    func testTheWeeklyReportCarriesTheBars() throws {
        var p = ChildProfile(nickname: "Maya"); p.sessionLog = [log(1, "count20", 9)]
        XCTAssertEqual(WeeklyReport(profile: p, graph: try graph(), now: now).dayMinutes.map(\.minutes), [0, 0, 0, 0, 0, 9, 0])
    }

    func testOnlySkillsDoneAloneReadAsDoneAndAnUncheckedOrInferredSkillNeverDoes() throws {
        let g = try graph()
        let p = ChildProfile(nickname: "Maya", records: [
            "count20": SkillRecord(state: .passedAlone),
            "parts5": SkillRecord(state: .current),
            "make10": SkillRecord(state: .inferred),
            "compare": SkillRecord(state: .mastered, reviewDue: ago(1))])
        let marks = Dictionary(uniqueKeysWithValues: LearningPath.steps(profile: p, graph: g, now: now).map { ($0.id, $0.mark) })
        XCTAssertEqual(marks["count20"], .doneAlone)
        XCTAssertEqual(marks["parts5"], .working)
        XCTAssertEqual(marks["make10"], .notChecked, "placement's guess is not known until the kid does it alone")
        XCTAssertEqual(marks["compare"], .review)
        XCTAssertEqual(marks["sub10"], .later, "a skill whose prerequisites are unmet is later, not known")
        XCTAssertEqual(LearningPath.steps(profile: p, graph: g, now: now).map(\.id), g.skills.map(\.id), "graph order")
    }

    func testAKidWithNothingCheckedHasNoSkillMarkedDone() throws {
        let steps = LearningPath.steps(profile: ChildProfile(nickname: "Maya"), graph: try graph(), now: now)
        XCTAssertFalse(steps.contains { $0.mark == .doneAlone || $0.mark == .review })
        XCTAssertEqual(steps.first?.mark, .notChecked)
    }

    func testNoMarkWordReadsAsAScore() {
        for m in [PathMark.doneAlone, .review, .working, .notChecked, .later] {
            for w in ["score", "grade", "test", "%", "behind", "failed", "wrong"] { XCTAssertFalse(m.words.lowercased().contains(w), m.words) }
        }
    }

    func placed(daysAgo: Int, shown: [String], finished: [Int], records: [String: SkillRecord]) -> ChildProfile {
        var p = ChildProfile(nickname: "Maya", records: records)
        p.placement = PlacementResult(shown: shown, inferred: [], unverified: [], startSkillId: nil, startedBelowAgeGuess: false, ageGuess: 7, date: ago(daysAgo))
        for n in finished { _ = p.rewards.finishSession(on: ago(n)) }
        return p
    }

    func testSinceTheStartIsTooEarlyWithNoPlacementOrTooFewDaysOrTooFewFinishedDays() throws {
        let g = try graph()
        let r = ["count20": SkillRecord(state: .passedAlone)]
        XCTAssertEqual(SinceStart(profile: ChildProfile(nickname: "Maya", records: r), graph: g, now: now), .tooEarly)
        XCTAssertEqual(SinceStart(profile: placed(daysAgo: 6, shown: ["count20"], finished: [5, 4, 3, 2, 1], records: r), graph: g, now: now), .tooEarly)
        XCTAssertEqual(SinceStart(profile: placed(daysAgo: 30, shown: ["count20"], finished: [3, 2], records: r), graph: g, now: now), .tooEarly)
    }

    func testSinceTheStartNeverShowsADropAndNeverPairsEqualNumbers() throws {
        let g = try graph()
        let days = [20, 15, 10, 5, 1]
        let same = placed(daysAgo: 30, shown: ["count20"], finished: days, records: ["count20": SkillRecord(state: .passedAlone)])
        XCTAssertEqual(SinceStart(profile: same, graph: g, now: now), .same)
        let fewer = placed(daysAgo: 30, shown: ["count20", "parts5"], finished: days, records: ["count20": SkillRecord(state: .passedAlone)])
        XCTAssertEqual(SinceStart(profile: fewer, graph: g, now: now), .same, "a skill sent back to practice is not a loss, and no count of the start is given as the count now")
    }

    func testSinceTheStartCountsGrowthOnlyFromSkillsDoneAlone() throws {
        let g = try graph()
        let p = placed(daysAgo: 30, shown: ["count20"], finished: [20, 15, 10, 5, 1], records: [
            "count20": SkillRecord(state: .passedAlone), "parts5": SkillRecord(state: .mastered), "make10": SkillRecord(state: .inferred)])
        XCTAssertEqual(SinceStart(profile: p, graph: g, now: now), .grew(from: 1, to: 2), "an inferred skill is not counted")
    }

    func testTheSessionListIsNewestFirstAndCarriesOnlyDayWhatAndMinutes() throws {
        var p = ChildProfile(nickname: "Maya")
        p.sessionLog = [log(5, "count20", 8, passed: true), log(2, "parts5", 12), log(0, "make10", 7)]
        let rows = SessionRow.recent(profile: p, graph: try graph(), now: now)
        XCTAssertEqual(rows.map(\.minutes), [7, 12, 8])
        XCTAssertEqual(rows.map(\.passedAlone), [false, false, true])
        XCTAssertEqual(rows.map(\.isToday), [true, false, false])
        XCTAssertEqual(rows.first?.skill, try graph().skill("make10")!.parentName)
    }

    func testTheSessionListShowsAtMostTheLatestTenAndNothingForNoSessions() throws {
        var p = ChildProfile(nickname: "Maya")
        XCTAssertTrue(SessionRow.recent(profile: p, graph: try graph(), now: now).isEmpty)
        p.sessionLog = (0..<14).map { log($0, "count20", 5) }.reversed()
        let rows = SessionRow.recent(profile: p, graph: try graph(), now: now)
        XCTAssertEqual(rows.count, 10)
        XCTAssertTrue(rows.first!.isToday, "the newest session comes first")
        XCTAssertEqual(Rewards.dayKey(rows.last!.day), Rewards.dayKey(ago(9)), "the last row is the tenth newest, nine days ago")
    }

    func testTheMonthPageAndTheProgressTabAgreeOnSinceTheStart() throws {
        let g = try graph()
        let fresh = placed(daysAgo: 3, shown: ["count20"], finished: [2, 1], records: ["count20": SkillRecord(state: .passedAlone)])
        XCTAssertEqual(MonthlyReport(profile: fresh, graph: g, now: now).since, .tooEarly, "no 1 to 1 for a kid placed days ago")
        let grew = placed(daysAgo: 30, shown: ["count20"], finished: [20, 15, 10, 5, 1], records: ["count20": SkillRecord(state: .passedAlone), "parts5": SkillRecord(state: .mastered)])
        XCTAssertEqual(MonthlyReport(profile: grew, graph: g, now: now).since, SinceStart(profile: grew, graph: g, now: now))
    }

    func testTheWeekFigureIsOldestFirstAndMarksFollowTheRewardBook() {
        var p = ChildProfile(nickname: "Maya")
        _ = p.rewards.finishSession(on: ago(1)); p.rewards.grantRestDay(ago(2))
        let week = DayMinutes.week(profile: p, now: now)
        XCTAssertEqual(week.map(\.mark), [.none, .none, .none, .none, .rest, .finished, .none])
        XCTAssertEqual(week.map(\.isToday), [false, false, false, false, false, false, true])
        XCTAssertEqual(week.last?.name, Calendar.current.weekdaySymbols[Calendar.current.component(.weekday, from: now) - 1])
    }
}
