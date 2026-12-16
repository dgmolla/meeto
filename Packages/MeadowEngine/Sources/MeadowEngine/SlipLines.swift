import Foundation

/// One short line Bee says after a wrong tap that points to a slip. Rung 1 points to where to look; rung 2, for the same
/// slip again, names it. A line is only ever spoken once a person has read it: `reviewed` names who did.
public struct SlipLine: Codable, Equatable {
    public let id: String
    /// The problem kind, or "any" for a line that fits every kind.
    public let kind: String
    public let slip: Slip
    /// The place the line names, when it names one ("Did the tens go down by one ten?"). Such a line is said only for a slip that happened
    /// in that place: on 652 - 381 the kept ten is a kept hundred, and the tens line would point the child at the wrong place.
    public let place: WalkPlace?
    public let rung: Int
    public let text: String
    public let reviewed: String?

    public init(id: String, kind: String, slip: Slip, place: WalkPlace? = nil, rung: Int, text: String, reviewed: String?) {
        self.id = id; self.kind = kind; self.slip = slip; self.place = place; self.rung = rung; self.text = text; self.reviewed = reviewed
    }
}

/// The reviewed lines, read from content in the engine's resources. No model writes them at run time.
public struct SlipLines: Equatable {
    public let lines: [SlipLine]
    public init(lines: [SlipLine]) { self.lines = lines }

    public static let maxWords = 12

    public static func loadBundled() throws -> SlipLines {
        guard let url = Bundle.module.url(forResource: "slip-lines", withExtension: "json") else { throw EngineError.missingContent("slip-lines.json") }
        struct File: Codable { let version: Int; let lines: [SlipLine] }
        return SlipLines(lines: try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).lines)
    }

    public static let bundled: SlipLines = (try? loadBundled()) ?? SlipLines(lines: [])

    /// The reviewed line for a slip on a kind of problem at a rung, or the kind-free one. Nil when there is none.
    /// `place` is where the slip happened: a line that names a place is said only there, and the line for that place comes before one that names none.
    public func text(kind: String, slip: Slip, rung: Int, place: WalkPlace? = nil) -> String? {
        let r = min(max(rung, 1), 2)
        let reviewed = lines.filter { $0.slip == slip && $0.rung == r && !($0.reviewed ?? "").isEmpty && ($0.place == nil || $0.place == place) }
        let own = reviewed.filter { $0.kind == kind }
        return (own.first { $0.place != nil } ?? own.first ?? reviewed.first { $0.kind == "any" })?.text
    }
}
