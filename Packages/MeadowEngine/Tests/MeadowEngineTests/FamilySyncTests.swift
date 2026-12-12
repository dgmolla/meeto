import XCTest
@testable import MeadowEngine

/// Piece 1 of the family-sync plan: two devices that each change their kids' book on their own end up with the same
/// book, and no merge loses a finished day, a rest day, a session, a sticker or a passed skill. The in-memory hub
/// stands in for whatever carries records between phones; the engine imports no such thing.
final class FamilySyncTests: XCTestCase {
    final class Hub {
        var inboxes: [String: [FamilyRecord]] = [:]
    }

    final class MemorySync: FamilySync {
        let name: String, hub: Hub
        init(name: String, hub: Hub) { self.name = name; self.hub = hub }
        let mode = FamilySyncMode.family
        func send(_ records: [FamilyRecord]) {
            for other in hub.inboxes.keys where other != name { hub.inboxes[other, default: []] += records }
        }
        func fetch() -> [FamilyRecord] { defer { hub.inboxes[name] = [] }; return hub.inboxes[name] ?? [] }
    }

    final class Device {
        let keeper: FamilyBookKeeper
        let notifier = SilentNotifier()
        var book = ProfileBook()
        let folder: URL
        init(_ name: String, hub: Hub) {
            hub.inboxes[name] = []
            folder = FileManager.default.temporaryDirectory.appending(path: "FamilySyncTests-\(UUID().uuidString)")
            let defaults = UserDefaults(suiteName: "family-sync-tests-\(name)-\(UUID().uuidString)")!
            keeper = FamilyBookKeeper(store: ProfileStore(file: folder.appending(path: "profiles.json"), defaults: defaults), sync: MemorySync(name: name, hub: hub))
        }
        deinit { try? FileManager.default.removeItem(at: folder) }
        func save(_ now: Date) { keeper.save(&book, notifier: notifier, now: now) }
        func edit(_ id: String, _ change: (inout ChildProfile) -> Void) throws {
            var p = try XCTUnwrap(book.profiles.first { $0.id == id })
            change(&p)
            try book.update(p)
        }
        func kid(_ id: String) throws -> ChildProfile { try XCTUnwrap(book.profiles.first { $0.id == id }) }
    }

    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: t0) ?? t0 }
    func at(_ minutes: Int) -> Date { t0.addingTimeInterval(Double(minutes) * 60) }

    var hub: Hub!
    var a: Device!, b: Device!
    var maya = ""

    /// Both phones hold Maya, as after a first sync.
    override func setUpWithError() throws {
        hub = Hub()
        a = Device("a", hub: hub); b = Device("b", hub: hub)
        maya = try a.book.add(nickname: "Maya", ageGuess: 7).id
        exchange(at(0))
    }

    /// Saves each phone twice, so each has sent and each has read what the other sent.
    func exchange(_ now: Date) {
        a.save(now); b.save(now); a.save(now); b.save(now)
    }

    // MARK: Merge rules

    func testTwoPhonesThatChangeDifferentThingsEndWithTheSameBook() throws {
        try a.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)); p.records["count20"] = SkillRecord(state: .passedAlone, lastCheck: day(0)) }
        try b.edit(maya) { p in p.rewards.grantRestDay(day(1)); p.ageGuess = 8 }
        exchange(at(10))
        XCTAssertEqual(a.book.profiles.map(\.id), [maya])
        XCTAssertEqual(try a.kid(maya), try b.kid(maya))
        XCTAssertEqual(try a.kid(maya).rewards.finishedDays, [Rewards.dayKey(day(0))])
        XCTAssertEqual(try a.kid(maya).rewards.restDays, [Rewards.dayKey(day(1))])
    }

    func testAFinishedDayOnOnePhoneIsNeverLost() throws {
        try a.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)) }
        try b.edit(maya) { p in _ = p.rewards.finishSession(on: day(1)) }
        exchange(at(10))
        for d in [a!, b!] { XCTAssertEqual(try d.kid(maya).rewards.finishedDays, [Rewards.dayKey(day(0)), Rewards.dayKey(day(1))]) }
    }

    func testARestDayOnOnePhoneIsNeverLost() throws {
        try a.edit(maya) { $0.rewards.grantRestDay(day(0)) }
        try b.edit(maya) { $0.nickname = "Maya B" }
        exchange(at(10))
        XCTAssertEqual(try b.kid(maya).rewards.restDays, [Rewards.dayKey(day(0))])
    }

    func testASessionOnOnePhoneIsNeverLost() throws {
        let one = SessionLogEntry(day: Rewards.dayKey(day(0)), skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true)
        let two = SessionLogEntry(day: Rewards.dayKey(day(1)), skillId: "parts5", minutes: 10, problems: 12, firstTry: 9, passedAlone: false)
        try a.edit(maya) { $0.sessionLog = [one] }
        try b.edit(maya) { $0.sessionLog = [two] }
        exchange(at(10))
        for d in [a!, b!] { XCTAssertEqual(try d.kid(maya).sessionLog, [one, two]) }
    }

    func testTwoIdenticalSessionsOnTheSamePhoneStayTwo() throws {
        let s = SessionLogEntry(day: Rewards.dayKey(day(0)), skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true)
        try a.edit(maya) { $0.sessionLog = [s, s] }
        exchange(at(10))
        XCTAssertEqual(try b.kid(maya).sessionLog, [s, s])
    }

    func testAStickerOnOnePhoneIsNeverLost() throws {
        try a.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)) }
        try b.edit(maya) { p in _ = p.rewards.finishSession(on: day(1)) }
        exchange(at(10))
        XCTAssertEqual(try a.kid(maya).rewards.stickers.map(\.day), [Rewards.dayKey(day(0)), Rewards.dayKey(day(1))])
    }

    func testAPassedSkillIsNotLostToAPhoneThatNeverCheckedIt() throws {
        try a.edit(maya) { $0.records["count20"] = SkillRecord(state: .mastered, lastCheck: day(0)) }
        try b.edit(maya) { $0.records["count20"] = SkillRecord(state: .current) }
        exchange(at(10))
        XCTAssertEqual(try b.kid(maya).records["count20"]?.state, .mastered)
        XCTAssertEqual(try a.kid(maya).records["count20"]?.state, .mastered)
    }

    func testTheLaterCheckWinsPerSkill() throws {
        try a.edit(maya) { $0.records["count20"] = SkillRecord(state: .passedAlone, lastCheck: day(1)); $0.records["parts5"] = SkillRecord(state: .current, lastCheck: day(0)) }
        try b.edit(maya) { $0.records["count20"] = SkillRecord(state: .current, lastCheck: day(0)); $0.records["parts5"] = SkillRecord(state: .passedAlone, lastCheck: day(1)) }
        exchange(at(10))
        for d in [a!, b!] {
            XCTAssertEqual(try d.kid(maya).records["count20"]?.state, .passedAlone)
            XCTAssertEqual(try d.kid(maya).records["parts5"]?.state, .passedAlone)
        }
    }

    func testTheLaterEditWinsTheNickname() throws {
        try a.edit(maya) { $0.nickname = "Maya A" }
        a.save(at(10))
        try b.edit(maya) { $0.nickname = "Maya B" }
        b.save(at(20))
        exchange(at(30))
        for d in [a!, b!] { XCTAssertEqual(try d.kid(maya).nickname, "Maya B") }
    }

    func testTheLaterEditWinsThePlan() throws {
        var early = ParentPlan(); early.deadline = TimeOfDay(18, 0)
        var late = ParentPlan(); late.deadline = TimeOfDay(20, 0)
        try b.edit(maya) { $0.saveParentPlan(late, now: day(0)) }
        b.save(at(20))
        try a.edit(maya) { $0.saveParentPlan(early, now: day(0)) }
        a.save(at(10))
        exchange(at(30))
        for d in [a!, b!] { XCTAssertEqual(try d.kid(maya).loop.plan.deadline, TimeOfDay(20, 0)) }
    }

    func testAPlanNobodySetUpNeverBeatsOneSetUpEarlier() throws {
        var plan = ParentPlan(); plan.deadline = TimeOfDay(17, 30)
        try a.edit(maya) { $0.saveParentPlan(plan, now: day(0)) }
        a.save(at(10))
        try b.edit(maya) { $0.nickname = "Maya B" }   // b's untouched plan is saved later than a's setup
        b.save(at(20))
        exchange(at(30))
        XCTAssertEqual(try b.kid(maya).loop.plan.deadline, TimeOfDay(17, 30))
        XCTAssertTrue(try b.kid(maya).loop.setUp)
    }

    func testTheFlowerCountsADayBothPhonesFinishedOnce() throws {
        // Both finish day 0; a also day 1, b also day 2. Three days finished, so three stages, never four or five.
        try a.edit(maya) { p in for n in [0, 1] { _ = p.rewards.finishSession(on: day(n)) } }
        try b.edit(maya) { p in for n in [0, 2] { _ = p.rewards.finishSession(on: day(n)) } }
        exchange(at(10))
        for d in [a!, b!] {
            let r = try d.kid(maya).rewards
            XCTAssertEqual(r.finishedDays.count, 3)
            XCTAssertEqual(r.bloomed * Rewards.flowerStages + r.flowerStage, 3)
        }
    }

    func testTheFlowerBloomsOnceWhenTheMergedDaysReachTheTop() throws {
        try a.edit(maya) { p in for n in 0..<3 { _ = p.rewards.finishSession(on: day(n)) } }
        try b.edit(maya) { p in for n in 2..<5 { _ = p.rewards.finishSession(on: day(n)) } }
        exchange(at(10))
        let r = try a.kid(maya).rewards
        XCTAssertEqual(r.finishedDays.count, 5)
        XCTAssertEqual(r.bloomed, 1)
        XCTAssertEqual(r.flowerStage, 0)
    }

    func testAMissOnePhoneRecordedIsDroppedWhenTheOtherFinishedThatDay() throws {
        try a.edit(maya) { $0.loop.missedDays = [Rewards.dayKey(day(0))] }
        try b.edit(maya) { _ = $0.rewards.finishSession(on: day(0)) }
        exchange(at(10))
        for d in [a!, b!] { XCTAssertEqual(try d.kid(maya).loop.missedDays, []) }
    }

    func testARemovedKidStaysRemovedAndTheirRemindersAreCancelled() throws {
        try b.edit(maya) { $0.nickname = "Maya B" }   // an edit later than the removal still does not bring them back
        try Reminders.removeKid(maya, from: &a.book, notifier: a.notifier)
        a.save(at(10))
        b.save(at(20))
        exchange(at(30))
        XCTAssertTrue(a.book.profiles.isEmpty)
        XCTAssertTrue(b.book.profiles.isEmpty)
        let cancelled = Set(Reminders.IDs(kid: maya).all)
        XCTAssertFalse(b.notifier.scheduled.keys.contains(where: cancelled.contains))
    }

    func testARemovalOnOnePhoneCancelsTheOtherPhonesScheduledReminders() throws {
        var plan = ParentPlan(); plan.deadline = TimeOfDay(19, 0)
        try b.edit(maya) { $0.saveParentPlan(plan, now: t0) }
        b.save(at(5)); a.save(at(5))
        Reminders.sync(try b.kid(maya), notifier: b.notifier, now: t0)
        XCTAssertFalse(b.notifier.scheduled.isEmpty, "the reminders were planned")
        try a.book.remove(id: maya)
        exchange(at(30))
        XCTAssertTrue(b.notifier.scheduled.isEmpty)
    }

    func testAFourthKidIsKeptWhenEachPhoneHoldsThree() throws {
        let b2 = try b.book.add(nickname: "Leo", ageGuess: 6).id
        let b3 = try b.book.add(nickname: "Ada", ageGuess: 8).id
        let a2 = try a.book.add(nickname: "Zoe", ageGuess: 5).id
        exchange(at(10))
        for d in [a!, b!] { XCTAssertEqual(Set(d.book.profiles.map(\.id)), [maya, a2, b2, b3]) }
        XCTAssertEqual(a.keeper.store.load().profiles.count, 4, "saved with every kid")
    }

    func testTheActiveKidAndAlertSettingsStayOnTheirPhone() throws {
        let leo = try b.book.add(nickname: "Leo", ageGuess: 6).id
        try b.book.select(id: leo)
        try b.edit(maya) { $0.loop.alertedDay = "2023-11-14"; $0.loop.doneNotedDay = "2023-11-14" }
        exchange(at(10))
        XCTAssertEqual(a.book.activeId, maya)
        XCTAssertNil(try a.kid(maya).loop.alertedDay)
        XCTAssertNil(try a.kid(maya).loop.doneNotedDay)
        XCTAssertEqual(try b.kid(maya).loop.alertedDay, "2023-11-14")
    }

    // MARK: Records, and the default

    func testOnlyWhatChangedIsSent() throws {
        let p = try a.kid(maya)
        let before = FamilyRecords.split(p, now: at(0))
        let ledger = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        var changed = p
        changed.nickname = "Maya B"
        let after = FamilyRecords.split(changed, previous: ledger, now: at(5))
        XCTAssertEqual(FamilyRecords.diff(previous: ledger, current: after).map(\.kind), [.kid])
        XCTAssertEqual(FamilyRecords.diff(previous: ledger, current: before), [])
    }

    func testRecordsSurviveTheTripThroughJSON() throws {
        var p = try a.kid(maya)
        _ = p.rewards.finishSession(on: day(0))
        p.records["count20"] = SkillRecord(state: .passedAlone, lastCheck: day(0))
        let records = FamilyRecords.split(p, now: at(0))
        let back = try JSONDecoder().decode([FamilyRecord].self, from: JSONEncoder().encode(records))
        XCTAssertEqual(back, records)
        XCTAssertTrue(records.allSatisfy { $0.kidId == maya })
    }

    func testDeviceOnlySyncSavesTheFileAndDoesNothingElse() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FamilySyncTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = UserDefaults(suiteName: "family-sync-tests-device-only")!
        let store = ProfileStore(file: folder.appending(path: "profiles.json"), defaults: defaults)
        let keeper = FamilyBookKeeper(store: store)
        let notifier = SilentNotifier()
        var book = ProfileBook()
        _ = try book.add(nickname: "Maya", ageGuess: 7)
        XCTAssertTrue(keeper.save(&book, notifier: notifier, now: t0))
        XCTAssertEqual(keeper.sync.mode, .deviceOnly)
        XCTAssertEqual(store.load(), book)
        XCTAssertTrue(notifier.scheduled.isEmpty)
        XCTAssertEqual(try JSONDecoder().decode(ProfileBook.self, from: Data(contentsOf: store.file)), book)
    }
}
