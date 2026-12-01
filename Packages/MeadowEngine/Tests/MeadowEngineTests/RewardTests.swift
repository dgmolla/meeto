import XCTest
@testable import MeadowEngine

/// Close-of-day rewards: a sticker per finished session, a flower that grows because the day was finished,
/// and a streak of finished days that parent-granted rest days do not break. All counts are placeholders.
final class RewardTests: XCTestCase {
    let day0 = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
    func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: day0)! }

    func testEverySessionEarnsAStickerInOrder() {
        var book = RewardBook()
        let a = book.finishSession(on: day(0)), b = book.finishSession(on: day(0))
        XCTAssertEqual(a.sticker.id, Rewards.stickerCatalog[0]); XCTAssertEqual(b.sticker.id, Rewards.stickerCatalog[1])
        XCTAssertEqual(book.stickers.count, 2)
    }

    func testTheFlowerGrowsOncePerFinishedDayNotPerSession() {
        var book = RewardBook()
        XCTAssertTrue(book.finishSession(on: day(0)).flowerGrewToday)
        XCTAssertEqual(book.flowerStage, 1)
        let second = book.finishSession(on: day(0))
        XCTAssertFalse(second.flowerGrewToday, "a second session the same day does not grow it again")
        XCTAssertEqual(book.flowerStage, 1)
        XCTAssertEqual(book.streak(today: day(0)), 1)
    }

    func testTheFlowerBloomsAfterEnoughFinishedDaysThenANewSeedStarts() {
        var book = RewardBook()
        var last: RewardBook.Earned?
        for d in 0..<Rewards.flowerStages { last = book.finishSession(on: day(d)) }
        XCTAssertTrue(last!.flowerJustBloomed)
        XCTAssertEqual(last!.flowerStage, Rewards.flowerStages)
        XCTAssertEqual(book.bloomed, 1); XCTAssertEqual(book.flowerStage, 0, "a new seed")
        XCTAssertFalse(book.finishSession(on: day(Rewards.flowerStages)).flowerJustBloomed)
    }

    func testAMissedDayBreaksTheStreakButAnOpenTodayDoesNot() {
        var book = RewardBook()
        for d in 0..<3 { _ = book.finishSession(on: day(d)) }
        XCTAssertEqual(book.streak(today: day(2)), 3)
        XCTAssertEqual(book.streak(today: day(3)), 3, "today is not over: the run stands until the day passes")
        XCTAssertEqual(book.streak(today: day(4)), 0, "a whole day missed ends the run")
        _ = book.finishSession(on: day(4))
        XCTAssertEqual(book.streak(today: day(4)), 1, "starting over costs nothing else")
    }

    func testARestDayBridgesTheStreakAndAddsNothing() {
        var book = RewardBook()
        for d in 0..<3 { _ = book.finishSession(on: day(d)) }
        book.grantRestDay(day(3))
        XCTAssertEqual(book.streak(today: day(3)), 3, "the rest day does not count as a finished day")
        _ = book.finishSession(on: day(4))
        XCTAssertEqual(book.streak(today: day(4)), 4, "the run continues across the rest day")
        XCTAssertTrue(book.hasRestDay(day(3)))
    }

    func testARestDayAloneEarnsNothingButFinishingOnOneStillDoes() {
        var book = RewardBook()
        book.grantRestDay(day(0))
        XCTAssertEqual(book.flowerStage, 0, "granting a rest day gives no reward")
        XCTAssertTrue(book.stickers.isEmpty)
        // If the kid finishes anyway, nothing is taken away: the sticker, the flower and the streak count.
        let earned = book.finishSession(on: day(0))
        XCTAssertTrue(earned.flowerGrewToday)
        XCTAssertEqual(book.stickers.count, 1)
        XCTAssertEqual(earned.streak, 1)
    }

    func testASecondSessionOnTheDayOfTheBloomStillShowsTheBloom() {
        var book = RewardBook()
        for d in 0..<Rewards.flowerStages { _ = book.finishSession(on: day(d)) }
        let again = book.finishSession(on: day(Rewards.flowerStages - 1))
        XCTAssertEqual(again.flowerStage, Rewards.flowerStages, "not a fresh seed")
        XCTAssertTrue(again.flowerJustBloomed)
        XCTAssertFalse(again.flowerGrewToday)
        XCTAssertEqual(book.bloomed, 1, "the bloom is counted once")
        let next = book.finishSession(on: day(Rewards.flowerStages))
        XCTAssertEqual(next.flowerStage, 1, "the next day starts the new seed")
    }

    func testAStaleLegacyStreakIsNotCountedAsCurrent() throws {
        let old = Rewards.dayKey(day(-30))
        let json = #"{"nickname":"Old","streak":4,"lastStreakDay":"\#(old)","records":{}}"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(ChildProfile.self, from: json)
        XCTAssertEqual(p.rewards.streak(today: day(0)), 0, "a run that ended a month ago is over")
    }

    func testWeekStripMarksFinishedRestAndOpenDays() {
        var book = RewardBook()
        _ = book.finishSession(on: day(0)); book.grantRestDay(day(1)); _ = book.finishSession(on: day(2))
        let w = book.week(today: day(2))
        XCTAssertEqual(w.count, 7)
        XCTAssertEqual(w.map(\.mark).suffix(3), [.finished, .rest, .finished])
        XCTAssertEqual(w.filter(\.isToday).count, 1)
        XCTAssertTrue(w.last!.isToday)
    }

    func testRewardsOnlyAfterDoneAndAMissedCheckStillEarnsThem() throws {
        let g = try SkillGraph.loadBundled()
        let p = ChildProfile(nickname: "T", records: ["count20": SkillRecord(state: .passedAlone, reviewDue: day(30)), "parts5": SkillRecord(state: .passedAlone, reviewDue: day(30)), "make10": SkillRecord(state: .current)])
        let s = try SessionEngine(skill: g.skill("make10")!, graph: g, profile: p, seed: 1, now: { self.day(0) })
        try s.begin()
        if s.phase == .teach { try s.finishTeach() }
        XCTAssertNil(s.summary, "nothing is rewarded mid-session")
        XCTAssertTrue(s.profile.rewards.stickers.isEmpty)
        while s.phase != .close {
            let item = s.currentItem!
            let right: Answer = item.type == .multipleChoice ? .choice(item.correctChoice) : .tapped(item.target)
            let wrong: Answer = item.type == .multipleChoice ? .choice((item.correctChoice + 1) % item.choices.count) : .tapped(item.target + 1)
            try s.submit(s.phase == .doItAlone ? wrong : right)   // miss the check
            if s.phase == .teach { try s.finishTeach() }
        }
        XCTAssertFalse(s.summary!.passedAlone)
        XCTAssertEqual(s.profile.rewards.stickers.count, 1, "the streak and sticker are never lost to a not-yet check")
        XCTAssertEqual(s.summary!.streak, 1)
        XCTAssertEqual(s.summary!.earned.flowerStage, 1)
    }

    func testAnOlderStoredStreakIsKeptAsFinishedDays() throws {
        let yesterday = Rewards.dayKey(day(-1))
        let json = #"{"nickname":"Old","streak":3,"lastStreakDay":"\#(yesterday)","records":{}}"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(ChildProfile.self, from: json)
        XCTAssertEqual(p.rewards.streak(today: day(0)), 3)
    }

    func testRewardsSurviveStorage() throws {
        var book = RewardBook()
        for d in 0..<6 { _ = book.finishSession(on: day(d)) }
        book.grantRestDay(day(7))
        let data = try JSONEncoder().encode(book)
        XCTAssertEqual(try JSONDecoder().decode(RewardBook.self, from: data), book)
    }
}
