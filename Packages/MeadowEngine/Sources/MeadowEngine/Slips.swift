import Foundation

/// A named way a child's thinking goes astray. Every wrong choice is built from one, so the tutor can
/// answer what the tap points to. The engine names it; screens only show the line that goes with it.
public enum Slip: String, Codable, CaseIterable {
    /// Adding: the ones made a new ten and the answer left it out.
    case leftOutNewTen
    /// Adding: the tens made a new hundred and the answer left it out.
    case leftOutNewHundred
    /// Adding: the answer has one ten too many.
    case countedExtraTen
    /// Counting the ones, or a small total, one off.
    case countedOneOff
    /// A ten too many or too few where no trade or new ten is involved.
    case tensOffByOne
    /// A hundred too many or too few.
    case hundredsOffByOne
    /// Taking away: in each place the smaller digit comes from the larger, whichever is on top.
    case smallerFromLarger
    /// Taking away: traded a ten for ones but still took the tens as if the ten were there, or the same with a hundred traded for ten tens.
    case keptTheTen
    /// The digits of the answer are the wrong way round.
    case swappedDigits
    /// Took away when the problem adds up, or the other way round.
    case addedInstead
    case subtractedInstead
    /// Stopped after one group instead of putting both together.
    case gaveAnAddend
    /// Gave the amount taken away instead of what is left.
    case gaveTheTakenAway
    /// Made ten and stopped there.
    case stoppedAtTen
    /// Gave the part already filled instead of the part that is missing.
    case gaveThePart
    /// Read a different place of the number.
    case wrongPlace
    /// Added the digits of the number.
    case addedDigits
    /// Picked the other group of the two.
    case pickedOtherGroup
    /// A number close to the answer where the skill has fewer than three real slips.
    case nearMiss
    /// The tap came before the child could have looked. Never a choice: the engine sets it from the tap's timing.
    case tappedBeforeLooking
}

extension Slip {
    /// Where a trade slip happened on a take-away problem, worked out from its digits as `SlipChoices.columnSlips` makes the choices:
    /// smaller-from-larger in the first place whose top digit is smaller than the one under it, kept-the-ten in the place above,
    /// whose trade was not taken off. Nil for every other slip and problem.
    public func place(on item: Item) -> WalkPlace? {
        guard self == .smallerFromLarger || self == .keptTheTen, item.workspace.takeAway else { return nil }
        let operands = item.operands
        guard operands.count >= 2 else { return nil }
        let places: [WalkPlace] = [.ones, .tens, .hundreds]
        var top = operands[0], bottom = operands[1]
        for index in places.indices {
            if top % 10 < bottom % 10 {
                let at = self == .smallerFromLarger ? index : index + 1
                return places.indices.contains(at) ? places[at] : nil
            }
            top /= 10; bottom /= 10
        }
        return nil
    }
}

struct SlipCandidate {
    let value: Int
    let slip: Slip
}

/// Fills an item's three wrong choices from slips, most common first.
enum SlipChoices {
    /// `candidates` are in priority order. A first pass takes one value per slip, so the choices point to different
    /// slips; a second pass takes what is left of them; near misses fill any gap.
    static func wrongChoices(answer: Int, candidates: [SlipCandidate], valid: ClosedRange<Int>, near: ClosedRange<Int>? = nil, rng: inout SeededGenerator) -> [SlipCandidate] {
        var out: [SlipCandidate] = []
        func ok(_ c: SlipCandidate) -> Bool { valid.contains(c.value) && c.value != answer && !out.contains { $0.value == c.value } }
        var slipsTaken = Set<Slip>()
        for c in candidates where out.count < 3 && !slipsTaken.contains(c.slip) && ok(c) { out.append(c); slipsTaken.insert(c.slip) }
        for c in candidates where out.count < 3 && ok(c) { out.append(c) }
        if out.count < 3 {
            let range = near ?? valid
            var around = Array(range).filter { $0 != answer }
            around.shuffle(using: &rng)
            around = around.enumerated().sorted { (abs($0.element - answer), $0.offset) < (abs($1.element - answer), $1.offset) }.map(\.element)
            for v in around where out.count < 3 && valid.contains(v) && !out.contains(where: { $0.value == v }) { out.append(SlipCandidate(value: v, slip: .nearMiss)) }
        }
        return out
    }

    /// The wrong choices and the right one in a shuffled order, with the slip behind each wrong one.
    static func build(answer: Int, wrongs: [SlipCandidate], rng: inout SeededGenerator) -> (choices: [Int], correct: Int, slips: [Slip?]) {
        var all: [(value: Int, slip: Slip?)] = wrongs.map { ($0.value, $0.slip) } + [(answer, nil)]
        all.shuffle(using: &rng)
        return (all.map(\.value), all.firstIndex { $0.slip == nil }!, all.map(\.slip))
    }

    /// answer plus and minus `delta`, in a random order, both for one slip.
    static func pair(_ answer: Int, _ delta: Int, _ slip: Slip, rng: inout SeededGenerator) -> [SlipCandidate] {
        [answer + delta, answer - delta].shuffled(using: &rng).map { SlipCandidate(value: $0, slip: slip) }
    }

    /// The number with its digits in reverse, for 2 or 3 digits.
    static func swapped(_ n: Int) -> Int {
        n >= 100 ? (n % 10) * 100 + (n / 10 % 10) * 10 + n / 100 : (n % 10) * 10 + n / 10
    }

    /// Taking away column by column, the two ways children go astray with a trade.
    /// `smaller`: in each place the smaller digit comes from the larger. `kept`: ten added to a short place, and the next place not reduced.
    static func columnSlips(top: Int, bottom: Int) -> (smaller: Int, kept: Int) {
        var smaller = 0, kept = 0, place = 1, a = top, b = bottom
        while a > 0 || b > 0 {
            let x = a % 10, y = b % 10
            smaller += abs(x - y) * place
            kept += (x < y ? x + 10 - y : x - y) * place
            a /= 10; b /= 10; place *= 10
        }
        return (smaller, kept)
    }
}
