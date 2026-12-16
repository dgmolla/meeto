import Foundation

/// A trade between two places of the blocks: ten of the smaller place join into one of the next (a new ten), or one breaks into ten of the smaller.
public struct WalkTrade: Equatable, Codable {
    public enum Direction: String, Equatable, Codable { case join, breakUp }
    public let direction: Direction
    /// The place the ten blocks are in when they join, or the one block's place when it breaks.
    public let from: WalkPlace
    /// The place the new block (or the ten new blocks) end up in.
    public let to: WalkPlace

    public init(direction: Direction, from: WalkPlace, to: WalkPlace) { self.direction = direction; self.from = from; self.to = to }
}

/// What a numbers-in-the-sentence cue lights on a picture of two or more numbers: one number's blocks of the lit place, or all of them.
public enum WalkFocus: Equatable, Codable { case all, number(Int) }

/// What a place-by-place step does to the blocks, beside lighting its place.
public struct WalkBlockStep: Equatable, Codable {
    public let trade: WalkTrade?
    /// What each number Bee says in the step's sentence lights, in the order she says them. A number past the list lights everything.
    public let focus: [WalkFocus]
    /// How many blocks of the lit place are crossed off as Bee says take away.
    public let crossOff: Int
    /// The trades the steps before this one made. A timeline that starts at this step (the step check plays one step of an example) begins with them done.
    public let prior: [WalkTrade]

    public init(trade: WalkTrade? = nil, focus: [WalkFocus] = [], crossOff: Int = 0, prior: [WalkTrade] = []) {
        self.trade = trade; self.focus = focus; self.crossOff = crossOff; self.prior = prior
    }
}

/// How far a trade has got. Before `made` the blocks are as they were.
public enum WalkTradeStage: Int, Equatable {
    /// The blocks are gone from where they were and the new block (or ten blocks) sits in that place.
    case made
    /// The new block (or ten blocks) is in its own place.
    case moved
}

public struct WalkTradeProgress: Equatable {
    public let trade: WalkTrade
    public var stage: WalkTradeStage
}

/// Everything about the blocks that changes while a step plays, apart from which place is lit.
public struct WalkPicture: Equatable {
    /// The number whose blocks are lit, or nil for all of them.
    public var group: Int?
    /// The trade this step makes, lit in both its places from the step's start.
    public var trading: WalkTrade?
    /// Only the block a trade made is lit (Bee says the new ten).
    public var focusNew = false
    /// Blocks crossed off in each place, counted from its last block.
    public var crossed: [WalkPlace: Int] = [:]
    /// The trades so far, in order; the last may still be moving.
    public var trades: [WalkTradeProgress] = []
    public static let rest = WalkPicture()

    public init() {}
}

/// A change to the picture a moment into a beat, with the beat's own sound still playing.
public struct WalkCue: Equatable {
    /// Seconds from the beat's start.
    public let offset: Double
    public let picture: WalkPicture
}

public struct WalkCounts: Equatable {
    public var hundreds: Int, tens: Int, ones: Int
    public init(_ number: Int) { hundreds = number / 100; tens = number / 10 % 10; ones = number % 10 }
    public subscript(place: WalkPlace) -> Int {
        get { switch place { case .hundreds: return hundreds; case .tens: return tens; case .ones: return ones } }
        set { switch place { case .hundreds: hundreds = newValue; case .tens: tens = newValue; case .ones: ones = newValue } }
    }
}

/// The blocks to draw for each number once the trades so far are done.
public struct WalkBlockLayout: Equatable {
    public struct Transit: Equatable {
        /// The kind of block drawn, how many, and the place's area it sits in on the way.
        public let shape: WalkPlace, count: Int, area: WalkPlace
    }
    public var counts: [WalkCounts]
    /// Blocks a finished trade added to the end of the last number's place; they are drawn as new.
    public var fresh: [WalkPlace: Int] = [:]
    public var transit: Transit?
}

public enum WalkBlocks {
    /// The number's blocks, with each trade applied. A join takes its ten blocks from the last number first (the new ten then goes to the last number);
    /// a break takes its one block from the last number that has one.
    public static func layout(numbers: [Int], trades: [WalkTradeProgress]) -> WalkBlockLayout {
        var out = WalkBlockLayout(counts: numbers.map(WalkCounts.init))
        guard !out.counts.isEmpty else { return out }
        let last = out.counts.count - 1
        for progress in trades {
            let t = progress.trade
            let size = t.direction == .join ? 10 : 1
            var need = size
            for i in out.counts.indices.reversed() where need > 0 {
                let take = min(need, out.counts[i][t.from]); out.counts[i][t.from] -= take; need -= take
            }
            switch (t.direction, progress.stage) {
            case (.join, .made): out.transit = .init(shape: t.to, count: 1, area: t.from)
            case (.breakUp, .made): out.transit = .init(shape: t.to, count: 10, area: t.from)
            case (.join, .moved): out.counts[last][t.to] += 1; out.fresh[t.to, default: 0] += 1; out.transit = nil
            case (.breakUp, .moved): out.counts[last][t.to] += 10; out.fresh[t.to, default: 0] += 10; out.transit = nil
            }
        }
        return out
    }
}

extension WalkBlocks {
    /// Every picture the trades pass through, the start, each trade's made and moved stages, without repeats: the card is sized to the largest of them.
    public static func pictures(numbers: [Int], trades: [WalkTrade]) -> [WalkBlockLayout] {
        var out = [layout(numbers: numbers, trades: [])]
        var done: [WalkTradeProgress] = []
        for t in trades {
            for stage in [WalkTradeStage.made, .moved] {
                let next = layout(numbers: numbers, trades: done + [WalkTradeProgress(trade: t, stage: stage)])
                if !out.contains(next) { out.append(next) }
            }
            done.append(WalkTradeProgress(trade: t, stage: .moved))
        }
        return out
    }
}

extension WalkBlockLayout {
    /// The blocks in words, for VoiceOver and the UI tests: each number's blocks after the trades, the blocks a trade made, and what is crossed off.
    public func spoken(crossed: [WalkPlace: Int] = [:]) -> String {
        func noun(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(many)" }
        let showHundreds = counts.contains { $0.hundreds > 0 } || fresh[.hundreds] != nil || transit?.area == .hundreds
        var out = counts.map { c in
            (showHundreds ? [noun(c.hundreds, "hundred", "hundreds")] : []).joined() + (showHundreds ? ", " : "")
                + noun(c.tens, "ten", "tens") + " and " + noun(c.ones, "one", "ones")
        }.joined(separator: ", then ")
        if let t = transit { out += ", with " + (t.count == 1 ? "a new \(t.shape == .hundreds ? "hundred" : "ten")" : "ten new \(t.shape == .tens ? "tens" : "ones")") + " on the way" }
        for place in [WalkPlace.hundreds, .tens, .ones] where (fresh[place] ?? 0) > 0 {
            out += ", \(noun(fresh[place]!, "new " + singular(place), "new " + place.rawValue)) made"
        }
        for place in [WalkPlace.hundreds, .tens, .ones] where (crossed[place] ?? 0) > 0 {
            out += ", \(noun(crossed[place]!, singular(place), place.rawValue)) crossed off"
        }
        return out
    }
    private func singular(_ p: WalkPlace) -> String { String(p.rawValue.dropLast()) }
}
