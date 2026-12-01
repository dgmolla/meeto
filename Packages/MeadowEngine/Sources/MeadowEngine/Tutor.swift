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
        case "tensDigit", "onesDigit":
            let tens = item.kind == "tensDigit"
            return Script(
                first: tens ? "Look at the blocks. The tall sticks are tens and the little dots are ones. Which do you count to find the tens?" : "Look at the blocks. The tall sticks are tens and the little dots are ones. Which do you count to find the ones?",
                second: tens ? "Count only the tall sticks, a stick at a time. Each stick is a group of ten." : "Count only the little dots, a dot at a time.",
                example: { ex in "Here is an example that is worked out: \(ex.operands[0]) has \(ex.operands[0] / 10) tens and \(ex.operands[0] % 10) ones." + ready },
                chips: ["Let me count", "I'm not sure"])
        case "hundredsDigit", "tens3Digit", "ones3Digit":
            let word = item.kind == "hundredsDigit" ? "hundreds" : (item.kind == "tens3Digit" ? "tens" : "ones")
            return Script(
                first: "Look at the blocks. The big flats are hundreds, the tall sticks are tens and the little dots are ones. Which do you count to find the \(word)?",
                second: item.kind == "hundredsDigit" ? "Count only the big flats, a flat at a time. Each flat is a group of one hundred." : (item.kind == "tens3Digit" ? "Count only the tall sticks, a stick at a time. Each stick is a group of ten." : "Count only the little dots, a dot at a time."),
                example: { ex in
                    let n = ex.operands[0]
                    return "Here is an example that is worked out: \(n) has \(n / 100) hundreds, \(n / 10 % 10) tens and \(n % 10) ones." + ready },
                chips: ["Let me count", "I'm not sure"])
        case "add3":
            return Script(
                first: "Add the ones first. Then add the tens. Then add the hundreds. Do any of them make a new group?",
                second: "Work from the little dots to the big flats. When ten of something is reached, trade it for one of the next size up.",
                example: { ex in
                    let o = ex.operands
                    return "Here is an example that is worked out: \(o[0]) + \(o[1]). The ones make \(o[0] % 10 + o[1] % 10), the tens make \(o[0] / 10 % 10 + o[1] / 10 % 10) and the hundreds make \(o[0] / 100 + o[1] / 100). After trading any group of ten up, the answer is \(ex.target)." + ready },
                chips: ["Let me try", "I'm not sure"])
        case "sub3":
            return Script(
                first: "Take away the ones first, then the tens, then the hundreds. Are there enough in each place?",
                second: "If a place does not have enough, trade one from the next size up. Then take away and count what is left.",
                example: { ex in
                    let o = ex.operands
                    return "Here is an example that is worked out: \(o[0]) take away \(o[1]). Take away \(o[1] % 10) ones, then \(o[1] / 10 % 10 * 10) for the tens, then \(o[1] / 100 * 100) for the hundreds, trading when a place runs short. What is left is \(ex.target)." + ready },
                chips: ["Let me try", "I'm not sure"])
        case "add2":
            return Script(
                first: "Add the ones first. Then add the tens. What do you get when you put them together?",
                second: "Count the little dots in both numbers. Then count the tall sticks in both numbers. Put the two counts together.",
                example: { ex in
                    let o = ex.operands
                    return "Here is an example that is worked out: \(o[0]) + \(o[1]). The ones make \(o[0] % 10 + o[1] % 10) and the tens make \((o[0] / 10 + o[1] / 10) * 10). Together that is \(ex.target)." + ready },
                chips: ["Let me try", "I'm not sure"])
        case "add2Regroup":
            return Script(
                first: "Add the ones first. Are there enough ones to make a new ten?",
                second: "When the ones make ten or more, trade ten ones for a new tall stick. Then add the tall sticks.",
                example: { ex in
                    let o = ex.operands, ones = o[0] % 10 + o[1] % 10
                    return "Here is an example that is worked out: \(o[0]) + \(o[1]). The ones make \(ones). Trade ten of them for a new ten, so \(ones - 10) ones are left. The tens make \((o[0] / 10 + o[1] / 10 + 1) * 10), so the answer is \(ex.target)." + ready },
                chips: ["Let me try", "I'm not sure"])
        case "sub2":
            return Script(
                first: "Take away the ones first. Then take away the tens. What is left?",
                second: "Take away the little dots first, then the tall sticks. Count what is left.",
                example: { ex in
                    let o = ex.operands
                    return "Here is an example that is worked out: \(o[0]) take away \(o[1]). The ones leave \(o[0] % 10 - o[1] % 10) and the tens leave \((o[0] / 10 - o[1] / 10) * 10). So \(ex.target) is left." + ready },
                chips: ["Let me try", "I'm not sure"])
        case "sub2Regroup":
            return Script(
                first: "Look at the ones. Are there enough ones to take away? If not, what could you trade?",
                second: "Trade a tall stick for ten little dots. Then take away the ones, and then the tens. Count what is left.",
                example: { ex in
                    let o = ex.operands, ones = o[0] % 10 + 10
                    return "Here is an example that is worked out: \(o[0]) take away \(o[1]). There are not enough ones, so trade a ten for ten ones. That makes \(ones) ones, and \(ones - o[1] % 10) are left. The tens leave \((o[0] / 10 - 1 - o[1] / 10) * 10). So \(ex.target) is left." + ready },
                chips: ["Let me try", "I'm not sure"])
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
