import Foundation

/// Where a family's records go besides this device. The engine knows only this seam: CloudKit, a Meadow server or a
/// test double each sit behind it, and none is imported here.
public protocol FamilySync: AnyObject {
    /// `deviceOnly` is today's behavior: nothing leaves the device and the keeper does no sync work.
    var mode: FamilySyncMode { get }
    /// Hands changed records to the other devices. Returns at once; delivery is the implementation's business.
    func send(_ records: [FamilyRecord])
    /// Records that arrived from other devices since the last call. Each is returned once.
    func fetch() -> [FamilyRecord]
}

public enum FamilySyncMode: Equatable { case deviceOnly, family }

/// The default: a family of one device.
public final class DeviceOnlySync: FamilySync {
    public init() {}
    public let mode = FamilySyncMode.deviceOnly
    public func send(_ records: [FamilyRecord]) {}
    public func fetch() -> [FamilyRecord] { [] }
}

/// The one place the app's saves go through. It writes the kids file first, so a change is on disk before anything
/// else happens, then hands the change to sync and merges what other devices sent. With device-only sync it does
/// nothing beyond the file write.
public final class FamilyBookKeeper {
    public let store: ProfileStore
    /// Swapped when a grown-up turns family sync on or off. Records that changed while it was off are sent once it is on,
    /// because the ledger only counts what an earlier sync carried.
    public var sync: FamilySync
    private var ledger: FamilyLedger
    private var waiting: [FamilyRecord] = []
    private var resendAll = false
    private let ledgerFile: URL

    /// The ledger is kept beside the kids file: without it every launch would stamp every record as edited now, and
    /// this device's nickname and plan would beat another device's later edit after each relaunch.
    public init(store: ProfileStore = ProfileStore(), sync: FamilySync = DeviceOnlySync(), ledgerFile: URL? = nil) {
        self.store = store
        self.sync = sync
        self.ledgerFile = ledgerFile ?? store.file.deletingLastPathComponent().appending(path: "family-ledger.json")
        ledger = (try? Data(contentsOf: self.ledgerFile)).flatMap { try? JSONDecoder().decode(FamilyLedger.self, from: $0) } ?? FamilyLedger()
    }

    /// Sends every record again at the next save, with the edit times the ledger kept, for when sync is turned back on:
    /// the family's copy may be gone or behind, and a record this device never changed must not look like a new edit.
    public func resendEverything() { resendAll = true }

    public func load(reset: Bool = false, seedDemo: Bool = false) -> ProfileBook {
        store.load(reset: reset, seedDemo: seedDemo)
    }

    /// Saves `book`, then exchanges records with the family. If other devices changed anything, `book` becomes the merged
    /// book, is saved again, and the changed kids' reminders are planned again. Per-device settings (`activeId`, each
    /// kid's `alertedDay` and `doneNotedDay`) are never sent.
    @discardableResult
    public func save(_ book: inout ProfileBook, notifier: LocalNotifier, now: Date) -> Bool {
        let saved = store.save(book)
        exchange(&book, notifier: notifier, now: now)
        return saved
    }

    /// Merges what has arrived without a local change, for when sync reports news.
    public func refresh(_ book: inout ProfileBook, notifier: LocalNotifier, now: Date) {
        exchange(&book, notifier: notifier, now: now)
    }

    private func exchange(_ book: inout ProfileBook, notifier: LocalNotifier, now: Date) {
        guard sync.mode == .family else { return }
        defer { saveLedger() }
        var outgoing: [FamilyRecord] = []
        for p in book.profiles where !ledger.removedKids.contains(p.id) {
            outgoing += FamilyRecords.diff(previous: ledger.records, current: FamilyRecords.split(p, previous: ledger.records, now: now))
        }
        let present = Set(book.profiles.map(\.id))
        for kid in Set(ledger.records.values.map(\.kidId)).subtracting(present).subtracting(ledger.removedKids).sorted() {
            ledger.removedKids.insert(kid)
            outgoing.append(FamilyRecord(id: "tomb/\(kid)", kidId: kid, editedAt: now, body: .tombstone))
        }
        if resendAll {
            // A kid removed while sync was off is not announced when it comes back on: the remove alert then said
            // on this device only, so the kid stays in the family's copy and on the other devices.
            let current = book.profiles.filter { !ledger.removedKids.contains($0.id) }.flatMap { FamilyRecords.split($0, previous: ledger.records, now: now) }
            outgoing = current + ledger.records.values.filter { $0.kind == .tombstone }
            resendAll = false
        }
        if !outgoing.isEmpty { sync.send(outgoing) }
        for r in outgoing { ledger.records[r.id] = r }
        for kid in ledger.removedKids { ledger.records = ledger.records.filter { $0.value.kidId != kid || $0.value.kind == .tombstone } }

        let incoming = waiting + sync.fetch()
        waiting = []
        guard !incoming.isEmpty else { return }
        let applied = FamilyMerge.apply(incoming, to: book, ledger: ledger, now: now)
        ledger = applied.ledger
        waiting = applied.waiting
        guard applied.changed else { return }
        book = applied.book
        store.save(book)
        for kid in applied.removedKids { notifier.cancel(ids: Reminders.IDs(kid: kid).all) }
        for p in book.profiles where applied.changedKids.contains(p.id) { Reminders.sync(p, notifier: notifier, now: now) }
        for p in book.profiles { for r in FamilyRecords.split(p, previous: ledger.records, now: now) { ledger.records[r.id] = r } }
    }

    private func saveLedger() {
        guard let data = try? JSONEncoder().encode(ledger) else { return }
        try? data.write(to: ledgerFile, options: .atomic)
    }
}
