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
        let suite: String
        init(_ name: String, hub: Hub) {
            hub.inboxes[name] = []
            folder = FileManager.default.temporaryDirectory.appending(path: "FamilySyncTests-\(UUID().uuidString)")
            suite = "family-sync-tests-\(name)-\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suite)!
            keeper = FamilyBookKeeper(store: ProfileStore(file: folder.appending(path: "profiles.json"), defaults: defaults), sync: MemorySync(name: name, hub: hub))
        }
        deinit { try? FileManager.default.removeItem(at: folder); UserDefaults.standard.removePersistentDomain(forName: suite) }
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
        try a.edit(maya) { $0.records["count20"] = SkillRecord(state: .mastered, lastCheck: day(0)); $0.records["parts5"] = SkillRecord(state: .current) }
        a.save(at(5))   // a's unchecked parts5 is the earlier edit, b's count20 the later one: each side is the later edit once
        try b.edit(maya) { $0.records["count20"] = SkillRecord(state: .current); $0.records["parts5"] = SkillRecord(state: .passedAlone, lastCheck: day(0)) }
        b.save(at(15))
        exchange(at(20))
        XCTAssertEqual(try a.kid(maya).records["parts5"]?.state, .passedAlone)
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
        // A phone that holds Maya without ever having synced her saves later than a's plan setup.
        let c = Device("c", hub: hub)
        c.book = b.book
        var plan = ParentPlan(); plan.deadline = TimeOfDay(17, 30)
        try a.edit(maya) { $0.saveParentPlan(plan, now: day(0)) }
        a.save(at(10))
        c.save(at(20))
        a.save(at(30)); c.save(at(30)); a.save(at(30))
        XCTAssertEqual(try c.kid(maya).loop.plan.deadline, TimeOfDay(17, 30))
        XCTAssertTrue(try c.kid(maya).loop.setUp)
    }

    func testTheSameDayFinishedOnOnePhoneAndRestOnTheOtherKeepsBoth() throws {
        try a.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)); p.rewards.grantRestDay(day(1)) }
        a.save(at(10))
        try b.edit(maya) { p in p.rewards.grantRestDay(day(0)); _ = p.rewards.finishSession(on: day(1)) }
        b.save(at(20))
        exchange(at(30))
        for d in [a!, b!] {
            let r = try d.kid(maya).rewards
            XCTAssertEqual(r.finishedDays, [Rewards.dayKey(day(0)), Rewards.dayKey(day(1))])
            XCTAssertEqual(r.restDays, [Rewards.dayKey(day(0)), Rewards.dayKey(day(1))])
        }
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
            XCTAssertEqual(r.stickers.count, 4, "a sticker is earned per session, so both phones' day-0 stickers stay")
        }
    }

    /// Records reach a phone in batches, so the batch that holds the flower of two days can arrive before the batch that
    /// holds the first day.
    func testAFlowerThatArrivesBeforeOneOfItsDaysDoesNotCountThatDayTwice() throws {
        try a.edit(maya) { _ = $0.rewards.finishSession(on: day(0)) }
        let afterOne = FamilyRecords.split(try a.kid(maya), now: at(5))
        try a.edit(maya) { _ = $0.rewards.finishSession(on: day(1)) }
        let afterTwo = FamilyRecords.split(try a.kid(maya), now: at(6))
        let secondBatch = afterTwo.filter { [.kid, .growth].contains($0.kind) || $0.id.hasSuffix(Rewards.dayKey(day(1))) }
        let firstBatch = afterOne.filter { $0.kind == .growth || $0.id.hasSuffix(Rewards.dayKey(day(0))) }
        let first = FamilyMerge.apply(secondBatch, to: ProfileBook(), ledger: FamilyLedger(), now: at(10))
        let own = FamilyRecords.split(try XCTUnwrap(first.book.profiles.first), previous: first.ledger.records, now: at(11))
        let second = FamilyMerge.apply(firstBatch + own, to: first.book, ledger: first.ledger, now: at(12))
        let rewards = try XCTUnwrap(second.book.profiles.first).rewards
        XCTAssertEqual(rewards.finishedDays, [Rewards.dayKey(day(0)), Rewards.dayKey(day(1))])
        XCTAssertEqual(rewards.bloomed * Rewards.flowerStages + rewards.flowerStage, 2)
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

    func testARemovedKidStaysRemoved() throws {
        try b.edit(maya) { $0.nickname = "Maya B" }   // an edit later than the removal still does not bring them back
        try Reminders.removeKid(maya, from: &a.book, notifier: a.notifier)
        a.save(at(10))
        b.save(at(20))
        exchange(at(30))
        XCTAssertTrue(a.book.profiles.isEmpty)
        XCTAssertTrue(b.book.profiles.isEmpty)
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

    /// MDW-186 piece 4: a grown-up on another Apple Account joins the family with kids and days of their own; local kids merge in.
    func testAPhoneThatWorkedAloneAndThenJoinsTheFamilyKeepsItsKidsAndGivesThemToTheFamily() throws {
        try a.edit(maya) { _ = $0.rewards.finishSession(on: day(0)) }
        exchange(at(5))
        let c = Device("c", hub: hub)
        c.keeper.sync = DeviceOnlySync()
        let leo = try c.book.add(nickname: "Leo", ageGuess: 6).id
        try c.edit(leo) { p in _ = p.rewards.finishSession(on: day(1)); p.records["count20"] = SkillRecord(state: .passedAlone, lastCheck: day(1)) }
        c.save(at(6))
        XCTAssertEqual(c.book.profiles.map(\.id), [leo], "alone, nothing has arrived")

        c.keeper.sync = MemorySync(name: "c", hub: hub)
        c.keeper.resendEverything()
        a.keeper.resendEverything()   // the hub keeps no history; the family's store hands a newcomer every record
        a.save(at(10)); c.save(at(10)); a.save(at(11)); c.save(at(11)); b.save(at(12))
        for d in [a!, b!, c] { XCTAssertEqual(Set(d.book.profiles.map(\.id)), [maya, leo]) }
        XCTAssertEqual(try a.kid(leo).rewards.finishedDays, [Rewards.dayKey(day(1))])
        XCTAssertEqual(try c.kid(maya).rewards.finishedDays, [Rewards.dayKey(day(0))])
        XCTAssertEqual(try b.kid(leo).records["count20"]?.state, .passedAlone)
    }

    func testTheActiveKidAndAlertSettingsStayOnTheirPhone() throws {
        let leo = try b.book.add(nickname: "Leo", ageGuess: 6).id
        try b.book.select(id: leo)
        try b.edit(maya) { $0.loop.alertedDay = "2023-11-14"; $0.loop.doneNotedDay = "2023-11-14" }
        try a.edit(maya) { $0.nickname = "Maya A" }   // b merges this kid, and must keep its own alert days
        exchange(at(10))
        XCTAssertEqual(a.book.activeId, maya)
        XCTAssertNil(try a.kid(maya).loop.alertedDay)
        XCTAssertNil(try a.kid(maya).loop.doneNotedDay)
        XCTAssertEqual(try b.kid(maya).nickname, "Maya A")
        XCTAssertEqual(try b.kid(maya).loop.alertedDay, "2023-11-14")
        XCTAssertEqual(try b.kid(maya).loop.doneNotedDay, "2023-11-14")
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

    /// Counts what the keeper asks of a sync that says it is device-only.
    final class SpySync: FamilySync {
        let mode = FamilySyncMode.deviceOnly
        var calls = 0
        func send(_ records: [FamilyRecord]) { calls += 1 }
        func fetch() -> [FamilyRecord] { calls += 1; return [] }
    }

    func testDeviceOnlySyncSavesTheFileAndNeverAsksTheSync() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FamilySyncTests-\(UUID().uuidString)")
        let suite = "family-sync-tests-device-only-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(at: folder); UserDefaults.standard.removePersistentDomain(forName: suite) }
        let store = ProfileStore(file: folder.appending(path: "profiles.json"), defaults: UserDefaults(suiteName: suite)!)
        let spy = SpySync()
        let keeper = FamilyBookKeeper(store: store, sync: spy)
        let notifier = SilentNotifier()
        var book = ProfileBook()
        var maya = try book.add(nickname: "Maya", ageGuess: 7)
        maya.saveParentPlan(ParentPlan(), now: t0)
        try book.update(maya)
        XCTAssertTrue(keeper.save(&book, notifier: notifier, now: t0))
        XCTAssertEqual(spy.calls, 0)
        XCTAssertEqual(store.load(), book)
        XCTAssertTrue(notifier.scheduled.isEmpty, "the keeper plans nothing when no one else sends")
        XCTAssertEqual(FamilyBookKeeper().sync.mode, .deviceOnly, "the default is device-only")
    }

    // MARK: Delivery order, and what stamps an edit

    func testAKidAddedAndEditedBeforeTheOtherPhoneReadsArrivesOnce() throws {
        let leo = try b.book.add(nickname: "Leo", ageGuess: 6).id
        b.save(at(10))
        // The second save re-sends the kid record with new words, so a build that trusts the first copy shows "Leo".
        try b.edit(leo) { p in p.nickname = "Leo B"; p.rewards.grantRestDay(day(0)); _ = p.rewards.finishSession(on: day(0)); p.records["count20"] = SkillRecord(state: .current, lastCheck: day(0)) }
        b.save(at(20))
        a.save(at(30)); b.save(at(30)); a.save(at(30))
        let arrived = try a.kid(leo)
        XCTAssertEqual(arrived.nickname, "Leo B")
        XCTAssertEqual(arrived.rewards.finishedDays, [Rewards.dayKey(day(0))])
        XCTAssertEqual(arrived.rewards.restDays, [Rewards.dayKey(day(0))])
        XCTAssertEqual(arrived.rewards.stickers.count, 1)
        XCTAssertEqual(arrived, try b.kid(leo))
    }

    func testAnyOrderOfDeliveryGivesTheSameKid() throws {
        try a.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)); p.nickname = "Maya A" }
        a.save(at(10))
        try a.edit(maya) { p in _ = p.rewards.finishSession(on: day(1)) }
        a.save(at(20))
        let first = hub.inboxes["b"] ?? []
        for order in [first, Array(first.reversed())] {
            let applied = FamilyMerge.apply(order, to: ProfileBook(), ledger: FamilyLedger(), now: at(30))
            XCTAssertEqual(applied.book.profiles.first?.rewards.finishedDays.count, 2)
            XCTAssertEqual(applied.book.profiles.first?.rewards.stickers.count, 2)
            XCTAssertEqual(applied.book.profiles.first?.nickname, "Maya A")
        }
        let forward = FamilyMerge.apply(first, to: ProfileBook(), ledger: FamilyLedger(), now: at(30)).book
        let backward = FamilyMerge.apply(Array(first.reversed()), to: ProfileBook(), ledger: FamilyLedger(), now: at(30)).book
        XCTAssertEqual(forward, backward)
    }

    func testASessionOnOnePhoneNeverUndoesARenameMadeEarlierOnAnother() throws {
        try a.edit(maya) { $0.nickname = "Maya A" }
        a.save(at(10))
        try b.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)); p.streak = 1; p.answerSeconds["add"] = [3.5] }
        b.save(at(20))
        exchange(at(30))
        for d in [a!, b!] {
            XCTAssertEqual(try d.kid(maya).nickname, "Maya A")
            XCTAssertEqual(try d.kid(maya).answerSeconds["add"], [3.5])
        }
    }

    func testADailyOpenOnOnePhoneNeverUndoesAPlanEditedEarlierOnAnother() throws {
        try a.edit(maya) { $0.saveParentPlan(ParentPlan(), now: day(0)) }
        exchange(at(5))
        var edited = ParentPlan(); edited.deadline = TimeOfDay(20, 30)
        try a.edit(maya) { $0.saveParentPlan(edited, now: day(0)) }
        a.save(at(10))
        try b.edit(maya) { $0.reconcileLoop(now: day(3)) }
        XCTAssertNotNil(try b.kid(maya).loop.lastReconciledDay)
        b.save(at(20))
        exchange(at(30))
        for d in [a!, b!] { XCTAssertEqual(try d.kid(maya).loop.plan.deadline, TimeOfDay(20, 30)) }
        XCTAssertEqual(try a.kid(maya).loop.lastReconciledDay, try b.kid(maya).loop.lastReconciledDay)
    }

    func testTwoSessionsOnTheSameDayOnTwoPhonesStayTwo() throws {
        try a.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)); p.sessionLog = [SessionLogEntry(day: Rewards.dayKey(day(0)), skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true)] }
        try b.edit(maya) { p in _ = p.rewards.finishSession(on: day(0)); p.sessionLog = [SessionLogEntry(day: Rewards.dayKey(day(0)), skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true)] }
        exchange(at(10))
        for d in [a!, b!] {
            XCTAssertEqual(try d.kid(maya).sessionLog.count, 2)
            XCTAssertEqual(try d.kid(maya).rewards.stickers.count, 2)
            XCTAssertEqual(try d.kid(maya).rewards.finishedDays.count, 1)
        }
    }

    /// A phone lists a day's sessions in the order it finished them, so a phone that merged them must list them that way too,
    /// whichever way their random uids sort.
    func testOneDaysSessionsAndStickersShowInTheOrderTheirPhoneMadeThemOnEveryPhone() throws {
        let today = Rewards.dayKey(day(0))
        let first = "B6F1C2D4-7A35-4E1B-9C0D-2F8E6A1B3C51", second = "A1E7D9F0-3B62-4C8A-8E5F-7D0C4B2A9E16"   // sort against the order made
        try a.edit(maya) { p in
            _ = p.rewards.finishSession(on: day(0))
            p.logSession(SessionLogEntry(day: today, skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true, uid: first))
            _ = p.rewards.finishSession(on: day(0))
            p.logSession(SessionLogEntry(day: today, skillId: "parts5", minutes: 12, problems: 12, firstTry: 9, passedAlone: false, uid: second))
            p.rewards.stickers[0].uid = first; p.rewards.stickers[1].uid = second
        }
        exchange(at(10))
        for d in [a!, b!] {
            XCTAssertEqual(try d.kid(maya).sessionLog.map(\.uid), [first, second])
            XCTAssertEqual(try d.kid(maya).rewards.stickers.map(\.uid), [first, second])
        }
    }

    /// Records arrive in batches, so a phone can hold the second of another phone's sessions of a day without the first. A
    /// session it then finishes that day comes after both, on both phones.
    func testASessionFinishedOnAPartlyArrivedDayComesAfterItOnEveryPhone() throws {
        let today = Rewards.dayKey(day(0))
        let bFirst = "C4A8E2B6-1D3F-4A7C-9B5E-0F2D8C6A4E13", bSecond = "B2D6F0A4-8C1E-4B3D-A7F9-5E0C2A8D6B47"
        let aOwn = "A9C3E7B1-5F2D-4E8A-B6C0-3D7F1A5E9C82"   // sorts before both of b's
        try b.edit(maya) { p in
            p.logSession(SessionLogEntry(day: today, skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true, uid: bFirst))
            p.logSession(SessionLogEntry(day: today, skillId: "parts5", minutes: 12, problems: 12, firstTry: 9, passedAlone: false, uid: bSecond))
        }
        b.save(at(10))
        func isBFirst(_ r: FamilyRecord) -> Bool { if case let .session(e) = r.body { return e.uid == bFirst } else { return false } }
        let held = (hub.inboxes["a"] ?? []).filter(isBFirst)
        hub.inboxes["a"] = (hub.inboxes["a"] ?? []).filter { !isBFirst($0) }
        a.save(at(20))
        XCTAssertEqual(try a.kid(maya).sessionLog.map(\.uid), [bSecond])
        try a.edit(maya) { p in
            p.logSession(SessionLogEntry(day: today, skillId: "add10", minutes: 6, problems: 12, firstTry: 11, passedAlone: true, uid: aOwn))
        }
        hub.inboxes["a", default: []] += held
        exchange(at(30))
        for d in [a!, b!] { XCTAssertEqual(try d.kid(maya).sessionLog.map(\.uid), [bFirst, bSecond, aOwn]) }
    }

    func testKidsMergedIntoAnEmptyBookLeaveOneSelected() throws {
        let c = Device("c", hub: hub)
        hub.inboxes["c"] = FamilyRecords.split(try a.kid(maya), now: at(0))   // what a joining phone is sent
        c.save(at(10))
        XCTAssertEqual(c.book.profiles.map(\.id), [maya])
        XCTAssertEqual(c.book.activeId, maya)
    }

    func testStoredSessionsAndStickersWithoutANameGetTheSameNameOnEveryPhone() throws {
        let sticker = Data(#"{"id":"sun","day":"2023-11-14"}"#.utf8)
        let session = Data(#"{"day":"2023-11-14","skillId":"count20","minutes":8,"problems":12,"firstTry":10,"passedAlone":true}"#.utf8)
        let one = try JSONDecoder().decode(EarnedSticker.self, from: sticker), two = try JSONDecoder().decode(EarnedSticker.self, from: sticker)
        XCTAssertEqual(one.uid, two.uid)
        let s1 = try JSONDecoder().decode(SessionLogEntry.self, from: session), s2 = try JSONDecoder().decode(SessionLogEntry.self, from: session)
        XCTAssertEqual(s1.uid, s2.uid)
        XCTAssertTrue(s1.uid.hasPrefix("old-"))
        XCTAssertFalse(s1.uid.contains("count20"), "the session's words are hashed, not copied into the name")
        XCTAssertNotEqual(one.uid, EarnedSticker(id: "sun", day: "2023-11-14").uid)
    }
}
