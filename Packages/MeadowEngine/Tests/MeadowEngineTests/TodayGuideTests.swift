import XCTest
@testable import MeadowEngine

/// MDW-100 part 2: each kid's day shows one action and what to say, and a reviewed how-to-help line per skill.
final class TodayGuideTests: XCTestCase {
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12))!
    func graph() throws -> SkillGraph { try SkillGraph.loadBundled() }

    func kid(setUp: Bool = true) -> ChildProfile {
        var p = ChildProfile(nickname: "Maya", records: ["count20": SkillRecord(state: .passedAlone), "parts5": SkillRecord(state: .current)])
        if setUp { p.saveParentPlan(ParentPlan(), now: now) }
        return p
    }

    func testEverySkillHasAReviewedParentTipThatIsSafeForAKid() throws {
        let g = try graph()
        XCTAssertEqual(g.skills.count, 15)
        // Banned by the product rules (AGENTS.md): kid-facing test words and anything that reads as a penalty or a rush.
        let banned = ["test", "exam", "score", "grade", "wrong", "fail", "behind", "mistake", "quiz", "timer", "hurry", "fast", "ranking", "points"]
        for s in g.skills {
            let tip = try XCTUnwrap(s.parentTip, "\(s.id) has no parentTip")
            XCTAssertTrue((40...200).contains(tip.count), "\(s.id): \(tip.count) characters")
            XCTAssertTrue(tip.hasSuffix("."), s.id)
            for w in banned { XCTAssertFalse(tip.lowercased().contains(w), "\(s.id) says \(w)") }
        }
        XCTAssertEqual(Set(g.skills.compactMap(\.parentTip)).count, 15, "no two skills share a line")
    }

    func testWaitingDayOffersNothingToDoAndTheTipForTodaysSkill() throws {
        let g = try graph()
        let early = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: now)!
        let guide = kid().todayGuide(graph: g, now: early)
        XCTAssertEqual(guide.tip, g.skill("parts5")?.parentTip, "today's skill is Parts of 5")
        XCTAssertEqual(guide.tipSkill, "Parts of 5")
        XCTAssertEqual(guide.say, ParentScripts.start)
        XCTAssertTrue(try XCTUnwrap(guide.action).hasPrefix("Nothing to do yet"))
    }

    func testMissedDayPointsAtTheFourChoicesAndSaysTheMissScript() throws {
        let late = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: now)!
        let guide = kid().todayGuide(graph: try graph(), now: late)
        XCTAssertEqual(guide.say, ParentScripts.miss)
        XCTAssertTrue(try XCTUnwrap(guide.action).contains("Nudge, Rest day, Move to tomorrow or Shorter today"))
    }

    func testFinishedDayHasNoTipAndSaysSomethingWarm() throws {
        var p = kid(); _ = p.rewards.finishSession(on: now)
        let guide = p.todayGuide(graph: try graph(), now: now)
        XCTAssertNil(guide.tip)
        XCTAssertEqual(guide.say, ParentScripts.warm[0])
    }

    func testRestDayAsksNothingAndSaysNothing() throws {
        var p = kid(); p.rewards.grantRestDay(now)
        XCTAssertEqual(p.todayGuide(graph: try graph(), now: now), TodayGuide(action: nil, say: nil, tip: nil, tipSkill: nil))
    }

    func testAKidWithNoPlanIsPointedAtPlacementThenAPlan() throws {
        let fresh = ChildProfile(nickname: "Leo")
        XCTAssertTrue(try XCTUnwrap(fresh.todayGuide(graph: try graph(), now: now).action).contains("see where you are"))
        var placed = kid(setUp: false)
        placed.placement = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: "parts5", startedBelowAgeGuess: false, ageGuess: nil, date: now)
        XCTAssertTrue(try XCTUnwrap(placed.todayGuide(graph: try graph(), now: now).action).contains("daily plan"))
    }
}
