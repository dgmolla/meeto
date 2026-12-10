import XCTest
@testable import MeadowEngine

/// The parent loop, on this device only. Times and counts are placeholders, tuned in the pilot.
final class ParentLoopTests: XCTestCase {
    let base = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 0))!
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let d = Calendar.current.date(byAdding: .day, value: day, to: base)!
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: d)!
    }
    func kid(setUpOn day: Int = 0) -> ChildProfile {
        var p = ChildProfile(nickname: "Maya")
        p.saveParentPlan(ParentPlan(), now: at(day, 10))
        return p
    }

    func testSetupTrimsTheRewardAndIgnoresEarlierDays() {
        var p = ChildProfile(nickname: "Maya")
        XCTAssertEqual(p.loopStatus(now: at(0, 12)), .notSetUp)
        var plan = ParentPlan(); plan.reward = String(repeating: "x", count: 200)
        p.saveParentPlan(plan, now: at(5, 10))
        XCTAssertEqual(p.loop.plan.reward.count, ParentPlan.maxRewardLength)
        p.reconcileLoop(now: at(6, 9))
        XCTAssertEqual(p.loop.missedDays, [Rewards.dayKey(at(5, 0))], "only the setup day onward can be a miss, never the days before it")
    }

    func testWaitingBeforeTheDeadlineThenOneMissCardWithFourActions() {
        var p = kid()
        p.reconcileLoop(now: at(0, 12))
        if case .waiting(let deadline) = p.loopStatus(now: at(0, 12)) { XCTAssertEqual(deadline, at(0, 19)) } else { XCTFail("waiting") }
        guard case .missed(let card) = p.loopStatus(now: at(0, 19, 5)) else { return XCTFail("missed") }
        XCTAssertEqual(card.text, "Maya hasn't done today's session yet.")
        XCTAssertEqual(card.actions, [.nudge, .restDay, .moveToTomorrow, .shorterToday])
        XCTAssertFalse(card.script.isEmpty)
    }

    func testDoneShowsTheQuietSummaryFromTheSessionClose() throws {
        var p = kid()
        _ = p.rewards.finishSession(on: at(0, 17))
        p.recordDoneForParent(sentence: "10 of 12, still working on making 10.", now: at(0, 17))
        XCTAssertEqual(p.loopStatus(now: at(0, 19, 30)), .done(sentence: "10 of 12, still working on making 10."))
        XCTAssertNil(p.nudgeNeeded(now: at(0, 19, 30)), "no alert when done")
    }

    func testTheSessionCloseWritesTheSummaryForTheParent() throws {
        let g = try SkillGraph.loadBundled()
        let p0 = ChildProfile(nickname: "Maya", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: at(40, 0)), "parts5": SkillRecord(state: .current)])
        let s = try SessionEngine(skill: g.skill("parts5")!, graph: g, profile: p0, seed: 1, now: { self.at(0, 17) })
        try s.begin()
        while s.phase != .close {
            if s.phase == .teach { try s.finishTeach(); continue }
            let item = s.currentItem!
            try s.submit(item.type == .multipleChoice ? .choice(item.correctChoice) : .tapped(item.target))
        }
        XCTAssertEqual(s.profile.loop.lastDoneSentence, s.summary!.parentSentence)
        XCTAssertEqual(s.profile.loop.lastDoneDay, Rewards.dayKey(at(0, 17)))
    }

    func testRestDayMoveToTomorrowAndShorterTodayEachResolveTheDay() {
        var p = kid()
        p.applyMissAction(.restDay, now: at(0, 19, 5))
        XCTAssertEqual(p.loopStatus(now: at(0, 19, 6)), .restDay)
        XCTAssertTrue(p.rewards.hasRestDay(at(0, 19)), "today does not break the streak")
        var q = kid()
        q.applyMissAction(.moveToTomorrow, now: at(0, 19, 5))
        XCTAssertEqual(q.loopStatus(now: at(0, 19, 6)), .movedToTomorrow)
        var r = kid()
        r.applyMissAction(.shorterToday, now: at(0, 19, 5))
        XCTAssertEqual(r.sessionConfig(now: at(0, 19, 6)).practiceItems, SessionConfig().shrunkPracticeItems)
        XCTAssertEqual(r.sessionConfig(now: at(1, 16)).practiceItems, SessionConfig().practiceItems, "only today is shorter")
    }

    func testAMovedOrRestDayIsNotAMissButAnUntouchedDayIs() {
        var p = kid()
        p.applyMissAction(.moveToTomorrow, now: at(0, 19, 5))
        p.reconcileLoop(now: at(1, 9))
        XCTAssertTrue(p.loop.missedDays.isEmpty)
        p.reconcileLoop(now: at(3, 9))
        XCTAssertEqual(p.loop.missedDays, [Rewards.dayKey(at(1, 0)), Rewards.dayKey(at(2, 0))], "days 1 and 2 had nothing")
    }

    func testTwoMissesInARowSuggestAnAdjustmentInsteadOfAThirdAlert() {
        var p = kid()
        p.reconcileLoop(now: at(1, 20))                      // day 0 missed, reconciled on day 1
        guard case .adjust(let s) = p.loopStatus(now: at(1, 20)) else { return XCTFail("adjust") }
        XCTAssertTrue(s.text.contains("two days in a row"))
        XCTAssertEqual(s.options, ["Make the goal smaller for a week", "Pick a new time that works"])
        XCTAssertFalse(s.script.isEmpty)
        var p3 = kid()
        p3.reconcileLoop(now: at(2, 20))                     // days 0 and 1 missed, today would be a third
        if case .missed = p3.loopStatus(now: at(2, 20)) { XCTFail("no third alert that reads like the first two") }
    }

    func testAtMostOneParentAlertADayAndOnlyWhenActionIsNeeded() {
        var p = kid()
        XCTAssertFalse(p.consumeParentAlert(now: at(0, 12)), "before the deadline there is nothing to do")
        XCTAssertTrue(p.consumeParentAlert(now: at(0, 19, 1)))
        XCTAssertFalse(p.consumeParentAlert(now: at(0, 19, 30)), "once a day")
        p.reconcileLoop(now: at(1, 20))
        XCTAssertTrue(p.consumeParentAlert(now: at(1, 20)), "a new day, a new alert")
        var done = kid(); _ = done.rewards.finishSession(on: at(0, 17))
        XCTAssertFalse(done.consumeParentAlert(now: at(0, 19, 30)))
    }

    func testAdjustmentsMakeTheGoalSmallerForAWeekOrMoveTheDeadline() {
        var p = kid()
        p.makeGoalSmallerForAWeek(now: at(2, 10))
        XCTAssertEqual(p.sessionConfig(now: at(3, 10)).practiceItems, SessionConfig().shrunkPracticeItems)
        XCTAssertEqual(p.sessionConfig(now: at(9, 10)).practiceItems, SessionConfig().shrunkPracticeItems, "through the seventh day")
        XCTAssertEqual(p.sessionConfig(now: at(10, 10)).practiceItems, SessionConfig().practiceItems, "then back to normal")
        p.pickNewDeadline(TimeOfDay(17, 30))
        XCTAssertEqual(p.loop.plan.deadline, TimeOfDay(17, 30))
    }

    func testQuietHoursCrossingMidnightAndTheNudgeHonorThem() {
        let plan = ParentPlan()   // 9 pm to 7 am
        XCTAssertTrue(plan.isQuiet(at(0, 22))); XCTAssertTrue(plan.isQuiet(at(0, 6, 59))); XCTAssertFalse(plan.isQuiet(at(0, 7))); XCTAssertFalse(plan.isQuiet(at(0, 20, 59)))
        XCTAssertEqual(plan.outOfQuiet(at(0, 22)), at(1, 7))
        XCTAssertEqual(plan.outOfQuiet(at(0, 5)), at(0, 7))
        var p = kid()
        let reminder = p.applyMissAction(.nudge, now: at(0, 21, 30))
        XCTAssertEqual(reminder?.fireAt, at(1, 7), "a nudge in quiet hours waits for the morning")
        XCTAssertEqual(reminder?.text, "Maya, your meadow is ready. A short session, then you're done.")
        let day = kid().applyMissActionForTest(.nudge, now: at(0, 19, 5))
        XCTAssertEqual(day?.fireAt, at(0, 19, 5).addingTimeInterval(10))
    }

    func testTheKidReminderIsAfterSchoolOnlyWhenTheDayIsOpenAndNeverInQuietHours() {
        var p = kid()
        XCTAssertEqual(p.nextKidReminder(now: at(0, 12)), at(0, 15, 30))
        XCTAssertEqual(p.nextKidReminder(now: at(0, 16)), at(1, 15, 30), "today's has passed")
        _ = p.rewards.finishSession(on: at(0, 14))
        XCTAssertEqual(p.nextKidReminder(now: at(0, 12)), at(1, 15, 30), "done today: tomorrow")
        var late = kid()
        late.loop.plan.reminder = TimeOfDay(22, 0)
        XCTAssertEqual(late.nextKidReminder(now: at(0, 12)), at(1, 7), "inside quiet hours it moves to the morning")
        XCTAssertNil(ChildProfile(nickname: "N").nextKidReminder(now: at(0, 12)))
    }

    func testTheAlertWordsAreGentlerOnTheSecondMissAndTheDoneNoteGoesOutOnce() {
        var p = kid()
        XCTAssertEqual(p.parentAlertText(now: at(0, 19, 5)), "Maya hasn't done today's session yet. Open Grown-ups for what you can do.")
        p.reconcileLoop(now: at(1, 20))
        XCTAssertTrue(p.parentAlertText(now: at(1, 20)).contains("missed two days in a row"), "no third alert that reads like the first")
        XCTAssertFalse(p.parentAlertText(now: at(1, 20)).contains("hasn't done today's session"))
        var d = kid()
        XCTAssertNil(d.takeDoneNote(now: at(0, 17)), "nothing before the day is done")
        _ = d.rewards.finishSession(on: at(0, 17)); d.recordDoneForParent(sentence: "10 of 12, still working on making 10.", now: at(0, 17))
        XCTAssertEqual(d.takeDoneNote(now: at(0, 17)), "Maya finished today. 10 of 12, still working on making 10.")
        XCTAssertNil(d.takeDoneNote(now: at(0, 18)), "once a day")
        var fresh = ChildProfile(nickname: "N")
        XCTAssertNil(fresh.takeDoneNote(now: at(0, 17)), "no note without a plan")
    }

    func testTheLoopSurvivesStorageAndOlderProfilesDecode() throws {
        var p = kid(); p.applyMissAction(.restDay, now: at(0, 19, 5)); p.makeGoalSmallerForAWeek(now: at(0, 10))
        XCTAssertEqual(try JSONDecoder().decode(ChildProfile.self, from: JSONEncoder().encode(p)), p)
        let old = try JSONDecoder().decode(ChildProfile.self, from: #"{"nickname":"Old","streak":0,"records":{}}"#.data(using: .utf8)!)
        XCTAssertFalse(old.loop.setUp)
    }

    /// MDW-100 part 4: the Plan tab draws the plan as one day in clock order.
    func testDayTimelineListsTheDefaultPlanInClockOrder() {
        let steps = ParentPlan().dayTimeline
        XCTAssertEqual(steps.map(\.event), [.quietEnds, .reminder, .deadline, .quietStarts])
        XCTAssertEqual(steps.map(\.time.minutes), [7 * 60, 15 * 60 + 30, 19 * 60, 21 * 60])
    }

    func testDayTimelineFollowsAnEditedPlanAndQuietHoursInsideTheDay() {
        var plan = ParentPlan()
        plan.reminder = TimeOfDay(17, 0); plan.deadline = TimeOfDay(18, 30)
        plan.quietStart = TimeOfDay(12, 0); plan.quietEnd = TimeOfDay(13, 15)
        let steps = plan.dayTimeline
        XCTAssertEqual(steps.map(\.event), [.quietStarts, .quietEnds, .reminder, .deadline])
        XCTAssertEqual(steps.map(\.time.minutes), [12 * 60, 13 * 60 + 15, 17 * 60, 18 * 60 + 30])
    }

    func testDayTimelineOmitsQuietHoursThatStartAndEndTogether() {
        var plan = ParentPlan()
        plan.quietStart = TimeOfDay(21, 0); plan.quietEnd = TimeOfDay(21, 0)
        XCTAssertEqual(plan.dayTimeline.map(\.event), [.reminder, .deadline])
    }

    /// At the minute quiet hours start, isQuiet is already true, so a reminder or alert there is held until they end.
    func testDayTimelineListsQuietStartBeforeAReminderOrDeadlineAtTheSameMinute() {
        var plan = ParentPlan()
        plan.reminder = TimeOfDay(21, 0); plan.deadline = TimeOfDay(21, 0)
        XCTAssertTrue(plan.isQuiet(plan.quietStart.on(base)))
        XCTAssertEqual(plan.dayTimeline.suffix(3).map(\.event), [.quietStarts, .reminder, .deadline])
    }

    func testDayTimelineKeepsTheAlertOrderWhenTimesTie() {
        var plan = ParentPlan()
        plan.reminder = TimeOfDay(19, 0); plan.deadline = TimeOfDay(19, 0); plan.quietEnd = TimeOfDay(19, 0)
        XCTAssertEqual(plan.dayTimeline.prefix(3).map(\.event), [.quietEnds, .reminder, .deadline])
    }
}

private extension ChildProfile {
    func nudgeNeeded(now: Date) -> MissCard? { if case .missed(let c) = loopStatus(now: now) { return c }; return nil }
    func applyMissActionForTest(_ a: MissAction, now: Date) -> ReminderRequest? { var c = self; return c.applyMissAction(a, now: now) }
}
