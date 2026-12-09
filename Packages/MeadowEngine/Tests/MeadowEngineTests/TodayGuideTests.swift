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
        // Banned by the product rules (AGENTS.md): kid-facing test words and anything that reads as a penalty or a rush.
        let banned = ["test", "exam", "score", "grade", "wrong", "fail", "behind", "mistake", "quiz", "timer", "hurry", "fast", "ranking", "points"]
        for s in g.skills {
            let tip = try XCTUnwrap(s.parentTip, "\(s.id) has no parentTip")
            XCTAssertTrue((40...200).contains(tip.count), "\(s.id): \(tip.count) characters")
            XCTAssertTrue(tip.hasSuffix("."), s.id)
            for w in banned { XCTAssertFalse(tip.lowercased().contains(w), "\(s.id) says \(w)") }
        }
        XCTAssertEqual(Set(g.skills.compactMap(\.parentTip)).count, g.skills.count, "no two skills share a line")
    }

    func testWaitingDayOffersNothingToDoAndTheTipForTodaysSkill() throws {
        let g = try graph()
        let early = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: now)!
        let guide = kid().todayGuide(graph: g, now: early)
        XCTAssertEqual(guide.tip, TodayGuide.Tip(skill: "Parts of 5", text: try XCTUnwrap(g.skill("parts5")?.parentTip)))
        XCTAssertEqual(guide.say, ParentScripts.start)
        XCTAssertTrue(try XCTUnwrap(guide.action).hasPrefix("Nothing to do yet"))
        XCTAssertFalse(guide.isOpen)
    }

    func testMissedDayIsOpenAndAsksForOneChoiceUntilTheGrownUpMakesIt() throws {
        let late = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: now)!
        let p = kid()
        var guide = p.todayGuide(graph: try graph(), now: late)
        XCTAssertTrue(guide.isOpen); XCTAssertEqual(guide.say, ParentScripts.miss); XCTAssertEqual(guide.action, "Choose one."); XCTAssertNil(guide.taken)
        for action in [MissAction.nudge, .shorterToday] {
            var q = p; q.applyMissAction(action, now: late)
            guide = q.todayGuide(graph: try graph(), now: late)
            XCTAssertEqual(guide.taken, action, "the status stays missed, but the choice is remembered")
            XCTAssertNil(guide.action, "no second ask after \(action)")
        }
    }

    func testTwoMissesAskUntilTheSmallerGoalIsChosen() throws {
        let late = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: now)!
        var p = kid()
        p.loop.missedDays = [Rewards.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: late)!)]
        var guide = p.todayGuide(graph: try graph(), now: late)
        XCTAssertTrue(guide.isOpen); XCTAssertEqual(guide.say, ParentScripts.adjust); XCTAssertEqual(guide.action, "Maya has missed two days in a row. Another reminder probably will not help.", "the card says why the choices changed"); XCTAssertFalse(guide.smallerGoal)
        p.makeGoalSmallerForAWeek(now: late)
        guide = p.todayGuide(graph: try graph(), now: late)
        XCTAssertTrue(guide.smallerGoal); XCTAssertNil(guide.action)
    }

    func testFinishedDayShowsTheSentenceAndMinutesOnceAndStillOffersTheTip() throws {
        var p = kid(); _ = p.rewards.finishSession(on: now)
        p.loop.lastDoneDay = Rewards.dayKey(now); p.loop.lastDoneSentence = "6 of 6, passed Parts of 5 on their own."
        p.sessionLog = [SessionLogEntry(day: Rewards.dayKey(now), skillId: "parts5", minutes: 7, problems: 6, firstTry: 6, passedAlone: true),
                        SessionLogEntry(day: Rewards.dayKey(now), skillId: "parts5", minutes: 5, problems: 6, firstTry: 6, passedAlone: false),
                        SessionLogEntry(day: "2026-12-01", skillId: "parts5", minutes: 30, problems: 6, firstTry: 6, passedAlone: false)]
        let guide = p.todayGuide(graph: try graph(), now: now)
        XCTAssertEqual(guide.doneSentence, "6 of 6, passed Parts of 5 on their own.")
        XCTAssertEqual(guide.minutes, 12, "only today's sessions")
        XCTAssertTrue(guide.sayIsWarm); XCTAssertEqual(guide.say, ParentScripts.warm[0]); XCTAssertNil(guide.action)
        XCTAssertNotNil(guide.tip, "a done day keeps the how-to-help line, closed by default in the app")
    }

    func testAFinishedDayWithNoSentenceKeptForTodayShowsNoSentence() throws {
        var p = kid(); _ = p.rewards.finishSession(on: now)
        p.loop.lastDoneDay = "2026-12-01"; p.loop.lastDoneSentence = "an older day's sentence"
        XCTAssertNil(p.todayGuide(graph: try graph(), now: now).doneSentence, "the fallback would only repeat Done today")
    }

    func testRestDayAsksNothingAndSaysNothing() throws {
        var p = kid(); p.rewards.grantRestDay(now)
        XCTAssertEqual(p.todayGuide(graph: try graph(), now: now), TodayGuide())
    }

    func testAKidWithNoPlanIsPointedAtPlacementThenAPlan() throws {
        let fresh = ChildProfile(nickname: "Leo")
        XCTAssertTrue(try XCTUnwrap(fresh.todayGuide(graph: try graph(), now: now).action).contains("see where you are"))
        var placed = kid(setUp: false)
        placed.placement = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: "parts5", startedBelowAgeGuess: false, ageGuess: nil, date: now)
        XCTAssertTrue(try XCTUnwrap(placed.todayGuide(graph: try graph(), now: now).action).contains("daily plan"))
    }

    /// The app teaches ones first (Tutor and Steps), so a line that sends a grown-up the other way would undo the lesson.
    func testTipsForTwoAndThreeDigitSumsStartWithTheOnes() throws {
        let g = try graph()
        for id in ["add2", "sub2", "add3"] {
            let tip = try XCTUnwrap(g.skill(id)?.parentTip).lowercased()
            XCTAssertTrue(tip.contains("ones"), id)
            XCTAssertFalse(tip.contains("tens first") || tip.contains("biggest") || tip.contains("whichever"), id)
        }
    }
}
