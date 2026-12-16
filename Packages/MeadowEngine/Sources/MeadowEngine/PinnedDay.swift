import Foundation

/// A calendar day a UI test pins with `-uitest-clock-day yyyy-mm-dd`, so what the app shows on that run (the week
/// strips, the Sunday report row) does not depend on the day the test runs. The App Store capture uses it.
public struct PinnedDay: Equatable {
    public let year: Int, month: Int, day: Int

    public init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        (year, month, day) = (parts[0], parts[1], parts[2])
    }

    /// `date` moved to this day, keeping its time of day. The move is in whole calendar days, not 24-hour steps,
    /// so a daylight-saving change between the two days does not shift the clock time.
    public func moving(_ date: Date, calendar: Calendar = .current) -> Date {
        guard let target = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: target).day
        else { return date }
        return calendar.date(byAdding: .day, value: days, to: date) ?? date
    }
}
