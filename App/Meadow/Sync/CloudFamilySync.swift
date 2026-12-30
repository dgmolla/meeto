import CloudKit
import Foundation
import MeadowEngine

/// A family's records in the grown-up's own iCloud: the private database, one custom zone, one record per
/// `FamilyRecord`. Only the record's kind is a plain field and each record is named by a hash of its id; everything else is in one sealed
/// payload set through `encryptedValues` (`FamilyWire`). Meadow runs no server: this talks only to the signed-in iCloud account.
///
/// A family has one zone, owned by the grown-up who set it up. That grown-up reaches it through the private database; a grown-up
/// on another Apple Account, who accepted an invite (a zone-wide read-write share), reaches the same zone through the shared
/// database. `joining` is the owner's zone as the invite named it, and it makes this object a participant: it never saves the zone
/// and it keeps its own state file, since a sync engine's state belongs to one database.
///
/// `CKSyncEngine` needs iOS 17, so the app builds this object only there and leaves older systems device-only.
@available(iOS 17, *)
final class CloudFamilySync: NSObject, FamilySync, CKSyncEngineDelegate, @unchecked Sendable {
    static let containerID = "iCloud.com.dgmolla.meadow"
    static let ownZoneID = CKRecordZone.ID(zoneName: "MeadowFamily", ownerName: CKCurrentUserDefaultName)
    static let recordType = "FamilyRecord"

    let mode = FamilySyncMode.family

    /// Called on an arbitrary queue when records from another device have arrived.
    var onIncoming: (() -> Void)?
    var onStatus: ((FamilySyncStatus) -> Void)?
    /// Called when the family's zone is found deleted, which another device's "Remove Meadow's copy" does.
    var onZoneRemoved: (() -> Void)?

    private struct Saved: Codable {
        var state: CKSyncEngine.State.Serialization?
        /// What this device holds of the family's records, by their CloudKit names.
        var replica = FamilyReplica()
        var systemFields: [String: Data] = [:]
        /// True once this device has saved the zone. A zone that is missing after that was removed by another device.
        var zoneSaved = false
    }

    private let lock = NSLock()
    private var saved: Saved
    private var inbox: [FamilyRecord] = []
    private let file: URL
    private let container: CKContainer
    let zoneID: CKRecordZone.ID
    /// True when this device joined another Apple Account's family.
    var isParticipant: Bool { zoneID != Self.ownZoneID }
    private var engine: CKSyncEngine!

    /// Called when the signed-in Apple Account signed out or changed, so the kids are never sent to an account nobody chose.
    var onAccountLost: (() -> Void)?
    #if DEBUG
    /// Called once a fetch has finished and its status was reported, so a UI test knows when the line under the switch is final.
    var onFetchFinished: (() -> Void)?
    #endif

    init(folder: URL = URL.applicationSupportDirectory, joining: CKRecordZone.ID? = nil) {
        zoneID = joining ?? Self.ownZoneID
        file = folder.appending(path: joining == nil ? "family-cloud.json" : "family-cloud-joined.json")
        container = CKContainer(identifier: Self.containerID)
        saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        super.init()
        let database = joining == nil ? container.privateCloudDatabase : container.sharedCloudDatabase
        var config = CKSyncEngine.Configuration(database: database, stateSerialization: saved.state, delegate: self)
        config.automaticallySync = true
        engine = CKSyncEngine(config)
        if saved.state == nil, !isParticipant { engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))]) }
        Task { await reportAccount() }
    }

    // MARK: FamilySync

    func send(_ records: [FamilyRecord]) {
        lock.lock(); let changes = saved.replica.stage(records); lock.unlock()
        apply(changes)
        persist()
    }

    func fetch() -> [FamilyRecord] {
        lock.lock(); defer { lock.unlock() }
        defer { inbox = [] }
        return inbox
    }

    // MARK: Removing the family's copy

    /// Deletes the family's zone from the owner's iCloud, and with it every record Meadow keeps there and the share that
    /// reached other grown-ups. Kids stay on this device.
    static func removeCloudCopy() async throws {
        do { _ = try await CKContainer(identifier: containerID).privateCloudDatabase.deleteRecordZone(withID: ownZoneID) }
        catch let error as CKError where error.code == .zoneNotFound { return }
    }

    /// A participant leaves by deleting the owner's zone from their own shared database, which removes only their access.
    static func leave(zone: CKRecordZone.ID) async throws {
        do { _ = try await CKContainer(identifier: containerID).sharedCloudDatabase.deleteRecordZone(withID: zone) }
        catch let error as CKError where error.code == .zoneNotFound { return }
    }

    /// Accepts an invite so the owner's zone shows in this device's shared database.
    static func accept(_ metadata: CKShare.Metadata) async throws {
        _ = try await CKContainer(identifier: containerID).accept(metadata)
    }

    /// The share of the owner's zone, made on first use. Anyone invited gets read and write; nobody gets in by link alone.
    static func familyShare() async throws -> (CKShare, CKContainer) {
        let container = CKContainer(identifier: containerID)
        let database = container.privateCloudDatabase
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: ownZoneID)
        if let existing = try? await database.record(for: shareID) as? CKShare { return (existing, container) }
        let share = CKShare(recordZoneID: ownZoneID)
        share.publicPermission = .none
        share[CKShare.SystemFieldKey.title] = "Meadow family"
        let result = try await database.modifyRecords(saving: [share], deleting: [])
        guard case .success(let record)? = result.saveResults[share.recordID], let saved = record as? CKShare else { throw CKError(.internalError) }
        return (saved, container)
    }

    /// Forgets this device's sync state, for when sync is turned off.
    func discardLocalState() { try? FileManager.default.removeItem(at: file) }

    // MARK: CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            setState(update.stateSerialization)
        case .accountChange(let change):
            switch change.changeType {
            case .signIn:
                setZoneSaved(false)
                requeueEverything()
                await reportAccount()
            case .signOut, .switchAccounts:
                onAccountLost?()
            @unknown default: break
            }
        case .fetchedDatabaseChanges(let changes):
            if changes.deletions.contains(where: { $0.zoneID == zoneID }) { onZoneRemoved?() }
        case .fetchedRecordZoneChanges(let changes):
            var arrived = false
            // A shared database holds every family this Apple Account ever accepted; only this device's family is read.
            for modification in changes.modifications where modification.record.recordID.zoneID == zoneID {
                arrived = ingest(modification.record, syncEngine: syncEngine) || arrived
            }
            persist()
            if arrived { onIncoming?() }
        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords { remember(record) }
            for failure in sent.failedRecordSaves { handleFailedSave(failure, syncEngine: syncEngine) }
            persist()
        case .sentDatabaseChanges(let sent):
            if !sent.savedZones.isEmpty { setZoneSaved(true) }
            if !sent.failedZoneSaves.isEmpty { onStatus?(.problem) }
        case .didFetchChanges:
            // The engine posts this after a failed fetch too, and the event carries no error. With no Apple Account it follows the
            // account check by half a second, so calling it up to date would replace the sign-in line. Only an available account counts.
            await reportAccount()
            #if DEBUG
            onFetchFinished?()
            #endif
        default:
            break
        }
    }

    func nextFetchChangesOptions(_ context: CKSyncEngine.FetchChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.FetchChangesOptions {
        var options = context.options
        options.scope = .zoneIDs([zoneID])
        return options
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { recordID in
            if let record = self.record(for: recordID) { return record }
            syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
            return nil
        }
    }

    // MARK: Records

    private func record(for id: CKRecord.ID) -> CKRecord? {
        lock.lock()
        let family = saved.replica.latest[id.recordName]
        let fields = saved.systemFields[id.recordName]
        lock.unlock()
        guard let family, let wire = try? FamilyWire(family) else { return nil }
        let record = fields.flatMap(Self.record(fromSystemFields:)) ?? CKRecord(recordType: Self.recordType, recordID: id)
        for (key, value) in wire.plain { record[key] = value as CKRecordValue }
        record.encryptedValues[FamilyWire.sealedKey] = wire.sealed
        return record
    }

    /// Merges a record the store holds into this device's copy before anything is saved again: the store keeps one copy
    /// per name, so saving this device's older copy would overwrite what another device saved. Returns whether the
    /// record was one this version understands and its kid is not removed.
    private func ingest(_ record: CKRecord, syncEngine: CKSyncEngine) -> Bool {
        remember(record)
        guard let sealed = record.encryptedValues[FamilyWire.sealedKey] as? Data,
              let family = FamilyWire(name: record.recordID.recordName, plain: [:], sealed: sealed).record() else { return false }
        lock.lock()
        let result = saved.replica.absorb(family)
        if result.kept { inbox.append(family) }
        lock.unlock()
        apply(result.changes, on: syncEngine)
        return result.kept
    }

    private func apply(_ changes: FamilyReplica.Changes, on syncEngine: CKSyncEngine? = nil) {
        let target = syncEngine ?? engine!
        func id(_ name: String) -> CKRecord.ID { CKRecord.ID(recordName: name, zoneID: zoneID) }
        if !changes.save.isEmpty { target.state.add(pendingRecordZoneChanges: changes.save.map { .saveRecord(id($0)) }) }
        if !changes.delete.isEmpty {
            lock.lock(); for name in changes.delete { saved.systemFields[name] = nil }; lock.unlock()
            target.state.add(pendingRecordZoneChanges: changes.delete.map { .deleteRecord(id($0)) })
        }
    }

    /// Keeps the record's change tag. The caller saves the file once after the whole event.
    private func remember(_ record: CKRecord) {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        lock.lock(); saved.systemFields[record.recordID.recordName] = coder.encodedData; lock.unlock()
    }

    private static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        return CKRecord(coder: coder)
    }

    private func handleFailedSave(_ failure: CKSyncEngine.Event.SentRecordZoneChanges.FailedRecordSave, syncEngine: CKSyncEngine) {
        let id = failure.record.recordID
        switch failure.error.code {
        case .serverRecordChanged:
            // Another device saved first: merge its record in, then save the merge on its change tag.
            if let server = failure.error.serverRecord, ingest(server, syncEngine: syncEngine) { onIncoming?() }
            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(id)])
        case .zoneNotFound:
            lock.lock(); let savedBefore = saved.zoneSaved; lock.unlock()
            if savedBefore || isParticipant {
                onZoneRemoved?()   // this device had saved the zone, or only reads the owner's: either way it is gone
            } else {
                syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(id)])
            }
        case .unknownItem:
            lock.lock(); saved.systemFields[id.recordName] = nil; lock.unlock()
            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(id)])
        case .quotaExceeded:
            onStatus?(.iCloudFull)
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited, .notAuthenticated:
            break   // the engine retries these itself
        default:
            onStatus?(.problem)
        }
    }

    private func requeueEverything() {
        lock.lock(); let names = Array(saved.replica.latest.keys); lock.unlock()
        if !isParticipant { engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))]) }
        engine.state.add(pendingRecordZoneChanges: names.map { .saveRecord(CKRecord.ID(recordName: $0, zoneID: zoneID)) })
    }

    private func reportAccount() async {
        switch try? await container.accountStatus() {
        case .available: onStatus?(.upToDate(Date()))
        case .noAccount: onStatus?(.noAccount)
        case .restricted: onStatus?(.restricted)
        default: onStatus?(.problem)
        }
    }

    // Plain functions, since NSLock cannot be held across the suspension points of the async handler.
    private func setState(_ state: CKSyncEngine.State.Serialization) {
        lock.lock(); saved.state = state; lock.unlock()
        persist()
    }

    private func setZoneSaved(_ value: Bool) {
        lock.lock(); saved.zoneSaved = value; lock.unlock()
        persist()
    }

    private func persist() {
        lock.lock(); let data = try? JSONEncoder().encode(saved); lock.unlock()
        if let data { try? data.write(to: file, options: .atomic) }
    }
}
