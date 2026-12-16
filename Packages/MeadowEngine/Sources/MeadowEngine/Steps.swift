import Foundation

/// What one step of a place-by-place problem is about.
public enum StepKind: String, Codable, Equatable {
    case ones, newTen, tens, newHundred, hundreds
    /// Taking away: a ten traded for ten ones, or a hundred traded for ten tens.
    case tradeTen, tradeHundred
    /// Putting the places together: the problem's own question and its own choices.
    case total
}

/// One question of a step check: a short prompt, four tiles, the place to light, and what is shown once it is done.
/// Every wrong tile is built from a named slip, as the problem's own choices are.
public struct StepQuestion: Equatable, Codable {
    public let kind: StepKind
    public let prompt: String
    public let choices: [Int]
    public let correctChoice: Int
    /// The slip behind each choice, in the choices' order: nil for the right one.
    public let choiceSlips: [Slip?]
    public let highlight: WalkHighlight
    /// The step's result as a few words, shown with the finished steps.
    public let recap: String
    /// The step as the worked example says it, with its result.
    public let caption: String

    public var answer: Int { choices[correctChoice] }

    /// Where a slip on this step happened: the place the step lights, or on a step that lights none (putting the places together)
    /// wherever it happened on the whole problem.
    public func place(of slip: Slip, on item: Item) -> WalkPlace? {
        if case .place(let place) = highlight { return place }
        return slip.place(on: item)
    }
}

/// The steps of a bigger problem, place by place. The worked example of these kinds is built from this list too,
/// so the walkthrough and the step check never disagree: the n-th question is the n-th walkthrough step, and its answer is the running result.
public enum StepList {
    public static let kinds: Set<String> = ["add2", "add2Regroup", "sub2", "sub2Regroup", "add3", "sub3"]

    public static func supports(_ kind: String) -> Bool { kinds.contains(kind) }

    public static func steps(for item: Item) -> [StepQuestion] {
        guard supports(item.kind) else { return [] }
        return item.kind.hasPrefix("add") ? adding(item) : subtracting(item)
    }

    /// The step a slip points to, or nil when the slip names no place (a near miss, a tap before looking).
    public static func startIndex(for slip: Slip, in steps: [StepQuestion]) -> Int? {
        func first(_ kinds: StepKind...) -> Int? { kinds.lazy.compactMap { k in steps.firstIndex { $0.kind == k } }.first }
        switch slip {
        case .leftOutNewTen: return first(.newTen, .tens)
        case .leftOutNewHundred: return first(.newHundred, .hundreds)
        case .countedExtraTen, .tensOffByOne: return first(.tens)
        case .hundredsOffByOne: return first(.hundreds)
        case .countedOneOff, .addedInstead, .subtractedInstead: return first(.ones)
        case .smallerFromLarger:
            // The trade in the place where the smaller digit stopped the child: the ones whenever they are short, even when the empty tens
            // trade a hundred first (305 - 168), so the lit place is the one Bee's line names.
            return first(.tradeTen, .tradeHundred, .ones)
        case .keptTheTen:
            // The ten that was kept is the one a ten-for-ones trade took, so the tens step is where it shows, even when a hundred was traded first
            // (305 - 168). Only a take-away whose sole trade is a hundred for ten tens keeps the hundred instead.
            if steps.contains(where: { $0.kind == .tradeTen }) { return first(.tens) }
            return steps.contains(where: { $0.kind == .tradeHundred }) ? first(.hundreds, .tens) : first(.tens)
        case .swappedDigits: return first(.total)
        default: return nil
        }
    }

    // MARK: Building

    private static func question(_ item: Item, _ kind: StepKind, prompt: String, recap: String, caption: String, highlight: WalkPlace,
                                 answer: Int, candidates: [SlipCandidate]) -> StepQuestion {
        // The same item always gets the same tiles in the same order.
        var seed: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in (item.id + kind.rawValue + String(answer)).utf8 { seed = (seed ^ UInt64(byte)) &* 0x100_0000_01b3 }
        var rng = SeededGenerator(seed: seed)
        let wrongs = SlipChoices.wrongChoices(answer: answer, candidates: candidates, valid: 0...20, rng: &rng)
        let o = SlipChoices.build(answer: answer, wrongs: wrongs, rng: &rng)
        return StepQuestion(kind: kind, prompt: prompt, choices: o.choices, correctChoice: o.correct, choiceSlips: o.slips,
                            highlight: .place(highlight), recap: recap, caption: caption)
    }

    private static func total(_ item: Item, _ prefix: String, caption: String) -> StepQuestion {
        StepQuestion(kind: .total, prompt: "Put the places together. \(item.prompt)", choices: item.choices, correctChoice: item.correctChoice,
                     choiceSlips: item.choiceSlips, highlight: .none, recap: "\(prefix): \(item.target)", caption: caption)
    }

    /// "1 ten", "2 tens": a child reads these words aloud.
    private static func units(_ n: Int, _ plural: String) -> String { n == 1 ? "1 \(plural.dropLast())" : "\(n) \(plural)" }

    private static func pair(_ n: Int, _ slip: Slip) -> [SlipCandidate] {
        [SlipCandidate(value: n + 1, slip: slip), SlipCandidate(value: n - 1, slip: slip)]
    }

    private static func adding(_ item: Item) -> [StepQuestion] {
        let a = item.workspace.blocks[0], b = item.workspace.blocks[1]
        let three = item.kind == "add3"
        var out: [StepQuestion] = []
        let ao = a % 10, bo = b % 10, o = ao + bo
        out.append(question(item, .ones, prompt: "Ones first. \(units(ao, "ones")) and \(units(bo, "ones")) make how many?", recap: "Ones: \(o)",
                            caption: "Add the ones: \(ao) and \(bo) make \(o).", highlight: .ones, answer: o, candidates: pair(o, .countedOneOff)))
        let carryT = o >= 10 ? 1 : 0
        if carryT == 1 {
            out.append(question(item, .newTen, prompt: "That is ten or more. Trade ten ones for a new ten. How many ones are left?", recap: "\(units(o - 10, "ones")) left",
                                caption: "That is ten or more. Trade ten ones for a new ten. \(units(o - 10, "ones")) \(o == 11 ? "is" : "are") left.", highlight: .ones, answer: o - 10, candidates: [SlipCandidate(value: o, slip: .leftOutNewTen)] + pair(o - 10, .countedOneOff)))
        }
        let at = a / 10 % 10, bt = b / 10 % 10, t = at + bt + carryT
        let plusTen = carryT == 1 ? ", plus the new ten," : ""
        let tensCandidates = carryT == 1
            ? [SlipCandidate(value: t - 1, slip: .leftOutNewTen), SlipCandidate(value: t + 1, slip: .countedExtraTen)]
            : pair(t, .tensOffByOne)
        out.append(question(item, .tens, prompt: "Tens next. \(units(at, "tens")) and \(units(bt, "tens"))\(plusTen) make how many?", recap: "Tens: \(t)",
                            caption: "Add the tens: \(at) and \(bt)\(carryT == 1 ? ", plus the new ten," : "") make \(t).", highlight: .tens, answer: t, candidates: tensCandidates))
        var carryH = 0
        if three, t >= 10 {
            carryH = 1
            out.append(question(item, .newHundred, prompt: "That is ten or more. Trade ten tens for a new hundred. How many tens are left?", recap: "\(units(t - 10, "tens")) left",
                                caption: "That is ten or more. Trade ten tens for a new hundred. \(units(t - 10, "tens")) \(t == 11 ? "is" : "are") left.", highlight: .tens, answer: t - 10, candidates: [SlipCandidate(value: t, slip: .leftOutNewHundred)] + pair(t - 10, .tensOffByOne)))
        }
        if three {
            let ah = a / 100, bh = b / 100, h = ah + bh + carryH
            let plusHundred = carryH == 1 ? ", plus the new hundred," : ""
            let candidates = (carryH == 1 ? [SlipCandidate(value: h - 1, slip: .leftOutNewHundred)] : []) + pair(h, .hundredsOffByOne)
            out.append(question(item, .hundreds, prompt: "Hundreds now. \(units(ah, "hundreds")) and \(units(bh, "hundreds"))\(plusHundred) make how many?", recap: "Hundreds: \(h)",
                                caption: "Add the hundreds: \(ah) and \(bh)\(carryH == 1 ? ", plus the new hundred," : "") make \(h).", highlight: .hundreds, answer: h, candidates: candidates))
        }
        out.append(total(item, "Total", caption: "Put the places together: \(item.target)."))
        return out
    }

    private static func subtracting(_ item: Item) -> [StepQuestion] {
        let a = item.workspace.blocks[0], b = item.operands.count > 1 ? item.operands[1] : 0
        let three = item.kind == "sub3"
        var out: [StepQuestion] = []
        var ao = a % 10, at = three ? a / 10 % 10 : a / 10, ah = a / 100
        let bo = b % 10, bt = three ? b / 10 % 10 : b / 10, bh = b / 100
        var tradedTen = false, tradedHundred = false
        if ao < bo {
            if three, at == 0 {
                out.append(question(item, .tradeHundred, prompt: "There are no tens to trade. Trade a hundred for ten tens. How many tens now?", recap: "10 tens",
                                    caption: "There are no tens to trade. Trade a hundred for ten tens first.", highlight: .hundreds, answer: 10, candidates: pair(10, .tensOffByOne)))
                at = 10; ah -= 1; tradedHundred = true
            }
            out.append(question(item, .tradeTen, prompt: "\(units(ao, "ones")) \(ao == 1 ? "is" : "are") not enough to take away \(bo). Trade a ten for ten ones. How many ones now?", recap: "\(ao + 10) ones",
                                caption: "\(units(ao, "ones")) \(ao == 1 ? "is" : "are") not enough to take away \(bo). Trade a ten for ten ones.", highlight: .ones, answer: ao + 10, candidates: [SlipCandidate(value: ao, slip: .smallerFromLarger)] + pair(ao + 10, .countedOneOff)))
            ao += 10; at -= 1; tradedTen = true
        }
        let ones = ao - bo
        let onesCandidates = (tradedTen ? [SlipCandidate(value: bo - (ao - 10), slip: .smallerFromLarger)] : [])
            + pair(ones, .countedOneOff) + (three ? [] : [SlipCandidate(value: ao + bo, slip: .addedInstead)])
        out.append(question(item, .ones, prompt: "Ones: \(ao) take away \(bo) leaves how many?", recap: "Ones: \(ones)",
                            caption: "Take away the ones: \(ao) take away \(bo) leaves \(ones).", highlight: .ones, answer: ones, candidates: onesCandidates))
        if three, at < bt {
            out.append(question(item, .tradeHundred, prompt: "\(units(at, "tens")) \(at == 1 ? "is" : "are") not enough to take away \(bt). Trade a hundred for ten tens. How many tens now?", recap: "\(at + 10) tens",
                                caption: "\(units(at, "tens")) \(at == 1 ? "is" : "are") not enough to take away \(bt). Trade a hundred for ten tens.", highlight: .tens, answer: at + 10,
                                candidates: [SlipCandidate(value: at, slip: .smallerFromLarger)] + pair(at + 10, .tensOffByOne)))
            at += 10; ah -= 1; tradedHundred = true
        }
        let tens = at - bt
        let tensCandidates = (tradedTen ? [SlipCandidate(value: tens + 1, slip: .keptTheTen)] : []) + pair(tens, .tensOffByOne)
        out.append(question(item, .tens, prompt: "Tens: \(at) take away \(bt) leaves how many?", recap: "Tens: \(tens)",
                            caption: "Take away the tens: \(at) take away \(bt) leaves \(tens).", highlight: .tens, answer: tens, candidates: tensCandidates))
        if three {
            let hundreds = ah - bh
            let candidates = (tradedHundred ? [SlipCandidate(value: hundreds + 1, slip: .keptTheTen)] : []) + pair(hundreds, .hundredsOffByOne)
            out.append(question(item, .hundreds, prompt: "Hundreds: \(ah) take away \(bh) leaves how many?", recap: "Hundreds: \(hundreds)",
                                caption: "Take away the hundreds: \(ah) take away \(bh) leaves \(hundreds).", highlight: .hundreds, answer: hundreds, candidates: candidates))
        }
        out.append(total(item, "Left", caption: "Put the places together: \(item.target) is left."))
        return out
    }
}
