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
    public init() {}
    public func requestPermission() {}
    public func schedule(id: String, at date: Date, title: String, body: String) { scheduled[id] = date }
    public func cancel(ids: [String]) { ids.forEach { scheduled[$0] = nil } }
}

public enum Reminders {
    /// Every notification one kid can have, named in one place so removing the kid cancels them all. The names are
    /// kept as they are: requests an earlier build scheduled are still pending under them.
    struct IDs {
        let kidReminders: [String]
        let parentAlert: String
        let nudge: String
        let doneNote: String
        var all: [String] { kidReminders + [parentAlert, nudge, doneNote] }

        init(kid id: String) {
            kidReminders = (0..<Reminders.daysAhead).map { "kid-reminder-\(id)-\($0)" }
            parentAlert = "parent-alert-\(id)"
            nudge = "nudge-\(id)"
            doneNote = "done-note-\(id)"
        }
    }

    /// How many days of kid reminders are planned ahead.
    public static let daysAhead = 3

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
    /// (never in quiet hours), and the single alert for the grown-up at the deadline if the day is still open.
    public static func sync(_ profile: ChildProfile, notifier: LocalNotifier, now: Date = Date()) {
        let ids = IDs(kid: profile.id)
        notifier.cancel(ids: ids.kidReminders + [ids.parentAlert])
        guard profile.loop.setUp else { return }
        // Local notifications fire only if scheduled, so the next few days are scheduled at once and re-planned each
        // time the app opens. If the app is not opened for longer than that, the reminders stop. That is the limit of
        // doing this on the device; real push needs the backend decision (issue #39).
        if let first = profile.nextKidReminder(now: now) {
            for offset in 0..<daysAhead {
                guard let day = Calendar.current.date(byAdding: .day, value: offset, to: first) else { continue }
                let when = profile.loop.plan.outOfQuiet(day)   // `first` is already out of quiet hours; later days keep the same time
                notifier.schedule(id: ids.kidReminders[offset], at: when, title: "meadow", body: profile.kidReminderText)
            }
        }
        if case .waiting(let deadline) = profile.loopStatus(now: now) {
            // A deadline inside quiet hours is held until quiet hours end, never dropped.
            notifier.schedule(id: ids.parentAlert, at: profile.loop.plan.outOfQuiet(deadline), title: "meadow", body: profile.parentAlertText(now: now))
        }
    }
}
