import Foundation
import UserNotifications
import MeadowEngine

/// Local notifications only: nothing here talks to a server. A reminder reaches the kid on this device;
/// the one daily alert for the grown-up is also local, which is why the screens say "on this device only".
protocol LocalNotifier {
    func requestPermission()
    func schedule(id: String, at date: Date, title: String, body: String)
    func cancel(ids: [String])
}

struct SystemNotifier: LocalNotifier {
    func requestPermission() { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
    func schedule(id: String, at date: Date, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body; content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
    func cancel(ids: [String]) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
}

/// UI tests and screenshots: never asks the system for permission and never schedules anything real.
final class SilentNotifier: LocalNotifier {
    private(set) var scheduled: [String: Date] = [:]
    func requestPermission() {}
    func schedule(id: String, at date: Date, title: String, body: String) { scheduled[id] = date }
    func cancel(ids: [String]) { ids.forEach { scheduled[$0] = nil } }
}

enum Reminders {
    /// The quiet note when the day is done: local to this device, once a day, never inside quiet hours.
    static func noteDoneIfNeeded(_ profile: inout ChildProfile, notifier: LocalNotifier, now: Date = Date()) {
        guard let text = profile.takeDoneNote(now: now) else { return }
        notifier.schedule(id: "done-note-\(profile.id)", at: profile.loop.plan.outOfQuiet(now.addingTimeInterval(2)), title: "meadow", body: text)
    }

    static func ids(for profile: ChildProfile) -> (kid: String, parent: String) { ("kid-reminder-\(profile.id)", "parent-alert-\(profile.id)") }

    /// Re-plans the reminders for one kid from the loop's state: the kid's friendly reminder after school
    /// (never in quiet hours), and the single alert for the grown-up at the deadline if the day is still open.
    static func sync(_ profile: ChildProfile, notifier: LocalNotifier, now: Date = Date()) {
        let id = ids(for: profile)
        notifier.cancel(ids: [id.kid, id.parent])
        guard profile.loop.setUp else { return }
        if let when = profile.nextKidReminder(now: now) {
            notifier.schedule(id: id.kid, at: when, title: "meadow", body: profile.kidReminderText)
        }
        if case .waiting(let deadline) = profile.loopStatus(now: now), !profile.loop.plan.isQuiet(deadline) {
            notifier.schedule(id: id.parent, at: deadline, title: "meadow",
                              body: profile.parentAlertText(now: now))
        }
    }
}
