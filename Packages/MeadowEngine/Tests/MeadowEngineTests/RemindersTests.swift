import XCTest
@testable import MeadowEngine

/// Guards a bug fix: removing a kid left that kid's reminders, the grown-up's deadline alert, a nudge and a held done note
/// scheduled, and launch re-plans only the kids still in the book, so a removed kid kept getting reminders for days.
final class RemindersTests: XCTestCase {
    let base = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 0))!
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let d = Calendar.current.date(byAdding: .day, value: day, to: base)!
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: d)!
    }

    var book = ProfileBook()
    let notifier = SilentNotifier()
    var maya: ChildProfile!
    var leo: ChildProfile!

    /// Maya and Leo both have the default plan (reminder 3:30 PM, finish by 7 PM, quiet 9 PM to 7 AM), set up this morning.
    override func setUpWithError() throws {
        for name in ["Maya", "Leo"] {
            var kid = try book.add(nickname: name, ageGuess: 7)
            kid.saveParentPlan(ParentPlan(), now: at(0, 10))
            try book.update(kid)
        }
        maya = book.profiles[0]; leo = book.profiles[1]
    }

    func scheduled(for kid: ChildProfile) -> Set<String> { Set(notifier.scheduled.keys.filter { $0.contains(kid.id) }) }

    /// The app's own sequence when a grown-up changes a kid: save it, then re-plan that kid's reminders.
    func change(_ kid: ChildProfile, now: Date) throws {
        try book.update(kid)
        Reminders.sync(kid, notifier: notifier, now: now)
    }

    /// Removes Maya and checks nothing of hers is left while Leo's reminders are untouched.
    func assertRemovingMayaLeavesNothing(before expected: Set<String>, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(scheduled(for: maya), expected, "what Maya has scheduled before the removal", file: file, line: line)
        let leoBefore = notifier.scheduled.filter { $0.key.contains(leo.id) }
        XCTAssertFalse(leoBefore.isEmpty, "Leo has reminders too", file: file, line: line)

        try Reminders.removeKid(maya.id, from: &book, notifier: notifier)

        XCTAssertEqual(scheduled(for: maya), [], "a removed kid leaves nothing scheduled", file: file, line: line)
        XCTAssertEqual(notifier.scheduled.filter { $0.key.contains(leo.id) }, leoBefore, "the other kid keeps every reminder", file: file, line: line)
        XCTAssertEqual(book.profiles.map(\.nickname), ["Leo"], file: file, line: line)
    }

    func kidReminders(_ kid: ChildProfile) -> Set<String> { Set((0..<7).map { "kid-reminder-\(kid.id)-\($0)" }) }
    func parentAlerts(_ kid: ChildProfile, days: Range<Int> = 0..<7) -> Set<String> {
        Set(days.map { $0 == 0 ? "parent-alert-\(kid.id)" : "parent-alert-\(kid.id)-\($0)" })
    }

    /// At noon both days are open: each kid has a week of reminders and a week of grown-up alerts.
    func testRemovingAKidBeforeTheDeadlineCancelsTheirRemindersAndTheGrownUpAlert() throws {
        for kid in [maya!, leo!] { try change(kid, now: at(0, 12)) }
        try assertRemovingMayaLeavesNothing(before: kidReminders(maya).union(parentAlerts(maya)))
    }

    /// After 7 PM Maya's day is missed and the grown-up presses Nudge.
    func testRemovingAKidAfterANudgeCancelsTheNudge() throws {
        for kid in [maya!, leo!] { try change(kid, now: at(0, 12)) }
        var m = maya!
        Reminders.applyMissAction(.nudge, to: &m, notifier: notifier, now: at(0, 19, 30))
        try change(m, now: at(0, 19, 30))
        try assertRemovingMayaLeavesNothing(before: kidReminders(maya).union(parentAlerts(maya, days: 1..<7)).union(["nudge-\(maya.id)"]))
    }

    /// Maya finishes at 9:30 PM, inside quiet hours, so the grown-up's done note waits for the morning.
    func testRemovingAKidWhoFinishedInQuietHoursCancelsTheDoneNote() throws {
        for kid in [maya!, leo!] { try change(kid, now: at(0, 12)) }
        var m = maya!
        _ = m.rewards.finishSession(on: at(0, 21, 30))
        m.recordDoneForParent(sentence: "10 of 12, still working on making 10.", now: at(0, 21, 30))
        Reminders.noteDoneIfNeeded(&m, notifier: notifier, now: at(0, 21, 30))
        try change(m, now: at(0, 21, 30))
        try assertRemovingMayaLeavesNothing(before: kidReminders(maya).union(parentAlerts(maya, days: 1..<7)).union(["done-note-\(maya.id)"]))
    }

    func fire(_ id: String) -> Date? { notifier.scheduled[id] }
    func alertID(_ kid: ChildProfile, _ day: Int) -> String { day == 0 ? "parent-alert-\(kid.id)" : "parent-alert-\(kid.id)-\(day)" }
    let notDone = "Maya hasn't done today's session yet. Open Grown-ups for what you can do."
    let twoMisses = "Maya has missed two days in a row. Open Grown-ups for a gentler plan."

    /// Nobody opens the app, so a week of kid reminders and one alert a day are planned, at the plan's
    /// own times, and the second miss uses the gentler wording instead of a third "not done".
    func testAWeekAheadWithOneAlertADayAndTwoMissesWording() throws {
        Reminders.sync(maya, notifier: notifier, now: at(0, 12))
        for d in 0..<7 {
            XCTAssertEqual(fire("kid-reminder-\(maya.id)-\(d)"), at(d, 15, 30), "kid reminder on day \(d)")
            XCTAssertEqual(fire(d == 0 ? "parent-alert-\(maya.id)" : "parent-alert-\(maya.id)-\(d)"), at(d, 19), "grown-up alert on day \(d)")
        }
        XCTAssertEqual(notifier.scheduled.keys.filter { $0.hasPrefix("parent-alert-\(maya.id)") }.count, 7, "one alert a day")
        XCTAssertEqual(notifier.bodies[alertID(maya, 0)], notDone)
        XCTAssertEqual(notifier.bodies[alertID(maya, 1)], twoMisses)
        XCTAssertEqual(notifier.bodies[alertID(maya, 6)], twoMisses)
    }

    /// A finished day is not a miss, so tomorrow's alert is the first "not done" again and the second is the gentle one.
    func testFinishingTodayRestartsTheCountForTheDaysAhead() throws {
        var m = maya!
        _ = m.rewards.finishSession(on: at(0, 16))
        Reminders.sync(m, notifier: notifier, now: at(0, 17))
        XCTAssertNil(notifier.bodies[alertID(m, 0)], "today is done, so no alert")
        XCTAssertEqual(notifier.bodies[alertID(m, 1)], notDone)
        XCTAssertEqual(notifier.bodies[alertID(m, 2)], twoMisses)
    }

    /// Past the deadline nothing is left for today, but tomorrow's alert is still planned; quiet hours hold an alert.
    func testDeadlineInsideQuietHoursIsHeldOnEveryDay() throws {
        var plan = ParentPlan(); plan.deadline = TimeOfDay(22, 0)
        var k = maya!; k.saveParentPlan(plan, now: at(0, 10))
        Reminders.sync(k, notifier: notifier, now: at(0, 12))
        for d in 0..<7 { XCTAssertEqual(fire(d == 0 ? "parent-alert-\(k.id)" : "parent-alert-\(k.id)-\(d)"), at(d + 1, 7), "day \(d)") }
        let late = SilentNotifier()
        Reminders.sync(k, notifier: late, now: at(0, 23))
        XCTAssertNil(late.scheduled["parent-alert-\(k.id)"])
        XCTAssertEqual(late.scheduled["parent-alert-\(k.id)-1"], at(2, 7))
    }
}
