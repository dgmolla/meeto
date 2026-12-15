import XCTest
@testable import MeadowEngine

/// The re-check ("let's see how far you've come") and the gain the month page and the shared week read from it.
/// The behind kid is a 7-year-old who missed Add within 10 and Make 10 at the first check, learned Make 10 and Compare
/// since, and still misses Add within 10. The skills they learned sit below the age guess's start, and Compare is on a
/// branch a walk from the age guess never reaches, so this kid shows whether the gain counts what was learned.
final class RecheckTests: XCTestCase {
    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }
    let placedOn = Date(timeIntervalSince1970: 1_800_000_000)
    func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: placedOn)! }

    func answer(_ item: Item, right: Bool) -> Answer {
        switch item.type {
        case .multipleChoice: return .choice(right ? item.correctChoice : (item.correctChoice + 1) % item.choices.count)
        case .workspaceTap: return .tapped(right ? item.target : item.target + 1)
        }
    }

    /// Answers a check to its end as a kid who does exactly the skills in `knows`; returns the skills asked, in order.
    @discardableResult
    func walk(_ check: PlacementEngine, knows: Set<String>) throws -> [String] {
        var asked: [String] = []
        while let item = check.currentItem {
            if asked.last != item.skillId { asked.append(item.skillId) }
            try check.submit(answer(item, right: knows.contains(item.skillId)))
        }
        return asked
    }

    /// One real session on today's skill: every warm-up and practice item right, the do-it-alone check passed or missed.
    func practice(_ p: inout ChildProfile, graph g: SkillGraph, on date: Date, passCheck: Bool) throws -> String {
        let skill = try XCTUnwrap(g.todaySkill(for: p, now: date))
        var config = SessionConfig(); config.maxTeachExamples = 1
        let s = try SessionEngine(skill: skill, graph: g, profile: p, config: config, seed: 3, now: { date })
        try s.begin()
        while s.phase != .close {
            if s.phase == .teach { try s.finishTeach(); continue }
            let item = try XCTUnwrap(s.currentItem)
            try s.submit(answer(item, right: s.phase != .doItAlone || passCheck))
        }
        p = s.profile
        return skill.id
    }

    /// The behind kid on the day of the re-check: placed by the real check, then a month of real sessions.
    func behindKid(_ g: SkillGraph) throws -> ChildProfile {
        var p = ChildProfile(nickname: "Maya", ageGuess: 7)
        let first = try PlacementEngine(graph: g, ageGuess: 7, seed: 7, now: { self.placedOn })
        XCTAssertEqual(try walk(first, knows: ["count20", "parts5"]), ["add10", "make10", "parts5"])
        first.apply(to: &p)
        XCTAssertEqual(p.placement?.shown, ["parts5"])
        XCTAssertEqual(p.placement?.startSkillId, "make10")
        var practiced: [String] = []
        for (n, pass) in [(1, false), (2, true), (4, false), (5, true), (29, false)] {
            practiced.append(try practice(&p, graph: g, on: day(n), passCheck: pass))
        }
        XCTAssertEqual(practiced, ["make10", "make10", "compare", "compare", "add10"], "Make 10 and Compare learned, Add within 10 not yet")
        return p
    }

    func testABehindKidWhoLearnedSkillsBelowTheAgeGuessReadsTheGain() throws {
        let g = try graph()
        var p = try behindKid(g)
        let again = try PlacementEngine.recheck(of: p, graph: g, seed: 8, now: { self.day(30) })
        let asked = try walk(again, knows: ["count20", "parts5", "make10", "compare"])
        XCTAssertEqual(asked.first, "make10", "starts where the first check started Maya, below the age guess's Add within 10")
        p.recheck = again.result
        XCTAssertEqual(p.recheckGain, 2, "Make 10 and Compare")
        let month = MonthlyReport(profile: p, graph: g, now: day(30))
        XCTAssertEqual(month.recheckGain, 2)
        XCTAssertEqual(WeeklyReport(profile: p, graph: g, now: day(30)).recheckGain, 2)
        guard case .grew = month.since else { return XCTFail("the page's own figure grows too, so the two agree: \(month.since)") }
    }

    func testAKidWhoDoesNoNewSkillAloneAtTheRecheckReadsNoGain() throws {
        let g = try graph()
        var p = try behindKid(g)
        let again = try PlacementEngine.recheck(of: p, graph: g, seed: 8, now: { self.day(30) })
        try walk(again, knows: ["count20", "parts5"])
        p.recheck = again.result
        XCTAssertEqual(p.recheckGain, 0, "the month card says about the same")
    }

    /// Earlier builds walked the re-check from the age guess and saved what it found; such a result counts the skill it showed.
    func testARecheckSavedByAnEarlierBuildCountsTheSkillItShowed() throws {
        let g = try graph()
        var p = try behindKid(g)
        let earlier = try PlacementEngine(graph: g, ageGuess: 7, seed: 8, now: { self.day(30) })
        XCTAssertEqual(try walk(earlier, knows: ["count20", "parts5", "make10", "compare"]), ["add10", "make10"])
        p.recheck = earlier.result
        XCTAssertEqual(p.recheckGain, 1, "Make 10; Compare was never asked")
    }
}
