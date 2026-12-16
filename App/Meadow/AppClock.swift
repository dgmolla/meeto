import Foundation

/// The time the parent loop sees. Real time, except in UI tests that pin the hour of the day, the day, or both.
enum AppClock {
    static var now: Date {
        let today = lesson
        if let hour = LaunchOptions.current.clockHour { return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: today) ?? today }
        return today
    }

    /// The lesson's clock. It keeps running, so the lesson's pauses and quick taps still measure, where `now` stands
    /// still at a pinned hour; on a pinned day it runs on that day, so a finished lesson counts on the day the parent
    /// loop sees.
    static var lesson: Date {
        guard let day = LaunchOptions.current.clockDay else { return Date() }
        return day.moving(Date())
    }
}
