import Foundation

/// Which part of the example's picture a step points at. The view lights it up and softens the rest.
public enum WalkHighlight: Equatable, Codable {
    case none
    /// Dots by slot, in picture order: the first row, the filled spots, the empty spots.
    case dots(Range<Int>)
    /// One whole group of a two-group picture (0 or 1).
    case group(Int)
    /// Both groups together.
    case allGroups
    /// A take-away picture: the last n dots are taken away.
    case takenAway(Int)
    /// A place-value column (hundreds flats, tens sticks, ones dots), across all numbers shown.
    case place(WalkPlace)
}

public enum WalkPlace: String, Equatable, Codable { case hundreds, tens, ones }

/// One step of a worked example: something to look at, said in a short line, with the running result.
public struct WalkStep: Equatable, Codable {
    public let caption: String
    /// What is spoken. By default the caption: operations are spelled in words ("take away"), numbers are digits that speech reads as numbers.
    /// The running result is shown only; it can carry symbols such as the minus sign, which are never spoken.
    public let spoken: String
    public let highlight: WalkHighlight
    /// The running result shown big under the picture, when there is one.
    public let running: String?

    public init(caption: String, spoken: String? = nil, highlight: WalkHighlight, running: String? = nil) {
        self.caption = caption; self.spoken = spoken ?? caption; self.highlight = highlight; self.running = running
    }
}

/// Walks through an example item one step at a time: every step shows part of the picture, says one short
/// thing, and ends on the example's own result. The example is a nearby item, never the kid's current one,
/// and every number a step mentions is part of `Item.allNumbers`, so the generator can keep the kid's own
/// answer out of it.
public enum WorkedExample {
    public static func steps(for ex: Item) -> [WalkStep] {
        switch ex.kind {
        case "countObjects": return counting(ex)
        case "compareMore", "compareLess": return comparing(ex)
        case "addWithin10": return addingWithin10(ex)
        case "addMakeTen": return makingTen(ex)
        case "fillTo": return filling(ex)
        case "subtractWithin10", "subtractWithin20": return subtracting(ex)
        case "tensDigit", "onesDigit", "hundredsDigit", "tens3Digit", "ones3Digit": return placeValue(ex)
        case "add2", "add2Regroup", "add3": return addingByPlace(ex)
        case "sub2", "sub2Regroup", "sub3": return subtractingByPlace(ex)
        default: return fallback(ex)
        }
    }

    private static func dots(_ n: Int) -> String { n == 1 ? "1 dot" : "\(n) dots" }
    private static func there(_ n: Int) -> String { n == 1 ? "There is 1." : "There are \(n)." }

    // MARK: Dots

    private static func counting(_ ex: Item) -> [WalkStep] {
        let n = ex.target
        var out: [WalkStep] = [WalkStep(caption: "Touch the first dot.", highlight: .dots(0..<1))]
        var start = 0
        // A row of five at a time, so the count lines up with the picture. No running numbers: counting aloud is the point.
        while start < n {
            let end = min(start + 5, n)
            out.append(WalkStep(caption: start == 0 ? "Keep going along the first row, a dot at a time." : "Keep going into the next row.", highlight: .dots(0..<end)))
            start = end
        }
        out.append(WalkStep(caption: "All counted. \(there(n))", spoken: "All counted. \(there(n))", highlight: .dots(0..<n), running: "\(n)"))
        return out
    }

    private static func comparing(_ ex: Item) -> [WalkStep] {
        let g = ex.workspace.groups
        let more = ex.kind == "compareMore"
        let answer = more ? max(g[0], g[1]) : min(g[0], g[1])
        return [
            WalkStep(caption: "This group has \(g[0]).", highlight: .group(0), running: "\(g[0])"),
            WalkStep(caption: "This group has \(g[1]).", highlight: .group(1), running: "\(g[1])"),
            WalkStep(caption: "\(answer) is \(more ? "more" : "less") than \(g[0] == answer ? g[1] : g[0]).", highlight: .group(g[0] == answer ? 0 : 1), running: "\(answer)")
        ]
    }

    private static func addingWithin10(_ ex: Item) -> [WalkStep] {
        let g = ex.workspace.groups
        return [
            WalkStep(caption: "Start with \(dots(g[0])).", highlight: .group(0), running: "\(g[0])"),
            WalkStep(caption: "Add \(g[1]) more.", highlight: .group(1), running: "\(g[0]) + \(g[1])"),
            WalkStep(caption: "Count on from \(g[0]) to find how many in all.", highlight: .allGroups, running: "\(g[0]) + \(g[1])"),
            WalkStep(caption: "\(g[0]) and \(g[1]) make \(ex.target).", highlight: .allGroups, running: "\(ex.target)")
        ]
    }

    private static func makingTen(_ ex: Item) -> [WalkStep] {
        let g = ex.workspace.groups, a = g[0], b = g[1]
        let need = 10 - a, left = b - need
        return [
            WalkStep(caption: "Start with \(a) dots.", highlight: .group(0), running: "\(a)"),
            WalkStep(caption: "Take \(need) from the other group to fill up to ten.", highlight: .dots(a..<(a + need)), running: "10"),
            WalkStep(caption: "Count what is left over: \(left).", highlight: .dots((a + need)..<(a + b)), running: "10 + \(left)"),
            WalkStep(caption: "Ten and \(left) make \(ex.target).", highlight: .allGroups, running: "\(ex.target)")
        ]
    }

    private static func filling(_ ex: Item) -> [WalkStep] {
        let f = ex.workspace.filled, total = ex.workspace.total
        return [
            WalkStep(caption: f == 1 ? "This 1 is filled." : "These \(f) are filled.", highlight: .dots(0..<f), running: "\(f)"),
            WalkStep(caption: "These empty spots are what is missing.", highlight: .dots(f..<total), running: "\(f) + ?"),
            WalkStep(caption: "\(ex.target) more fill it up to \(total).", highlight: .dots(0..<total), running: "\(ex.target)")
        ]
    }

    private static func subtracting(_ ex: Item) -> [WalkStep] {
        let total = ex.workspace.total, taken = ex.workspace.groups.count > 1 ? ex.workspace.groups[1] : total - ex.workspace.filled
        let left = total - taken
        return [
            WalkStep(caption: "Start with \(total) dots.", highlight: .dots(0..<total), running: "\(total)"),
            WalkStep(caption: "Take away \(taken).", highlight: .takenAway(taken), running: "\(total) \u{2212} \(taken)"),
            WalkStep(caption: "Count what is left.", highlight: .dots(0..<left), running: "\(total) \u{2212} \(taken)"),
            WalkStep(caption: left == 1 ? "1 is left." : "\(left) are left.", highlight: .dots(0..<left), running: "\(left)")
        ]
    }

    // MARK: Place value

    private static func placeValue(_ ex: Item) -> [WalkStep] {
        let n = ex.workspace.blocks.first ?? ex.operands.first ?? 0
        var out: [WalkStep] = []
        if n >= 100 { out.append(WalkStep(caption: "The big flats are hundreds. \(there(n / 100))", highlight: .place(.hundreds), running: "\(n / 100)")) }
        out.append(WalkStep(caption: "The tall sticks are tens. \(there(n / 10 % 10))", highlight: .place(.tens), running: "\(n / 10 % 10)"))
        out.append(WalkStep(caption: "The little dots are ones. \(there(n % 10))", highlight: .place(.ones), running: "\(n % 10)"))
        let place = ex.kind.hasPrefix("hundreds") ? "hundreds" : (ex.kind.hasPrefix("tens") ? "tens" : "ones")
        out.append(WalkStep(caption: "So there are \(ex.target) \(place).", highlight: .place(ex.kind.hasPrefix("hundreds") ? .hundreds : (ex.kind.hasPrefix("tens") ? .tens : .ones)), running: "\(ex.target)"))
        return out
    }

    /// Adding place by place, carrying when a place reaches ten.
    private static func addingByPlace(_ ex: Item) -> [WalkStep] {
        let n = ex.workspace.blocks, a = n[0], b = n[1]
        let three = a >= 100 || b >= 100
        var out: [WalkStep] = []
        let o = a % 10 + b % 10
        let carryT = o >= 10 ? 1 : 0
        out.append(WalkStep(caption: "Add the ones: \(a % 10) and \(b % 10) make \(o).", highlight: .place(.ones), running: "\(o)"))
        if carryT == 1 {
            out.append(WalkStep(caption: "That is ten or more. Trade ten ones for a new ten. \(o - 10) ones are left.", highlight: .place(.ones), running: "\(o - 10)"))
        }
        let t = a / 10 % 10 + b / 10 % 10 + carryT
        let carryH = three && t >= 10 ? 1 : 0
        let tensText = carryT == 1 ? "Add the tens: \(a / 10 % 10) and \(b / 10 % 10), plus the new ten, make \(t)." : "Add the tens: \(a / 10 % 10) and \(b / 10 % 10) make \(t)."
        out.append(WalkStep(caption: tensText, highlight: .place(.tens), running: "\(t)"))
        if carryH == 1 {
            out.append(WalkStep(caption: "That is ten or more. Trade ten tens for a new hundred. \(t - 10) tens are left.", highlight: .place(.tens), running: "\(t - 10)"))
        }
        if three {
            let h = a / 100 + b / 100 + carryH
            out.append(WalkStep(caption: carryH == 1 ? "Add the hundreds: \(a / 100) and \(b / 100), plus the new hundred, make \(h)." : "Add the hundreds: \(a / 100) and \(b / 100) make \(h).", highlight: .place(.hundreds), running: "\(h)"))
        }
        out.append(WalkStep(caption: "Put the places together: \(ex.target).", highlight: .none, running: "\(ex.target)"))
        return out
    }

    /// Taking away place by place, trading when a place does not have enough.
    private static func subtractingByPlace(_ ex: Item) -> [WalkStep] {
        let a = ex.workspace.blocks.first ?? 0, b = ex.operands.count > 1 ? ex.operands[1] : 0
        let three = a >= 100
        var out: [WalkStep] = []
        var ao = a % 10, at = a / 10 % 10, ah = a / 100
        if !three { at = a / 10 }
        let bo = b % 10, bt = three ? b / 10 % 10 : b / 10, bh = b / 100
        // ones: when there are not enough, trade a ten for ten ones. With no tens to trade, trade a hundred for ten tens first.
        if ao < bo {
            if three, at == 0 {
                out.append(WalkStep(caption: "There are no tens to trade. Trade a hundred for ten tens first.", highlight: .place(.hundreds), running: "10"))
                at = 10; ah -= 1
            }
            out.append(WalkStep(caption: "\(ao) ones are not enough to take away \(bo). Trade a ten for ten ones.", highlight: .place(.ones), running: "\(ao + 10)"))
            ao += 10; at -= 1
        }
        out.append(WalkStep(caption: "Take away the ones: \(ao) take away \(bo) leaves \(ao - bo).", highlight: .place(.ones), running: "\(ao - bo)"))
        // tens
        if three, at < bt {
            out.append(WalkStep(caption: "\(at) tens are not enough to take away \(bt). Trade a hundred for ten tens.", highlight: .place(.tens), running: "\(at + 10)"))
            at += 10; ah -= 1
        }
        out.append(WalkStep(caption: "Take away the tens: \(at) take away \(bt) leaves \(at - bt).", highlight: .place(.tens), running: "\(at - bt)"))
        if three {
            out.append(WalkStep(caption: "Take away the hundreds: \(ah) take away \(bh) leaves \(ah - bh).", highlight: .place(.hundreds), running: "\(ah - bh)"))
        }
        out.append(WalkStep(caption: "Put the places together: \(ex.target) is left.", highlight: .none, running: "\(ex.target)"))
        return out
    }

    private static func fallback(_ ex: Item) -> [WalkStep] {
        [WalkStep(caption: "Look at the picture. The answer is \(ex.target).", highlight: .none, running: "\(ex.target)")]
    }

    // MARK: Numbers the steps mention

    private static let numberWords: [String: Int] = {
        var d: [String: Int] = [:]
        for (i, w) in TutorGuard.words.enumerated() where i != 1 { d[w] = i }
        return d
    }()
    private static let statingWords: Set<String> = ["is", "are", "equals", "makes", "make", "get", "gets", "need", "needs", "it's", "answer"]

    /// Every number a step says or shows, as digits or number words, so `Item.allNumbers` can include them.
    /// "one" counts only where it states a number ("makes one"), since it is also a pronoun.
    public static func numbers(in steps: [WalkStep]) -> Set<Int> {
        var s = Set<Int>()
        for step in steps {
            for text in [step.caption, step.spoken, step.running ?? ""] {
                var previous: String?
                for raw in text.lowercased().split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "'") }) {
                    let token = String(raw)
                    if let n = Int(token) { s.insert(n) }
                    else if let n = numberWords[token] { s.insert(n) }
                    else if token == "one", previous == nil || statingWords.contains(previous!) { s.insert(1) }
                    previous = token
                }
            }
        }
        return s
    }
}
