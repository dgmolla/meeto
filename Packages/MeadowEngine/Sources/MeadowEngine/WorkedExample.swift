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

/// Numbers Bee counts aloud on a step, one number to a beat, each landing on the next dot slot.
public struct WalkCounting: Equatable, Codable {
    public enum Style: String, Equatable, Codable {
        /// Each counted dot fills green and the dots counted so far stay lit (the number trail).
        case trail
        /// The dots counted so far light, but keep their colour (dots that are already filled).
        case light
        /// The step's own highlight stays and the numbers are only said (a group, a column of blocks).
        case said
    }
    /// The numbers said, in order.
    public let numbers: ClosedRange<Int>
    /// The dot slot the first number lands on.
    public let firstSlot: Int
    /// The first slot of the trail, so the dots counted by an earlier step keep their fill.
    public let trailFrom: Int
    public let style: Style
    /// The numbers come after this many of the step's sentences: 0 before the line ("1, 2, 3, 4. This group has 4."), 1 between two sentences
    /// ("The tall sticks are tens. 1, 2, 3, 4. There are 4."), `Int.max` after all of them.
    public let after: Int
    /// The last number falls in tone, as the end of the count. False where more of the count follows on the next step.
    public let ends: Bool

    public init(numbers: ClosedRange<Int>, firstSlot: Int = 0, trailFrom: Int = 0, style: Style, after: Int = .max, ends: Bool = true) {
        self.numbers = numbers; self.firstSlot = firstSlot; self.trailFrom = trailFrom; self.style = style; self.after = after; self.ends = ends
    }
}

/// A picture that changes while a step plays, on top of its highlight.
public enum WalkEvent: Equatable, Codable {
    /// The last `count` dots are crossed off one at a time after the step's line.
    case crossOff(count: Int)
    /// The dots in these slots slide into the empty spots of the frame before them, as the step's line plays.
    case slide(Range<Int>)
}

/// One step of a worked example: something to look at, said in a short line, with the running result.
public struct WalkStep: Equatable, Codable {
    public let caption: String
    /// What is spoken. By default the caption: operations are spelled in words ("take away"), numbers are digits that speech reads as numbers.
    /// The running result is shown only; it can carry symbols such as the minus sign, which are never spoken.
    public let spoken: String
    public let highlight: WalkHighlight
    /// The running result shown big under the picture, when there is one.
    public let running: String?
    /// Numbers Bee counts aloud on this step, instead of or beside the line.
    public let counting: WalkCounting?
    /// What moves on this step.
    public let event: WalkEvent?
    /// A place-by-place step's trade, the numbers it names and the blocks it crosses off.
    public let blocks: WalkBlockStep?

    public init(caption: String, spoken: String? = nil, highlight: WalkHighlight, running: String? = nil, counting: WalkCounting? = nil, event: WalkEvent? = nil,
                blocks: WalkBlockStep? = nil) {
        self.caption = caption; self.spoken = spoken ?? caption; self.highlight = highlight; self.running = running
        self.counting = counting; self.event = event; self.blocks = blocks
    }
}

/// Walks through an example item one step at a time: every step shows part of the picture, says one short
/// thing, and ends on the example's own result. The example is a nearby item, never the kid's current one,
/// and every number a step mentions is part of `Item.allNumbers`, so the generator can keep the kid's own
/// answer out of it. Numbers Bee only counts aloud from one are left out (see `numbers(in:)`).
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
        case "add2", "add2Regroup", "add3", "sub2", "sub2Regroup", "sub3": return byPlace(ex)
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
        // A row of five at a time, so the count lines up with the picture. Bee says only the numbers, each as its dot fills,
        // so the step has no line of its own to speak.
        while start < n {
            let end = min(start + 5, n)
            out.append(WalkStep(caption: "", spoken: "", highlight: .dots(0..<end),
                                counting: WalkCounting(numbers: (start + 1)...end, firstSlot: start, style: .trail, ends: end == n)))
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
            WalkStep(caption: "This group has \(g[0]).", highlight: .group(0), running: "\(g[0])",
                     counting: WalkCounting(numbers: 1...g[0], style: .said, after: 0)),
            WalkStep(caption: "This group has \(g[1]).", highlight: .group(1), running: "\(g[1])",
                     counting: WalkCounting(numbers: 1...g[1], firstSlot: g[0], style: .said, after: 0)),
            WalkStep(caption: "\(answer) is \(more ? "more" : "less") than \(g[0] == answer ? g[1] : g[0]).", highlight: .group(g[0] == answer ? 0 : 1), running: "\(answer)")
        ]
    }

    private static func addingWithin10(_ ex: Item) -> [WalkStep] {
        let g = ex.workspace.groups
        return [
            WalkStep(caption: "Start with \(dots(g[0])).", highlight: .group(0), running: "\(g[0])"),
            WalkStep(caption: "Add \(g[1]) more.", highlight: .group(1), running: "\(g[0]) + \(g[1])"),
            WalkStep(caption: "Count on from \(g[0]) to find how many in all.", highlight: .allGroups, running: "\(g[0]) + \(g[1])",
                     counting: WalkCounting(numbers: (g[0] + 1)...(g[0] + g[1]), firstSlot: g[0], style: .light)),
            WalkStep(caption: "\(g[0]) and \(g[1]) make \(ex.target).", highlight: .allGroups, running: "\(ex.target)")
        ]
    }

    private static func makingTen(_ ex: Item) -> [WalkStep] {
        let g = ex.workspace.groups, a = g[0], b = g[1]
        let need = 10 - a, left = b - need
        return [
            WalkStep(caption: "Start with \(a) dots.", highlight: .group(0), running: "\(a)"),
            WalkStep(caption: "Take \(need) from the other group to fill up to ten.", highlight: .dots(a..<(a + need)), running: "10", event: .slide(a..<(a + need))),
            WalkStep(caption: "Count what is left over: \(left).", highlight: .dots((a + need)..<(a + b)), running: "10 + \(left)"),
            WalkStep(caption: "Ten and \(left) make \(ex.target).", highlight: .allGroups, running: "\(ex.target)")
        ]
    }

    private static func filling(_ ex: Item) -> [WalkStep] {
        let f = ex.workspace.filled, total = ex.workspace.total
        return [
            WalkStep(caption: f == 1 ? "This 1 is filled." : "These \(f) are filled.", highlight: .dots(0..<f), running: "\(f)"),
            WalkStep(caption: "These empty spots are what is missing.", highlight: .dots(f..<total), running: "\(f) + ?",
                     counting: WalkCounting(numbers: 1...(total - f), firstSlot: f, trailFrom: f, style: .trail)),
            WalkStep(caption: "\(ex.target) more fill it up to \(total).", highlight: .dots(0..<total), running: "\(ex.target)")
        ]
    }

    private static func subtracting(_ ex: Item) -> [WalkStep] {
        let total = ex.workspace.total, taken = ex.workspace.groups.count > 1 ? ex.workspace.groups[1] : total - ex.workspace.filled
        let left = total - taken
        return [
            WalkStep(caption: "Start with \(total) dots.", highlight: .dots(0..<total), running: "\(total)"),
            WalkStep(caption: "Take away \(taken).", highlight: .takenAway(taken), running: "\(total) \u{2212} \(taken)", event: .crossOff(count: taken)),
            WalkStep(caption: "Count what is left.", highlight: .dots(0..<left), running: "\(total) \u{2212} \(taken)",
                     counting: left > 0 ? WalkCounting(numbers: 1...left, style: .light) : nil),
            WalkStep(caption: left == 1 ? "1 is left." : "\(left) are left.", highlight: .dots(0..<left), running: "\(left)")
        ]
    }

    // MARK: Place value

    private static func placeValue(_ ex: Item) -> [WalkStep] {
        let n = ex.workspace.blocks.first ?? ex.operands.first ?? 0
        var out: [WalkStep] = []
        // Bee names the kind of block, counts that kind aloud as each block lights, then says how many.
        func counted(_ count: Int) -> WalkCounting? { count > 0 ? WalkCounting(numbers: 1...count, style: .said, after: 1, ends: false) : nil }
        if n >= 100 { out.append(WalkStep(caption: "The big flats are hundreds. \(there(n / 100))", highlight: .place(.hundreds), running: "\(n / 100)", counting: counted(n / 100))) }
        out.append(WalkStep(caption: "The tall sticks are tens. \(there(n / 10 % 10))", highlight: .place(.tens), running: "\(n / 10 % 10)", counting: counted(n / 10 % 10)))
        out.append(WalkStep(caption: "The little dots are ones. \(there(n % 10))", highlight: .place(.ones), running: "\(n % 10)", counting: counted(n % 10)))
        let place = ex.kind.hasPrefix("hundreds") ? "hundreds" : (ex.kind.hasPrefix("tens") ? "tens" : "ones")
        out.append(WalkStep(caption: "So there are \(ex.target) \(place).", highlight: .place(ex.kind.hasPrefix("hundreds") ? .hundreds : (ex.kind.hasPrefix("tens") ? .tens : .ones)), running: "\(ex.target)"))
        return out
    }

    /// Adding or taking away place by place, with the trades: the step check's own list, so the two never disagree.
    private static func byPlace(_ ex: Item) -> [WalkStep] {
        let adds = ex.kind.hasPrefix("add"), subtrahend = ex.operands.count > 1 ? ex.operands[1] : 0
        // A two-digit take-away keeps its tens in the 10s digit and has no hundreds.
        func digit(_ n: Int, _ place: WalkPlace) -> Int { place == .ones ? n % 10 : (place == .tens ? n / 10 % 10 : n / 100) }
        var done: [WalkTrade] = []
        return StepList.steps(for: ex).map { q in
            var block: WalkBlockStep?
            switch q.kind {
            case .newTen: block = WalkBlockStep(trade: WalkTrade(direction: .join, from: .ones, to: .tens))
            case .newHundred: block = WalkBlockStep(trade: WalkTrade(direction: .join, from: .tens, to: .hundreds))
            case .tradeTen: block = WalkBlockStep(trade: WalkTrade(direction: .breakUp, from: .tens, to: .ones))
            case .tradeHundred:
                // Trading a hundred for ten tens when the tens are short, or before the ones need the ten: the tens receive it either way.
                block = WalkBlockStep(trade: WalkTrade(direction: .breakUp, from: .hundreds, to: .tens))
            case .ones, .tens, .hundreds:
                if case .place(let p) = q.highlight {
                    block = adds ? WalkBlockStep(focus: [.number(0), .number(1)]) : WalkBlockStep(crossOff: digit(subtrahend, p))
                }
            case .total: break
            }
            if let b = block { block = WalkBlockStep(trade: b.trade, focus: b.focus, crossOff: b.crossOff, prior: done) } else if !done.isEmpty { block = WalkBlockStep(prior: done) }
            if let t = block?.trade { done.append(t) }
            return WalkStep(caption: q.caption, highlight: q.highlight, running: String(q.answer), blocks: block)
        }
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

    /// Every number a step says or shows, as digits or number words, so `Item.allNumbers` can include them. Numbers counted aloud from one
    /// (1, 2, 3 on the dots) are left out on purpose: the generator would otherwise find no example free of the kid's own answer.
    /// Counting on past a start (4 to 7 after 3) says the answers in between, so those stay in.
    /// "one" counts only where it states a number ("makes one"), since it is also a pronoun.
    public static func numbers(in steps: [WalkStep]) -> Set<Int> {
        var s = Set<Int>()
        for step in steps {
            if let c = step.counting, c.firstSlot > 0, c.style == .light { s.formUnion(c.numbers) }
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
