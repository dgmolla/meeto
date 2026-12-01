import Foundation

/// Deterministic, seeded item generation. The same seed always gives the same items.
public enum ItemGenerators {
    public static let known: Set<String> = ["makeTen", "partsOfFive", "countObjects", "compare", "addWithin10", "subtractWithin10", "addMakeTen", "subtractWithin20"]

    public static func make(generator: String, skillId: String, index: Int, seed: UInt64) throws -> Item {
        var rng = SeededGenerator(seed: seed &+ UInt64(index + 1) &* 7919)
        return try build(generator: generator, skillId: skillId, index: index, rng: &rng, avoiding: [])
    }

    private static func build(generator: String, skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>) throws -> Item {
        switch generator {
        case "makeTen": return fillTo(total: 10, skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "partsOfFive": return fillTo(total: 5, skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "countObjects": return countObjects(skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "compare": return compare(skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "addWithin10": return addition(kind: "addWithin10", skillId: skillId, index: index, rng: &rng, avoiding: avoiding, sum: 4...10, minAddend: 1)
        case "addMakeTen": return addition(kind: "addMakeTen", skillId: skillId, index: index, rng: &rng, avoiding: avoiding, sum: 11...20, minAddend: 2, crossTen: true)
        case "subtractWithin10": return subtraction(kind: "subtractWithin10", skillId: skillId, index: index, rng: &rng, avoiding: avoiding, from: 4...10)
        case "subtractWithin20": return subtraction(kind: "subtractWithin20", skillId: skillId, index: index, rng: &rng, avoiding: avoiding, from: 11...20)
        default: throw EngineError.unknownGenerator(generator)
        }
    }

    private static func options(answer: Int, range: ClosedRange<Int>, rng: inout SeededGenerator) -> (choices: [Int], correct: Int) {
        var pool = Array(range).filter { $0 != answer }
        pool.shuffle(using: &rng)
        var opts = Array(pool.prefix(3)) + [answer]
        opts.shuffle(using: &rng)
        return (opts, opts.firstIndex(of: answer)!)
    }

    /// "f + ? = total", multiple choice.
    static func fillTo(total: Int, skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int> = []) -> Item {
        var filled: Int
        repeat { filled = Int.random(in: 1...(total - 1), using: &rng) }
        while avoiding.contains(filled) || avoiding.contains(total - filled)
        let answer = total - filled
        let o = options(answer: answer, range: 1...(total - 1), rng: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: "fillTo", type: .multipleChoice,
            prompt: "Fill up to \(total)", equation: "\(filled) + ? = \(total)",
            workspace: Workspace(filled: filled, total: total),
            choices: o.choices, correctChoice: o.correct, target: answer)
    }

    /// "Tap n objects", workspace tap.
    static func countObjects(skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int> = []) -> Item {
        var n: Int
        repeat { n = Int.random(in: 3...20, using: &rng) } while avoiding.contains(n)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: "countObjects", type: .workspaceTap,
            prompt: "Tap \(n)", equation: "\(n)",
            workspace: Workspace(filled: 0, total: 20),
            choices: [], correctChoice: 0, target: n)
    }

    /// Two groups of objects: which has more, or which has less. The answer is one of the two numbers.
    static func compare(skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int> = []) -> Item {
        var a: Int, b: Int
        repeat {
            a = Int.random(in: 1...10, using: &rng)
            b = Int.random(in: 1...10, using: &rng)
        } while a == b || avoiding.contains(max(a, b)) || avoiding.contains(min(a, b))
        let asksMore = Bool.random(using: &rng)
        let answer = asksMore ? max(a, b) : min(a, b)
        var opts = [a, b]
        opts.shuffle(using: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: asksMore ? "compareMore" : "compareLess", type: .multipleChoice,
            prompt: asksMore ? "Which group has more?" : "Which group has less?", equation: "\(a)  \(b)",
            workspace: Workspace(filled: a, total: a + b, groups: [a, b]),
            choices: opts, correctChoice: opts.firstIndex(of: answer)!, target: answer)
    }

    /// "a + b = ?", multiple choice. When `crossTen`, the sum goes past 10, so making 10 first helps.
    static func addition(kind: String, skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>, sum: ClosedRange<Int>, minAddend: Int, crossTen: Bool = false) -> Item {
        var a: Int, b: Int
        repeat {
            a = Int.random(in: crossTen ? 6...9 : minAddend...9, using: &rng)
            b = Int.random(in: minAddend...9, using: &rng)
        } while !sum.contains(a + b) || (crossTen && a + b <= 10) || avoiding.contains(a) || avoiding.contains(b) || avoiding.contains(a + b)
        let answer = a + b
        let o = options(answer: answer, range: max(1, answer - 4)...(answer + 4), rng: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: kind, type: .multipleChoice,
            prompt: crossTen ? "Make 10 first, then add the rest" : "How many altogether?", equation: "\(a) + \(b) = ?",
            workspace: Workspace(filled: a, total: a + b, groups: [a, b]),
            choices: o.choices, correctChoice: o.correct, target: answer)
    }

    /// "a - b = ?", multiple choice, shown as dots taken away.
    static func subtraction(kind: String, skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>, from: ClosedRange<Int>) -> Item {
        var a: Int, b: Int
        repeat {
            a = Int.random(in: from, using: &rng)
            b = Int.random(in: 1...min(9, a - 1), using: &rng)
        } while avoiding.contains(a) || avoiding.contains(b) || avoiding.contains(a - b)
        let answer = a - b
        let o = options(answer: answer, range: max(0, answer - 4)...(answer + 4), rng: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: kind, type: .multipleChoice,
            prompt: "How many are left?", equation: "\(a) \u{2212} \(b) = ?",
            workspace: Workspace(filled: a - b, total: a, groups: [a - b, b], takeAway: true),
            choices: o.choices, correctChoice: o.correct, target: answer)
    }

    /// A nearby worked example for the teach step and the worked-example rung.
    /// None of the numbers it shows equals the current item's answer, so it cannot leak the answer.
    public static func nearby(of item: Item, generator: String, seed: UInt64) throws -> Item {
        var rng = SeededGenerator(seed: seed ^ 0xA5A5_A5A5)
        let avoid: Set<Int> = [item.target, item.workspace.filled]
        var candidate = try build(generator: generator, skillId: item.skillId, index: -1, rng: &rng, avoiding: avoid)
        var tries = 0
        while candidate.allNumbers.contains(item.target) && tries < 300 {
            candidate = try build(generator: generator, skillId: item.skillId, index: -1, rng: &rng, avoiding: avoid)
            tries += 1
        }
        return candidate
    }
}
