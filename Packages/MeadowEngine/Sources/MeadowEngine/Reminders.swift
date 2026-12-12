import Foundation

/// Local notifications only: nothing here talks to a server. A reminder reaches the kid on this device;
/// the one daily alert for the grown-up is also local, which is why the screens say "on this device only".
public protocol LocalNotifier {
    func requestPermission()
    func schedule(id: String, at date: Date, title: String, body: String)
    func cancel(ids: [String])
}

/// UI tests and screenshots: never asks the system for permission and never schedules anything real.
public final class SilentNotifier: LocalNotifier {
    public private(set) var scheduled: [String: Date] = [:]
    public private(set) var bodies: [String: String] = [:]
    public init() {}
    public func requestPermission() {}
    public func schedule(id: String, at date: Date, title: String, body: String) { scheduled[id] = date; bodies[id] = body }
    public func cancel(ids: [String]) { ids.forEach { scheduled[$0] = nil; bodies[$0] = nil } }
}

public enum Reminders {
    /// Every notification one kid can have, named in one place so removing the kid cancels them all. The names are
    /// kept as they are: requests an earlier build scheduled are still pending under them.
    struct IDs {
        let kidReminders: [String]
        let parentAlerts: [String]
        let nudge: String
        let doneNote: String
        var all: [String] { kidReminders + parentAlerts + [nudge, doneNote] }

        init(kid id: String) {
            kidReminders = (0..<Reminders.daysAhead).map { "kid-reminder-\(id)-\($0)" }
            // Day 0 keeps the name earlier builds used.
            parentAlerts = (0..<Reminders.daysAhead).map { $0 == 0 ? "parent-alert-\(id)" : "parent-alert-\(id)-\($0)" }
            nudge = "nudge-\(id)"
            doneNote = "done-note-\(id)"
        }
    }

    /// How many days of kid reminders and grown-up alerts are planned ahead. iOS keeps 64 pending requests per app;
    /// three kids at 7 + 7 + a nudge and a done note each is 48. A merged family of five kids needs 80, over the cap:
    /// family sync must plan fewer days ahead when it ships or fewer requests per kid before a book can hold that many.
    public static let daysAhead = 7

    /// The quiet note when the day is done: local to this device, once a day, never inside quiet hours.
    public static func noteDoneIfNeeded(_ profile: inout ChildProfile, notifier: LocalNotifier, now: Date = Date()) {
        guard let text = profile.takeDoneNote(now: now) else { return }
        let ids = IDs(kid: profile.id)
        notifier.cancel(ids: [ids.nudge])   // a nudge sent earlier no longer makes sense once the day is done
        notifier.schedule(id: ids.doneNote, at: profile.loop.plan.outOfQuiet(now.addingTimeInterval(2)), title: "meadow", body: text)
    }

    /// The grown-up acts on today's miss card; a nudge schedules the kid's reminder.
    public static func applyMissAction(_ action: MissAction, to profile: inout ChildProfile, notifier: LocalNotifier, now: Date) {
        guard let reminder = profile.applyMissAction(action, now: now) else { return }
        notifier.schedule(id: IDs(kid: profile.id).nudge, at: reminder.fireAt, title: "meadow", body: reminder.text)
    }

    /// Removing a kid also cancels everything scheduled for them. Launch re-plans only the kids still in the book, so a
    /// reminder left here would keep reaching a kid who is gone.
    public static func removeKid(_ id: String, from book: inout ProfileBook, notifier: LocalNotifier) throws {
        try book.remove(id: id)
        notifier.cancel(ids: IDs(kid: id).all)
    }

    /// Re-plans the reminders for one kid from the loop's state: the kid's friendly reminder after school
    /// (never in quiet hours), and the grown-up's alert at each day's deadline, one a day, up to a week ahead. Today's
    /// alert is planned only while today is still open.
    public static func sync(_ profile: ChildProfile, notifier: LocalNotifier, now: Date = Date()) {
        let ids = IDs(kid: profile.id)
        notifier.cancel(ids: ids.kidReminders + ids.parentAlerts)
        guard profile.loop.setUp else { return }
        // Local notifications fire only if scheduled, so the next week is scheduled at once and re-planned each time the
        // app opens. If the app is not opened for longer than that, the reminders stop. That is the limit of doing this
        // on the device; real push needs the backend decision (issue #39).
        if let first = profile.nextKidReminder(now: now) {
            for offset in 0..<daysAhead {
                guard let day = Calendar.current.date(byAdding: .day, value: offset, to: first) else { continue }
                let when = profile.loop.plan.outOfQuiet(day)   // `first` is already out of quiet hours; later days keep the same time
                notifier.schedule(id: ids.kidReminders[offset], at: when, title: "meadow", body: profile.kidReminderText)
            }
        }
        // One alert a day at most, each worded for the misses that would precede it if the app stays closed.
        for offset in 0..<daysAhead {
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now) else { continue }
            let deadline = profile.loop.plan.deadline.on(day)
            if offset == 0 {
                guard case .waiting = profile.loopStatus(now: now) else { continue }
            }
            // A deadline inside quiet hours is held until quiet hours end, never dropped.
            notifier.schedule(id: ids.parentAlerts[offset], at: profile.loop.plan.outOfQuiet(deadline), title: "meadow",
                              body: profile.parentAlertText(now: now, daysAhead: offset))
        }
    }
}
