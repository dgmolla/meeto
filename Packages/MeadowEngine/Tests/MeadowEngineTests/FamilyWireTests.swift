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
        p.records["count20"] = SkillRecord(state: .passedAlone, lastCheck: t0)
        return p
    }

    func testOnlyTheKindAndTheKidsRandomIdAreReadableOutsideTheSealedPayload() throws {
        let p = try kid()
        for r in FamilyRecords.split(p, now: t0) {
            let wire = try FamilyWire(r)
            XCTAssertEqual(Set(wire.plain.keys), [FamilyWire.kindKey, FamilyWire.kidKey], r.id)
            XCTAssertEqual(wire.plain[FamilyWire.kidKey], p.id)
            let readable = ([wire.name] + wire.plain.values).joined(separator: " ")
            XCTAssertFalse(readable.contains("Maya"), "a nickname leaked into \(r.id)")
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

    func testForgettingTheLedgerSendsTheWholeFamilyAgain() throws {
        let hub = FamilySyncTests.Hub()
        let a = FamilySyncTests.Device("a", hub: hub), b = FamilySyncTests.Device("b", hub: hub)
        _ = try a.book.add(nickname: "Maya", ageGuess: 7)
        a.save(t0)
        hub.inboxes["b"] = []
        a.keeper.forgetLedger()
        a.save(t0.addingTimeInterval(5))
        XCTAssertFalse((hub.inboxes["b"] ?? []).isEmpty)
        _ = b
    }
}
