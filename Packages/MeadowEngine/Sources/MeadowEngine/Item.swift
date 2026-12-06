import Foundation

/// Item types are the building blocks a lesson is made from.
/// A new item type is the extension point: it needs engine support, one renderer and tests.
public enum ItemType: String, Codable, Equatable {
    case multipleChoice
    case workspaceTap
}

/// What the kid did. The engine checks it; views only send it.
public enum Answer: Equatable, Codable {
    case choice(Int)
    case tapped(Int)
}

/// An objects workspace shown with the item (for example dots).
public struct Workspace: Equatable, Codable {
    public let filled: Int
    public let total: Int
    /// Optional groups of objects, drawn in different colors (the two addends, or two groups to compare).
    public let groups: [Int]
    /// When true the last group is shown as taken away (subtraction).
    public let takeAway: Bool
    /// Numbers drawn as place-value blocks (tens sticks and ones dots). Empty for dot problems.
    public let blocks: [Int]

    public init(filled: Int, total: Int, groups: [Int] = [], takeAway: Bool = false, blocks: [Int] = []) {
        self.filled = filled; self.total = total; self.groups = groups; self.takeAway = takeAway; self.blocks = blocks
    }
}

public struct Item: Equatable, Identifiable, Codable {
    public let id: String
    public let skillId: String
    /// The problem shape, which picks the authored hint material (for example "compare" or "addMakeTen").
    public let kind: String
    public let type: ItemType
    public let prompt: String
    public let equation: String
    public let workspace: Workspace
    public let choices: [Int]
    /// Multiple choice: the index of the correct choice. Workspace tap: unused.
    public let correctChoice: Int
    /// The number the kid must reach: the missing number, or how many to tap.
    public let target: Int
    /// The slip behind each choice, in the choices' order: nil for the right one. Empty where a choice is not a multiple-choice answer.
    public var choiceSlips: [Slip?] = []

    /// The slip a wrong tap points to. Nil for a right answer or a tap that is not a choice.
    public func slip(for answer: Answer) -> Slip? {
        guard case .choice(let index) = answer, choiceSlips.indices.contains(index) else { return nil }
        return choiceSlips[index]
    }

    /// Deterministic answer check. Screens never contain checking logic.
    public func check(_ answer: Answer) -> Bool {
        switch (type, answer) {
        case (.multipleChoice, .choice(let index)): return index == correctChoice
        case (.workspaceTap, .tapped(let count)): return count == target
        default: return false
        }
    }

    /// The numbers written in the equation, in order.
    public var operands: [Int] {
        equation.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
    }

    /// The correct answer as text. Used only as a do-not-state constraint for the tutor.
    public var answerText: String { String(target) }

    /// Every number a worked example built from this item would show.
    public var allNumbers: Set<Int> {
        var s: Set<Int> = [target]
        if kind != "countObjects" { s.insert(workspace.total); s.insert(workspace.filled) }   // a tap item's grid size is not shown in text
        for g in workspace.groups { s.insert(g) }
        // Place-value problems: a worked example shows the digits and the partial sums too.
        for n in workspace.blocks { s.insert(n); s.insert(n / 10); s.insert(n % 10); if n >= 100 { s.insert(n / 100); s.insert(n / 10 % 10); s.insert(n % 100); s.insert(n / 100 * 100); s.insert(n / 10 % 10 * 10) } }
        let nums = workspace.blocks
        let ops = operands
        if nums.count == 2, kind == "add3" {
            let a = nums[0], b = nums[1]
            let o = a % 10 + b % 10, t = a / 10 % 10 + b / 10 % 10, h = a / 100 + b / 100
            for v in [o, t, t + 1, h, h + 1] { s.insert(v); s.insert(v * 10); s.insert(v * 100); s.insert(v % 10); s.insert(v / 10) }
            s.formUnion([a + b % 10, a + b % 100, a + b / 10 % 10 * 10])
        } else if nums.count == 2 {
            let o = nums[0] % 10 + nums[1] % 10, t = nums[0] / 10 + nums[1] / 10
            s.formUnion([o, o - 10, t, t + 1, t * 10, (t + 1) * 10, o % 10, o / 10])
        }
        if nums.count == 1, kind == "sub3", ops.count >= 2 {
            let a = nums[0], b = ops[1]
            // Step by step: take the ones, then the tens, then the hundreds (each partial answer is shown).
            s.formUnion([b, b % 10, b / 10 % 10, b / 100, b / 10 % 10 * 10, b / 100 * 100, a - b % 10, a - b % 100])
            for v in [a / 100 - b / 100, a / 100 - b / 100 - 1, a / 10 % 10 - b / 10 % 10, a % 10 - b % 10] { s.insert(v); s.insert(v * 10); s.insert(v * 100) }
        }
        if nums.count == 1, kind.hasPrefix("sub2"), ops.count >= 2 {
            let a = nums[0], b = ops[1]
            let o = a % 10 - b % 10, t = a / 10 - b / 10
            s.formUnion([b, b / 10, b % 10, o, t, t * 10, (t - 1) * 10, a % 10 + 10, a % 10 + 10 - b % 10, a / 10 - 1])
        }
        // Whatever a worked-example walkthrough of this item would say or show, in digits or words.
        s.formUnion(WorkedExample.numbers(in: WorkedExample.steps(for: self)))
        return s
    }
}
