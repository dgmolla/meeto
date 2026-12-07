import Foundation

/// One short line Bee says after a wrong tap that points to a slip. Rung 1 points to where to look; rung 2, for the same
/// slip again, names it. A line is only ever spoken once a person has read it: `reviewed` names who did.
public struct SlipLine: Codable, Equatable {
    public let id: String
    /// The problem kind, or "any" for a line that fits every kind.
    public let kind: String
    public let slip: Slip
    public let rung: Int
    public let text: String
    public let reviewed: String?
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
    public func text(kind: String, slip: Slip, rung: Int) -> String? {
        let r = min(max(rung, 1), 2)
        let reviewed = lines.filter { $0.slip == slip && $0.rung == r && !($0.reviewed ?? "").isEmpty }
        return (reviewed.first { $0.kind == kind } ?? reviewed.first { $0.kind == "any" })?.text
    }
}
