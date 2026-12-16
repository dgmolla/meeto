import XCTest
@testable import MeadowEngine

/// A pinned day moves a host moment on any weekday to that day at the same clock time, so the App Store capture's
/// frames do not depend on the day it runs.
final class PinnedDayTests: XCTestCase {
    func testAHostMomentOnAnyWeekdayMovesToThePinnedSaturdayAtTheSameClockTime() throws {
        let cal = Calendar.current
        let pinned = try XCTUnwrap(PinnedDay("2027-01-09"))
        // A Sunday afternoon and the six days after it: every weekday a capture could run on.
        let sunday = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 17, minute: 40)))
        for n in 0..<7 {
            let moved = pinned.moving(try XCTUnwrap(cal.date(byAdding: .day, value: n, to: sunday)))
            let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: moved)
            XCTAssertEqual([c.year, c.month, c.day], [2027, 1, 9], "host day \(n)")
            XCTAssertEqual([c.hour, c.minute], [17, 40], "the lesson's clock keeps the real time of day, so its pauses still count")
            XCTAssertFalse(WeeklyReport.isReportDay(moved), "the pinned Saturday is not a report day, so no Sunday report row shows")
        }
    }
}
