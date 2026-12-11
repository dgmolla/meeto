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

    func kidReminders(_ kid: ChildProfile) -> Set<String> { ["kid-reminder-\(kid.id)-0", "kid-reminder-\(kid.id)-1", "kid-reminder-\(kid.id)-2"] }

    /// At noon both days are open: each kid has three days of reminders and the grown-up's alert at 7 PM.
    func testRemovingAKidBeforeTheDeadlineCancelsTheirRemindersAndTheGrownUpAlert() throws {
        for kid in [maya!, leo!] { try change(kid, now: at(0, 12)) }
        try assertRemovingMayaLeavesNothing(before: kidReminders(maya).union(["parent-alert-\(maya.id)"]))
    }

    /// After 7 PM Maya's day is missed and the grown-up presses Nudge.
    func testRemovingAKidAfterANudgeCancelsTheNudge() throws {
        for kid in [maya!, leo!] { try change(kid, now: at(0, 12)) }
        var m = maya!
        Reminders.applyMissAction(.nudge, to: &m, notifier: notifier, now: at(0, 19, 30))
        try change(m, now: at(0, 19, 30))
        try assertRemovingMayaLeavesNothing(before: kidReminders(maya).union(["nudge-\(maya.id)"]))
    }

    /// Maya finishes at 9:30 PM, inside quiet hours, so the grown-up's done note waits for the morning.
    func testRemovingAKidWhoFinishedInQuietHoursCancelsTheDoneNote() throws {
        for kid in [maya!, leo!] { try change(kid, now: at(0, 12)) }
        var m = maya!
        _ = m.rewards.finishSession(on: at(0, 21, 30))
        m.recordDoneForParent(sentence: "10 of 12, still working on making 10.", now: at(0, 21, 30))
        Reminders.noteDoneIfNeeded(&m, notifier: notifier, now: at(0, 21, 30))
        try change(m, now: at(0, 21, 30))
        try assertRemovingMayaLeavesNothing(before: kidReminders(maya).union(["done-note-\(maya.id)"]))
    }
}
