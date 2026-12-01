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

/// Authored hint templates. Works offline and is the safe default. It never states the answer.
public struct ScriptedFallbackPolicy: TutorPolicy {
    public init() {}

    public func nextTurn(for context: TutorContext) -> TutorTurn {
        let step = min(context.priorTurns.count, 3)
        let tapping = context.item.type == .workspaceTap
        switch step {
        case 0:
            return TutorTurn(kind: .question,
                text: tapping ? "Let's look at the objects together. Can you tap them one at a time?" : "Look at the empty spots. Can you count them out loud with me?",
                chips: ["Let me count", "I'm not sure"])
        case 1:
            return TutorTurn(kind: .question,
                text: tapping ? "Tap each object once and say the next number as you go. Where do you stop?" : "Touch each empty spot in turn and say the next number. Where do you land?",
                chips: ["Show me how to count", "I'm not sure"])
        default:
            let ex = context.nearbyExample
            let text = tapping
                ? "Here is an example that is worked out: to tap \(ex.target), touch each object and count up to \(ex.target). Now it's your turn. Try yours again."
                : "Here is an example that is worked out: \(ex.workspace.filled) are filled, so \(ex.target) more spots fill it up to \(ex.workspace.total). Now it's your turn. Try yours again."
            return TutorTurn(kind: .workedExample, text: text, chips: ["Try again"])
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
