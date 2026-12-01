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

    public init(filled: Int, total: Int, groups: [Int] = [], takeAway: Bool = false) {
        self.filled = filled; self.total = total; self.groups = groups; self.takeAway = takeAway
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

    /// Deterministic answer check. Screens never contain checking logic.
    public func check(_ answer: Answer) -> Bool {
        switch (type, answer) {
        case (.multipleChoice, .choice(let index)): return index == correctChoice
        case (.workspaceTap, .tapped(let count)): return count == target
        default: return false
        }
    }

    /// The correct answer as text. Used only as a do-not-state constraint for the tutor.
    public var answerText: String { String(target) }

    /// Every number a worked example built from this item would show.
    public var allNumbers: Set<Int> {
        var s: Set<Int> = [target]
        if kind != "countObjects" { s.insert(workspace.total); s.insert(workspace.filled) }   // a tap item's grid size is not shown in text
        for g in workspace.groups { s.insert(g) }
        for n in (prompt + " " + equation).components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap({ Int($0) }) { s.insert(n) }
        return s
    }
}
