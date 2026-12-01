import Foundation

public enum TurnKind: String, Equatable, Codable {
    case question
    case workedExample
}

/// One tutor turn: spoken and shown, answered by tapping a chip or acting on the problem.
public struct TutorTurn: Equatable, Codable {
    public let kind: TurnKind
    public let text: String
    /// Reply chips. Never contain the item's answer.
    public let chips: [String]
    public init(kind: TurnKind, text: String, chips: [String] = []) {
        self.kind = kind; self.text = text; self.chips = chips
    }
}

/// What the engine hands the tutor. The engine supplies it; the model does not invent it.
public struct TutorContext {
    /// The question as shown, with the workspace state on screen.
    public let item: Item
    public let skillName: String
    /// The kid's attempts on this item, in order. Each was already checked wrong by the engine.
    public let attempts: [Answer]
    /// Prior tutor turns on this item, so the tutor narrows instead of repeating.
    public let priorTurns: [TutorTurn]
    /// A nearby worked example for the worked-example rung. Never the current item.
    public let nearbyExample: Item
    /// The engine-known correct answer, as a do-not-state constraint. Never read it out.
    public let doNotState: String
}

/// The seam. It can be an LLM policy or the authored fallback. The engine owns correctness
/// and never takes the tutor's word for an answer. Which policy ships in v0 is OPEN.
public protocol TutorPolicy {
    func nextTurn(for context: TutorContext) -> TutorTurn
}

/// Authored hint templates, written per problem shape. Works offline and is the safe default.
/// It never states the answer: the questions contain no numbers, and a worked example uses a nearby item.
public struct ScriptedFallbackPolicy: TutorPolicy {
    public init() {}

    private struct Script { let first: String; let second: String; let example: (Item) -> String; let chips: [String] }

    private func script(for item: Item) -> Script {
        let ready = " Now it's your turn. Try yours again."
        switch item.kind {
        case "countObjects":
            return Script(
                first: "Let's look at the objects together. Can you tap them one at a time?",
                second: "Tap each object once and say the next number as you go. Where do you stop?",
                example: { ex in "Here is an example that is worked out: to tap \(ex.target), touch each object and count up to \(ex.target)." + ready },
                chips: ["Let me count", "I'm not sure"])
        case "compareMore", "compareLess":
            let more = item.kind == "compareMore"
            return Script(
                first: more ? "Look at both groups of dots. Point to each group. Which looks bigger?" : "Look at both groups of dots. Point to each group. Which looks smaller?",
                second: more ? "Count the first group out loud, then count the second group. Which count got bigger?" : "Count the first group out loud, then count the second group. Which count stayed smaller?",
                example: { ex in
                    let g = ex.workspace.groups
                    return "Here is an example that is worked out: a group of \(g[0]) dots and a group of \(g[1]) dots. \(more ? max(g[0], g[1]) : min(g[0], g[1])) is \(more ? "more" : "less")." + ready },
                chips: ["Let me look", "I'm not sure"])
        case "addWithin10":
            return Script(
                first: "Look at the two groups of dots. How many are there altogether? Can you count them all?",
                second: "Start at the first group's number and count on, a dot at a time. Where do you stop?",
                example: { ex in
                    let g = ex.workspace.groups
                    return "Here is an example that is worked out: \(g[0]) dots and \(g[1]) dots together make \(ex.target) dots." + ready },
                chips: ["Let me count", "I'm not sure"])
        case "addMakeTen":
            return Script(
                first: "Look at the first group. How many more dots would fill it up to 10?",
                second: "Move that many dots over to fill the group up to 10. Then count the dots you have left over. What do you have now?",
                example: { ex in
                    let g = ex.workspace.groups
                    return "Here is an example that is worked out: \(g[0]) and \(g[1]) together make \(ex.target). First fill \(g[0]) up to 10, then count on the rest." + ready },
                chips: ["Let me try", "I'm not sure"])
        case "subtractWithin10", "subtractWithin20":
            return Script(
                first: "Look at all the dots. Some are taken away. Can you count the dots that are left?",
                second: "Start with all the dots and take them away a dot at a time. Count what is left.",
                example: { ex in
                    let g = ex.workspace.groups
                    return "Here is an example that is worked out: \(ex.workspace.total) take away \(g[1]) leaves \(ex.target)." + ready },
                chips: ["Let me count", "I'm not sure"])
        default: // fillTo
            return Script(
                first: "Look at the empty spots. Can you count them out loud with me?",
                second: "Touch each empty spot in turn and say the next number. Where do you land?",
                example: { ex in "Here is an example that is worked out: \(ex.workspace.filled) are filled, so \(ex.target) more spots fill it up to \(ex.workspace.total)." + ready },
                chips: ["Let me count", "I'm not sure"])
        }
    }

    public func nextTurn(for context: TutorContext) -> TutorTurn {
        let s = script(for: context.item)
        switch min(context.priorTurns.count, 3) {
        case 0: return TutorTurn(kind: .question, text: s.first, chips: s.chips)
        case 1: return TutorTurn(kind: .question, text: s.second, chips: ["Show me how to count", s.chips[1]])
        default: return TutorTurn(kind: .workedExample, text: s.example(context.nearbyExample), chips: ["Try again"])
        }
    }
}

/// Checks every tutor turn before the kid sees it, whichever policy wrote it.
public enum TutorGuard {
    static let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                        "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]

    /// True if the text states the answer, as digits or as a number word.
    public static func statesAnswer(_ text: String, answer: String) -> Bool {
        let lower = text.lowercased()
        if lower.range(of: "(?<![0-9])\(NSRegularExpression.escapedPattern(for: answer))(?![0-9])", options: .regularExpression) != nil { return true }
        guard let n = Int(answer), n >= 0, n < words.count else { return false }
        if n == 1 {
            // "one" is also a pronoun ("the same one"), so only flag it where it states a number.
            let stating = "(\\b(is|are|equals|makes|make|get|gets|need|needs|it's|answer)\\s+one\\b)|(^\\s*one\\b)"
            return lower.range(of: stating, options: .regularExpression) != nil
        }
        return lower.range(of: "\\b\(words[n])\\b", options: .regularExpression) != nil
    }

    public static func isSafe(_ turn: TutorTurn, answer: String) -> Bool {
        !statesAnswer(turn.text, answer: answer) && !turn.chips.contains { statesAnswer($0, answer: answer) }
    }

    /// Returns the policy's turn if safe, otherwise the authored fallback turn.
    public static func sanitize(_ turn: TutorTurn, context: TutorContext) -> TutorTurn {
        if isSafe(turn, answer: context.doNotState) { return turn }
        return ScriptedFallbackPolicy().nextTurn(for: context)
    }
}
