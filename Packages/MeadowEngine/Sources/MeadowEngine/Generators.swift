import Foundation

/// Deterministic, seeded item generation. The same seed always gives the same items.
public enum ItemGenerators {
    public static let known: Set<String> = ["makeTen", "partsOfFive", "countObjects", "compare", "addWithin10", "subtractWithin10", "addMakeTen", "subtractWithin20", "placeValue", "add2", "add2Regroup", "sub2", "sub2Regroup", "placeValue3", "threeDigit"]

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
        case "placeValue": return placeValue(skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "add2": return twoDigitAdd(regroup: false, skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "add2Regroup": return twoDigitAdd(regroup: true, skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "sub2": return twoDigitSub(regroup: false, skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "sub2Regroup": return twoDigitSub(regroup: true, skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "placeValue3": return placeValue3(skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        case "threeDigit": return threeDigit(skillId: skillId, index: index, rng: &rng, avoiding: avoiding)
        default: throw EngineError.unknownGenerator(generator)
        }
    }

    /// Plausible wrong answers for a 2-digit result: off by one, off by ten, the digits swapped.
    private static func plausible(answer: Int, rng: inout SeededGenerator) -> (choices: [Int], correct: Int) {
        var pool = Set<Int>()
        let big = answer >= 100
        // Near misses: off by a one, a ten (a forgotten or doubled trade) or, for 3 digits, a hundred.
        for d in [1, -1, 10, -10, 2, -2, 20, -20] + (big ? [100, -100] : []) {
            let v = answer + d; if v >= 0 && v != answer && v < (big ? 1000 : 100) { pool.insert(v) }
        }
        let swapped = big ? (answer % 10) * 100 + (answer / 10 % 10) * 10 + answer / 100 : (answer % 10) * 10 + answer / 10
        if swapped != answer && answer >= 10 && swapped < (big ? 1000 : 100) { pool.insert(swapped) }
        var list = Array(pool).sorted(); list.shuffle(using: &rng)
        var opts = Array(list.prefix(3)) + [answer]
        opts.shuffle(using: &rng)
        return (opts, opts.firstIndex(of: answer)!)
    }

    /// "How many tens (or ones) in n?", shown as blocks.
    static func placeValue(skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>) -> Item {
        var n: Int, askTens: Bool, answer: Int
        repeat {
            n = Int.random(in: 11...99, using: &rng)
            askTens = Bool.random(using: &rng)
            answer = askTens ? n / 10 : n % 10
        } while n % 10 == n / 10 || avoiding.contains(answer) || avoiding.contains(n)
        var pool = Array(0...9).filter { $0 != answer }; pool.shuffle(using: &rng)
        var opts = Array(pool.prefix(3)) + [answer]; opts.shuffle(using: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: askTens ? "tensDigit" : "onesDigit", type: .multipleChoice,
            prompt: askTens ? "How many tens?" : "How many ones?", equation: "\(n)",
            workspace: Workspace(filled: n / 10, total: n, blocks: [n]),
            choices: opts, correctChoice: opts.firstIndex(of: answer)!, target: answer)
    }

    /// "How many hundreds (tens, ones) in n?", shown as flats, sticks and dots.
    static func placeValue3(skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>) -> Item {
        var n: Int, place: Int, answer: Int
        repeat {
            n = Int.random(in: 111...999, using: &rng)
            place = Int.random(in: 0...2, using: &rng)   // 0 hundreds, 1 tens, 2 ones
            answer = place == 0 ? n / 100 : (place == 1 ? n / 10 % 10 : n % 10)
        } while Set([n / 100, n / 10 % 10, n % 10]).count < 3 || avoiding.contains(answer) || avoiding.contains(n)
        var pool = Array(0...9).filter { $0 != answer }; pool.shuffle(using: &rng)
        var opts = Array(pool.prefix(3)) + [answer]; opts.shuffle(using: &rng)
        let kinds = ["hundredsDigit", "tens3Digit", "ones3Digit"], prompts = ["How many hundreds?", "How many tens?", "How many ones?"]
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: kinds[place], type: .multipleChoice,
            prompt: prompts[place], equation: "\(n)",
            workspace: Workspace(filled: n / 100, total: n, blocks: [n]),
            choices: opts, correctChoice: opts.firstIndex(of: answer)!, target: answer)
    }

    /// 3-digit add or subtract, mixed. Carries and trades happen when the numbers call for them.
    static func threeDigit(skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>) -> Item {
        let isAdd = Bool.random(using: &rng)
        var a: Int, b: Int
        if isAdd {
            repeat {
                a = Int.random(in: 101...899, using: &rng); b = Int.random(in: 101...899, using: &rng)
            } while a + b > 999 || a % 10 == 0 || b % 10 == 0 || avoiding.contains(a) || avoiding.contains(b) || avoiding.contains(a + b)
            let o = plausible(answer: a + b, rng: &rng)
            return Item(
                id: "\(skillId)-\(index)", skillId: skillId, kind: "add3", type: .multipleChoice,
                prompt: "Add the ones, then the tens, then the hundreds", equation: "\(a) + \(b) = ?",
                workspace: Workspace(filled: a, total: a + b, blocks: [a, b]),
                choices: o.choices, correctChoice: o.correct, target: a + b)
        }
        repeat {
            a = Int.random(in: 201...999, using: &rng); b = Int.random(in: 101...(a - 1), using: &rng)
        } while b >= a || b % 10 == 0 || avoiding.contains(a) || avoiding.contains(b) || avoiding.contains(a - b)
        let o = plausible(answer: a - b, rng: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: "sub3", type: .multipleChoice,
            prompt: "Take away the ones, then the tens, then the hundreds", equation: "\(a) \u{2212} \(b) = ?",
            workspace: Workspace(filled: a - b, total: a, takeAway: true, blocks: [a]),
            choices: o.choices, correctChoice: o.correct, target: a - b)
    }

    /// 2-digit add, with or without carrying the ones.
    static func twoDigitAdd(regroup: Bool, skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>) -> Item {
        var a: Int, b: Int
        repeat {
            let aT = Int.random(in: 1...8, using: &rng), bT = Int.random(in: 1...8, using: &rng)
            let aO = Int.random(in: 0...9, using: &rng), bO = Int.random(in: 0...9, using: &rng)
            a = aT * 10 + aO; b = bT * 10 + bO
        } while (carryMismatch(a, b, regroup)) || a + b > 99 || avoiding.contains(a) || avoiding.contains(b) || avoiding.contains(a + b)
        let answer = a + b
        let o = plausible(answer: answer, rng: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: regroup ? "add2Regroup" : "add2", type: .multipleChoice,
            prompt: regroup ? "Add. The ones make a new ten." : "Add the ones, then the tens", equation: "\(a) + \(b) = ?",
            workspace: Workspace(filled: a, total: a + b, blocks: [a, b]),
            choices: o.choices, correctChoice: o.correct, target: answer)
    }

    private static func carryMismatch(_ a: Int, _ b: Int, _ regroup: Bool) -> Bool {
        let carries = a % 10 + b % 10 >= 10
        return regroup ? !carries : carries
    }

    /// 2-digit subtract, with or without trading a ten for ten ones.
    static func twoDigitSub(regroup: Bool, skillId: String, index: Int, rng: inout SeededGenerator, avoiding: Set<Int>) -> Item {
        var a: Int, b: Int
        repeat {
            a = Int.random(in: 20...99, using: &rng)
            b = Int.random(in: 11...a - 1, using: &rng)
            if b % 10 == 0 { b += 1 }
        } while b >= a || ((a % 10 < b % 10) != regroup) || avoiding.contains(a) || avoiding.contains(b) || avoiding.contains(a - b)
        let answer = a - b
        let o = plausible(answer: answer, rng: &rng)
        return Item(
            id: "\(skillId)-\(index)", skillId: skillId, kind: regroup ? "sub2Regroup" : "sub2", type: .multipleChoice,
            prompt: regroup ? "Take away. Trade a ten for ten ones." : "Take away the ones, then the tens", equation: "\(a) \u{2212} \(b) = ?",
            workspace: Workspace(filled: a - b, total: a, takeAway: true, blocks: [a]),
            choices: o.choices, correctChoice: o.correct, target: answer)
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
        while candidate.allNumbers.contains(item.target) && tries < 3000 {
            candidate = try build(generator: generator, skillId: item.skillId, index: -1, rng: &rng, avoiding: avoid)
            tries += 1
        }
        // Never fall through with an example that shows the answer.
        guard !candidate.allNumbers.contains(item.target) else { throw EngineError.invalidContent("no safe worked example for \(item.id)") }
        return candidate
    }
}
