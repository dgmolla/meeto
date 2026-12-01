import Foundation

/// Deterministic, seeded item generation. The same seed always gives the same items.
public enum ItemGenerators {
    public static func make(generator: String, skillId: String, index: Int, seed: UInt64) throws -> Item {
        var rng = SeededGenerator(seed: seed &+ UInt64(index + 1) &* 7919)
        switch generator {
        case "makeTen": return fillTo(total: 10, skillId: skillId, index: index, rng: &rng)
        case "partsOfFive": return fillTo(total: 5, skillId: skillId, index: index, rng: &rng)
        case "countObjects": return countObjects(skillId: skillId, index: index, rng: &rng)
        default: throw EngineError.unknownGenerator(generator)
        }
    }

    /// "f + ? = total", multiple choice.
    static func fillTo(total: Int, skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int> = []) -> Item {
        var filled: Int
        repeat { filled = Int.random(in: 1...(total - 1), using: &rng) }
        while avoiding.contains(filled) || avoiding.contains(total - filled)
        let answer = total - filled
        var pool = Array(1...(total - 1)).filter { $0 != answer }
        pool.shuffle(using: &rng)
        var options = Array(pool.prefix(3)) + [answer]
        options.shuffle(using: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, type: .multipleChoice,
            prompt: "Fill up to \(total)", equation: "\(filled) + ? = \(total)",
            workspace: Workspace(filled: filled, total: total),
            choices: options, correctChoice: options.firstIndex(of: answer)!, target: answer)
    }

    /// "Tap n objects", workspace tap.
    static func countObjects(skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int> = []) -> Item {
        var n: Int
        repeat { n = Int.random(in: 3...20, using: &rng) } while avoiding.contains(n)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, type: .workspaceTap,
            prompt: "Tap \(n)", equation: "\(n)",
            workspace: Workspace(filled: 0, total: 20),
            choices: [], correctChoice: 0, target: n)
    }

    /// A nearby worked example for the teach step and the worked-example rung.
    /// It never uses the current item's answer, or its starting number, so it cannot leak the answer.
    public static func nearby(of item: Item, generator: String, seed: UInt64) throws -> Item {
        var rng = SeededGenerator(seed: seed ^ 0xA5A5_A5A5)
        let avoid: Set<Int> = [item.target, item.workspace.filled]
        switch generator {
        case "makeTen": return fillTo(total: 10, skillId: item.skillId, index: -1, rng: &rng, avoiding: avoid)
        case "partsOfFive": return fillTo(total: 5, skillId: item.skillId, index: -1, rng: &rng, avoiding: avoid)
        case "countObjects": return countObjects(skillId: item.skillId, index: -1, rng: &rng, avoiding: avoid)
        default: throw EngineError.unknownGenerator(generator)
        }
    }
}
