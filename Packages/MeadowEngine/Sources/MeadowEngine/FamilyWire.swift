import Foundation

/// A `FamilyRecord` as a store that encrypts it sees it: a few plain fields the store may index, and one sealed payload.
/// Everything a kid or grown-up wrote travels only in `sealed`. The plain fields are the record's kind and the kid's
/// random id, so the store learns neither a nickname, an age nor a day of practice from them.
public struct FamilyWire: Equatable {
    public static let kindKey = "kind"
    public static let kidKey = "kidId"
    public static let sealedKey = "sealed"

    /// The store's name for the record. It holds the record's id: kind, random ids and day keys, never a nickname.
    public var name: String
    public var plain: [String: String]
    public var sealed: Data

    public init(name: String, plain: [String: String], sealed: Data) { self.name = name; self.plain = plain; self.sealed = sealed }

    public init(_ r: FamilyRecord) throws {
        name = r.id
        plain = [Self.kindKey: r.kind.rawValue, Self.kidKey: r.kidId]
        sealed = try JSONEncoder().encode(r)
    }

    /// Nil when the payload is not a record this version understands, so a newer build's records are skipped, not crashed on.
    public func record() -> FamilyRecord? {
        guard let r = try? JSONDecoder().decode(FamilyRecord.self, from: sealed), r.id == name else { return nil }
        return r
    }
}
