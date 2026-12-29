import CryptoKit
import Foundation

/// A `FamilyRecord` as a store that encrypts it sees it: one plain field and one sealed payload. Everything a kid or
/// grown-up wrote travels only in `sealed`. The store learns the record's kind, and nothing else: its name is a hash of
/// the record's id, which holds skill ids and day keys, and the kid's id stays inside the payload so the hash cannot be
/// recomputed from a guessed id.
public struct FamilyWire: Equatable {
    public static let kindKey = "kind"
    public static let sealedKey = "sealed"

    public var name: String
    public var plain: [String: String]
    public var sealed: Data

    public init(name: String, plain: [String: String], sealed: Data) { self.name = name; self.plain = plain; self.sealed = sealed }

    public init(_ r: FamilyRecord) throws {
        name = Self.name(for: r.id)
        plain = [Self.kindKey: r.kind.rawValue]
        sealed = try JSONEncoder().encode(r)
    }

    /// The store's name for a record id.
    public static func name(for id: String) -> String {
        SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Nil when the payload is not a record this version understands or does not belong to `name`, so a newer build's
    /// records are skipped, not crashed on.
    public func record() -> FamilyRecord? {
        guard let r = try? JSONDecoder().decode(FamilyRecord.self, from: sealed), Self.name(for: r.id) == name else { return nil }
        return r
    }
}

/// What this device holds of the family's records in the store, one per name as the store keeps them. A store keeps
/// one copy per name, so a record another device saved first must be merged into this device's copy before it is saved
/// again, or the store keeps the older words. Kept apart from CloudKit so a test can run it against any such store.
public struct FamilyReplica: Codable, Equatable {
    /// Records by their store name.
    public var latest: [String: FamilyRecord] = [:]
    public var removedKids: Set<String> = []
    public init() {}

    /// Store names to write and to delete after a change.
    public struct Changes: Equatable {
        public var save: [String] = []
        public var delete: [String] = []
        public init() {}
    }

    /// Records this device sends. A removed kid's tombstone also drops that kid's other records, which the store then deletes.
    public mutating func stage(_ records: [FamilyRecord]) -> Changes {
        var changes = Changes()
        for r in records {
            if r.kind == .tombstone { removeKid(r.kidId, into: &changes) }
            else if removedKids.contains(r.kidId) { continue }
            let name = FamilyWire.name(for: r.id)
            // Merged, not overwritten: a copy fetched meanwhile may hold another device's change that the keeper has not merged yet.
            latest[name] = latest[name].map { FamilyMerge.merge($0, r) } ?? r
            changes.save.append(name)
        }
        return changes
    }

    /// A record the store holds that another device saved: merged into this device's copy. `kept` is false for a record
    /// of a removed kid. A tombstone is kept, so the keeper removes the kid here too. The store's copy is saved again when this device's copy is later than it.
    public mutating func absorb(_ r: FamilyRecord) -> (kept: Bool, changes: Changes) {
        var changes = Changes()
        let name = FamilyWire.name(for: r.id)
        if r.kind == .tombstone {
            removeKid(r.kidId, into: &changes)
            latest[name] = r
            return (true, changes)
        }
        if removedKids.contains(r.kidId) { changes.delete.append(name); return (false, changes) }
        let merged = latest[name].map { FamilyMerge.merge($0, r) } ?? r
        latest[name] = merged
        if merged != r { changes.save.append(name) }
        return (true, changes)
    }

    private mutating func removeKid(_ kid: String, into changes: inout Changes) {
        removedKids.insert(kid)
        for (name, r) in latest where r.kidId == kid && r.kind != .tombstone {
            latest[name] = nil
            changes.delete.append(name)
        }
    }
}
