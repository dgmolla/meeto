import Foundation

/// The time the parent loop sees. Real time, except in UI tests that pin the hour of the day.
enum AppClock {
    static var now: Date {
        if let hour = LaunchOptions.current.clockHour { return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date() }
        return Date()
    }
}
