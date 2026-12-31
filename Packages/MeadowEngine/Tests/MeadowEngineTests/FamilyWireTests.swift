import XCTest
@testable import MeadowEngine

/// MDW-186 piece 3: a family's records go to iCloud with every kid field sealed, and a relaunched phone does not
/// re-stamp its records as new edits.
final class FamilyWireTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    func kid() throws -> ChildProfile {
        var book = ProfileBook()
        var p = try book.add(nickname: "Maya Rose", ageGuess: 7)
        _ = p.rewards.finishSession(on: t0)
        p.logSession(SessionLogEntry(day: Rewards.dayKey(t0), skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true))
        p.records["count20"] = SkillRecord(state: .passedAlone, lastCheck: t0)
        return p
    }

    func testOnlyTheKindIsReadableOutsideTheSealedPayloadAndNoNameShowsASkillOrADay() throws {
        let p = try kid()
        for r in FamilyRecords.split(p, now: t0) {
            let wire = try FamilyWire(r)
            XCTAssertEqual(Set(wire.plain.keys), [FamilyWire.kindKey], r.id)
            let readable = ([wire.name] + wire.plain.values).joined(separator: " ")
            for secret in ["Maya", "count20", Rewards.dayKey(t0), p.id] { XCTAssertFalse(readable.contains(secret), "\(secret) is readable in \(r.id)") }
        }
        let kidRecord = try XCTUnwrap(FamilyRecords.split(p, now: t0).first { $0.kind == .kid })
        XCTAssertTrue(String(decoding: try FamilyWire(kidRecord).sealed, as: UTF8.self).contains("Maya Rose"))
    }

    func testEveryRecordComesBackFromItsWireFormUnchanged() throws {
        for r in FamilyRecords.split(try kid(), now: t0) {
            XCTAssertEqual(try FamilyWire(r).record(), r, r.id)
        }
    }

    func testAPayloadFromAnotherNameOrANewerBuildIsSkipped() throws {
        let r = try XCTUnwrap(FamilyRecords.split(try kid(), now: t0).first)
        var wire = try FamilyWire(r)
        wire.name = "someone-else"
        XCTAssertNil(wire.record())
        XCTAssertNil(FamilyWire(name: r.id, plain: [:], sealed: Data("{\"future\":1}".utf8)).record())
    }

    func testARelaunchedPhoneKeepsTheEditTimesItSentSoAnotherPhonesLaterEditStillWins() throws {
        let hub = FamilySyncTests.Hub()
        let a = FamilySyncTests.Device("a", hub: hub), b = FamilySyncTests.Device("b", hub: hub)
        let maya = try a.book.add(nickname: "Maya", ageGuess: 7).id
        for _ in 0..<2 { a.save(t0); b.save(t0) }
        try b.edit(maya) { $0.nickname = "Maya B" }
        b.save(t0.addingTimeInterval(60))
        // Phone a is relaunched an hour later: a new keeper, the same files and the same sync.
        let relaunched = FamilyBookKeeper(store: a.keeper.store, sync: a.keeper.sync)
        var book = relaunched.load()
        relaunched.save(&book, notifier: SilentNotifier(), now: t0.addingTimeInterval(3600))
        relaunched.save(&book, notifier: SilentNotifier(), now: t0.addingTimeInterval(3600))
        XCTAssertEqual(book.profiles.first?.nickname, "Maya B")
    }

    func testTurningSyncBackOnDoesNotLetAnOlderNicknameOverwriteAnotherPhonesLaterRename() throws {
        let hub = FamilySyncTests.Hub()
        let a = FamilySyncTests.Device("a", hub: hub), b = FamilySyncTests.Device("b", hub: hub)
        let maya = try a.book.add(nickname: "Maya", ageGuess: 7).id
        for _ in 0..<2 { a.save(t0); b.save(t0) }
        let sync = a.keeper.sync
        a.keeper.sync = DeviceOnlySync()          // switched off on a
        try b.edit(maya) { $0.nickname = "Maya B" }
        b.save(t0.addingTimeInterval(60))
        a.save(t0.addingTimeInterval(120))
        a.keeper.sync = sync                      // switched on again an hour later
        a.keeper.resendEverything()
        a.save(t0.addingTimeInterval(3600)); b.save(t0.addingTimeInterval(3600)); a.save(t0.addingTimeInterval(3600))
        XCTAssertEqual(try a.kid(maya).nickname, "Maya B")
        XCTAssertEqual(try b.kid(maya).nickname, "Maya B")
    }

    // MARK: A store that keeps one copy per name

    /// iCloud as the engine sees it: one record per name, the last save wins unless the sender merges first.
    final class OneCopyStore {
        var copies: [String: (version: Int, record: FamilyRecord)] = [:]
    }

    /// A phone's side of such a store, built from the same replica the app uses.
    final class OneCopySync: FamilySync {
        let mode = FamilySyncMode.family
        let store: OneCopyStore
        var replica = FamilyReplica()
        var seen: [String: Int] = [:]
        var inbox: [FamilyRecord] = []
        init(_ store: OneCopyStore) { self.store = store }

        func send(_ records: [FamilyRecord]) {
            var changes = replica.stage(records)
            var saves = changes.save
            while let name = saves.popLast() {
                if let held = store.copies[name], held.version != seen[name] {
                    // The store has a version this phone never saw: merge it in, as a conflict answer would, and save the merge.
                    seen[name] = held.version
                    let absorbed = replica.absorb(held.record)
                    if absorbed.kept { inbox.append(held.record) }
                }
                guard let record = replica.latest[name] else { continue }
                let version = (store.copies[name]?.version ?? 0) + 1
                store.copies[name] = (version, record)
                seen[name] = version
            }
            for name in changes.delete { store.copies[name] = nil; seen[name] = nil }
            changes = .init()
        }

        func fetch() -> [FamilyRecord] {
            for (name, held) in store.copies.sorted(by: { $0.key < $1.key }) where held.version != seen[name] {
                seen[name] = held.version
                let absorbed = replica.absorb(held.record)
                if absorbed.kept { inbox.append(held.record) }
                if absorbed.changes.save.contains(name), let mine = replica.latest[name] {
                    store.copies[name] = (held.version + 1, mine); seen[name] = held.version + 1
                }
                for gone in absorbed.changes.delete { store.copies[gone] = nil }
            }
            defer { inbox = [] }
            return inbox
        }
    }

    func device(_ name: String, store: OneCopyStore) -> (FamilySyncTests.Device, FamilySyncTests.Hub) {
        let hub = FamilySyncTests.Hub()
        let d = FamilySyncTests.Device(name, hub: hub)
        d.keeper.sync = OneCopySync(store)
        return (d, hub)
    }

    func testAThirdPhoneJoiningAfterTwoPhonesChangedDifferentThingsAtOnceGetsBothChanges() throws {
        let store = OneCopyStore()
        let (a, _) = device("a", store: store), (b, _) = device("b", store: store), (c, _) = device("c", store: store)
        let maya = try a.book.add(nickname: "Maya", ageGuess: 7).id
        a.save(t0); b.save(t0); b.save(t0)
        // Both change the same record before either hears of the other: a's answer times, b's streak. The store keeps one copy.
        try a.edit(maya) { $0.answerSeconds["count"] = [1.5, 2.5] }
        try b.edit(maya) { _ = $0.rewards.finishSession(on: t0.addingTimeInterval(60)); $0.streak = 4; $0.lastStreakDay = Rewards.dayKey(t0.addingTimeInterval(60)) }
        a.save(t0.addingTimeInterval(61)); b.save(t0.addingTimeInterval(62))
        a.save(t0.addingTimeInterval(63)); b.save(t0.addingTimeInterval(63))
        c.save(t0.addingTimeInterval(120)); c.save(t0.addingTimeInterval(120))
        let joined = try c.kid(maya)
        XCTAssertEqual(joined.answerSeconds["count"], [1.5, 2.5], "a's change reached the third phone")
        XCTAssertEqual(joined.streak, 4, "b's change reached the third phone")
        XCTAssertEqual(joined.rewards.finishedDays.count, 1)
    }

    func testTurningSyncOnAfterTheFamilysCopyWasRemovedSendsEverythingAgain() throws {
        let store = OneCopyStore()
        let (a, _) = device("a", store: store)
        _ = try a.book.add(nickname: "Maya", ageGuess: 7)
        a.save(t0)
        let sent = store.copies.count
        store.copies = [:]          // Remove Meadow's copy from iCloud
        a.save(t0.addingTimeInterval(60))
        XCTAssertTrue(store.copies.isEmpty, "nothing changed, so nothing is sent without a resend")
        a.keeper.resendEverything()
        a.save(t0.addingTimeInterval(120))
        XCTAssertEqual(store.copies.count, sent)
    }

    func testRemovingAKidDeletesTheirOtherRecordsFromTheStoreAndKeepsOnlyTheTombstone() throws {
        let store = OneCopyStore()
        let (a, _) = device("a", store: store)
        let maya = try a.book.add(nickname: "Maya", ageGuess: 7).id
        a.save(t0)
        XCTAssertGreaterThan(store.copies.count, 3)
        try Reminders.removeKid(maya, from: &a.book, notifier: SilentNotifier())
        a.save(t0.addingTimeInterval(60))
        XCTAssertEqual(store.copies.values.map(\.record.kind), [.tombstone])
        let replica = try XCTUnwrap((a.keeper.sync as? OneCopySync)?.replica)
        XCTAssertEqual(replica.latest.values.map(\.kind), [.tombstone], "nothing of the kid stays on this phone either")
    }

    func testARecordOfAKidAlreadyRemovedIsNotKeptAndIsDeleted() {
        var replica = FamilyReplica()
        _ = replica.stage([FamilyRecord(id: "tomb/k", kidId: "k", editedAt: t0, body: .tombstone)])
        let late = FamilyRecord(id: "kid/k", kidId: "k", editedAt: t0, body: .kid(.init(nickname: "Maya", ageGuess: 7)))
        let result = replica.absorb(late)
        XCTAssertFalse(result.kept)
        XCTAssertEqual(result.changes.delete, [FamilyWire.name(for: "kid/k")])
        XCTAssertNil(replica.latest[FamilyWire.name(for: "kid/k")])
    }

    final class SpyNotifier: LocalNotifier {
        var cancelled: [String] = []
        func requestPermission() {}
        func schedule(id: String, at date: Date, title: String, body: String) {}
        func cancel(ids: [String]) { cancelled += ids }
    }

    func testAKidRemovedOnOnePhoneIsRemovedFromTheOtherPhoneAndItsReminders() throws {
        let store = OneCopyStore()
        let (a, _) = device("a", store: store), (b, _) = device("b", store: store)
        var maya = try a.book.add(nickname: "Maya", ageGuess: 7)
        maya.saveParentPlan(ParentPlan(), now: t0)
        try a.book.update(maya)
        a.save(t0); b.save(t0); b.save(t0)
        XCTAssertEqual(b.book.profiles.map(\.id), [maya.id])
        try Reminders.removeKid(maya.id, from: &a.book, notifier: SilentNotifier())
        a.save(t0.addingTimeInterval(60))
        let spy = SpyNotifier()
        b.keeper.refresh(&b.book, notifier: spy, now: t0.addingTimeInterval(120))
        XCTAssertEqual(b.book.profiles, [], "the kid is gone from the other phone")
        XCTAssertEqual(Set(spy.cancelled), Set(Reminders.IDs(kid: maya.id).all), "and so are its reminders")
    }

    func testAChangeMadeWhileAFetchedCopyWaitsUnmergedDoesNotHideTheOtherPhonesChange() {
        var replica = FamilyReplica()
        func stats(_ streak: Int, _ day: String, _ seconds: [String: [Double]], _ at: TimeInterval) -> FamilyRecord {
            FamilyRecord(id: "stats/k", kidId: "k", editedAt: t0.addingTimeInterval(at),
                         body: .stats(.init(placement: nil, recheck: nil, streak: streak, lastStreakDay: day, answerSeconds: seconds)))
        }
        // The other phone's streak arrives and waits for the keeper; this phone then sends its answer times on the old copy.
        _ = replica.absorb(stats(4, "2026-12-02", [:], 10))
        _ = replica.stage([stats(1, "2026-12-01", ["count": [1.5, 2.5]], 20)])
        guard case let .stats(held)? = replica.latest[FamilyWire.name(for: "stats/k")]?.body else { return XCTFail("no stats record") }
        XCTAssertEqual(held.streak, 4, "the other phone's later streak is kept")
        XCTAssertEqual(held.answerSeconds["count"], [1.5, 2.5], "and so is this phone's change")
    }

    func testAKidRemovedWhileSyncWasOffIsNotAnnouncedWhenSyncComesBackOn() throws {
        let store = OneCopyStore()
        let (a, _) = device("a", store: store), (b, _) = device("b", store: store)
        let maya = try a.book.add(nickname: "Maya", ageGuess: 7).id
        a.save(t0); b.save(t0); b.save(t0)
        let sync = a.keeper.sync
        a.keeper.sync = DeviceOnlySync()
        try Reminders.removeKid(maya, from: &a.book, notifier: SilentNotifier())
        a.save(t0.addingTimeInterval(60))
        a.keeper.sync = sync
        a.keeper.resendEverything()
        a.save(t0.addingTimeInterval(120)); b.save(t0.addingTimeInterval(120))
        XCTAssertEqual(b.book.profiles.map(\.id), [maya], "the other phone keeps the kid: the remove alert said this device only")
        XCTAssertTrue(a.book.profiles.isEmpty)
    }
}
