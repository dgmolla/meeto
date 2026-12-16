import Foundation

/// The pauses of a walkthrough, in seconds. One pace for every skill (the captain's pick: steady).
public struct WalkPace: Equatable {
    /// Between two counted numbers.
    public let count: Double
    /// Between two lines, or a line and a number.
    public let line: Double
    /// Added when a new step begins.
    public let step: Double
    /// From the page arriving to the first beat, when it plays on its own.
    public let start: Double
    public static let steady = WalkPace(count: 0.35, line: 0.45, step: 0.6, start: 0.6)
}

/// One thing that happens on the page at one moment: Bee says a line or one counted number (or nothing), and the picture changes with it.
public struct WalkBeat: Equatable {
    public enum Kind: Equatable { case line, count, silent }
    public let kind: Kind
    /// The step this beat belongs to, an index into the example's steps.
    public let step: Int
    /// Seconds from the timeline's start.
    public let start: Double
    public let duration: Double
    /// What Bee says, empty for a silent beat.
    public let sentence: String
    /// The clips that say it, in order; empty when none exists (the phone's voice reads the sentence).
    public let files: [String]
    public let highlight: WalkHighlight
    /// Dot slots filled green by counting so far.
    public let marked: Range<Int>
    /// Dots crossed off so far, counted from the last dot.
    public let crossed: Int
    /// Slots sliding into the frame before them as this beat starts.
    public let slide: Range<Int>?
    /// Slots whose dots have not slid yet: the spots are empty until the slide beat.
    public let pendingSlide: Range<Int>?
    /// How many blocks of the lit place Bee has counted so far, or nil when the place is lit whole.
    public let blocks: Int?
    /// The numbers Bee has counted so far, each on the dot slot it landed on (a place's blocks and a group's dots count from their own first
    /// slot), kept until the next count begins. The number that became the answer is no longer here.
    public let numbers: [Int: Int]
    /// The place the `numbers` were counted on, when they are blocks of a place; nil for dots. A picture that lights another place shows none of them.
    public let numbersPlace: WalkPlace?
    /// The big number under the picture: it grows with the count and shows each step's value from its first line, except a result Bee says
    /// later in the step, which is set when she says it.
    public let running: String?
    /// The last counted number moves down to become `running` on this beat.
    public let handedDown: Bool
    /// The slot of the number counted last while it is still in its dot, which is the one that moves down; nil once it has.
    public let leadSlot: Int?
    /// What the caption reads on this beat: the line Bee is saying, or the numbers she has counted so far in this count.
    public let caption: String
    /// The blocks as this beat starts (trades so far, blocks crossed off, the number lit), and the changes a moment into the beat as Bee says its words.
    public let picture: WalkPicture
    public let cues: [WalkCue]
    public var end: Double { start + duration }
}

/// When everything in a worked example happens. Each beat starts after the clip before it ends plus the pace's pause, so the
/// pictures can keep time with the sound from one clock; the clips' own lengths come from the manifest.
public struct WalkTimeline: Equatable {
    public let beats: [WalkBeat]
    public let stepCount: Int
    /// The blocks before any beat: the trades the first step's earlier steps made, none for a whole example.
    public let initial: WalkPicture
    public var duration: Double { beats.last?.end ?? 0 }

    /// The beat whose picture is on screen: the one last started, or the first before any has. Everything the picture shows (what is lit, filled,
    /// crossed off, still to slide) comes from this one beat, never partly from the first.
    public func shown(at beat: Int?) -> WalkBeat? { beats.isEmpty ? nil : beats[min(max(beat ?? 0, 0), beats.count - 1)] }

    /// The blocks' picture as the steps before this one left them: what the page shows before this step's first beat has started.
    public func settled(before step: Int) -> WalkPicture {
        guard let i = beats.lastIndex(where: { $0.step < step }) else { return initial }
        var picture = beats[i].cues.last?.picture ?? beats[i].picture
        picture.group = nil; picture.focusNew = false; picture.trading = nil
        return picture
    }

    public func beats(ofStep step: Int) -> [WalkBeat] { beats.filter { $0.step == step } }
    public func firstBeat(ofStep step: Int) -> Int? { beats.firstIndex { $0.step == step } }

    /// Estimated length of a line the phone's voice would read, when no clip exists.
    static func estimate(_ sentence: String) -> Double { 0.35 + 0.38 * Double(sentence.split(separator: " ").count) }

    /// How long Bee takes to say a line outside the timeline (a slip line before a step plays), its sentences with the pause Speaker leaves between them.
    public static func spokenSeconds(_ text: String, clips: SpokenClips = .bundled) -> Double {
        let parts = SpeechText.sentences(text).map { clips.playback(for: $0)?.seconds ?? estimate($0) }
        return parts.reduce(0, +) + SpokenClips.sentencePause * Double(max(0, parts.count - 1))
    }

    public static func make(steps: [WalkStep], clips: SpokenClips = .bundled, pace: WalkPace = .steady) -> WalkTimeline {
        var beats: [WalkBeat] = []
        var cursor = 0.0
        var marked = 0..<0
        var crossed = 0
        // The dots that slide stay out of their spots until the slide's step.
        var pending: Range<Int>?
        var numbers: [Int: Int] = [:]
        var running: String?
        var handedDown = false
        var numbersPlace: WalkPlace?
        var runNumbers: [Int] = []
        var stepCaption = ""
        // The last number counted and where it sits, until it becomes the answer.
        var lastCounted: (slot: Int, number: Int)?
        if let slideStep = steps.firstIndex(where: { if case .slide? = $0.event { return true } else { return false } }), case .slide(let r)? = steps[slideStep].event { pending = r }

        // The blocks' picture as the beat before ended; a new step starts with every number lit and nothing new singled out.
        var picture = WalkPicture.rest
        picture.trades = (steps.first?.blocks?.prior ?? []).map { WalkTradeProgress(trade: $0, stage: .moved) }
        let initial = picture

        func add(_ kind: WalkBeat.Kind, step: Int, sentence: String, playback: SpokenClips.Playback?, highlight: WalkHighlight, slide: Range<Int>? = nil, blocks: Int? = nil,
                 blockStep: WalkBlockStep? = nil, tradeHere: Bool = false) {
            if slide != nil { pending = nil }
            var gap = 0.0
            if let last = beats.last {
                switch kind {
                case .silent: gap = 0
                case .count: gap = last.kind == .count && last.step == step ? pace.count : pace.line
                case .line: gap = pace.line
                }
                if last.step != step { gap = pace.line + pace.step }
            }
            let start = cursor + gap
            let duration = kind == .silent ? pace.count : (playback?.seconds ?? estimate(sentence))
            let caption: String
            switch kind {
            case .line: caption = sentence
            case .count: caption = runNumbers.map(String.init).joined(separator: ", ")
            case .silent: caption = beats.last.flatMap { $0.step == step ? $0.caption : nil } ?? stepCaption
            }
            let began = picture
            let cues = kind == .line ? blockCues(sentence: sentence, duration: duration, highlight: highlight, step: blockStep, tradeHere: tradeHere, picture: &picture, clips: clips) : []
            beats.append(WalkBeat(kind: kind, step: step, start: start, duration: duration, sentence: sentence, files: playback?.files ?? [],
                                  highlight: highlight, marked: marked, crossed: crossed, slide: slide, pendingSlide: pending, blocks: blocks,
                                  numbers: numbers, numbersPlace: numbersPlace, running: running, handedDown: handedDown, leadSlot: lastCounted?.slot,
                                  caption: caption, picture: began, cues: cues))
            cursor = start + duration
            handedDown = false
        }

        var previousHighlight: WalkHighlight?
        for (i, step) in steps.enumerated() {
            let before = beats.count
            stepCaption = step.caption
            let litNewPlace = step.highlight != previousHighlight
            if case .place = step.highlight, litNewPlace { numbers = [:]; numbersPlace = nil }
            previousHighlight = step.highlight
            picture.group = nil; picture.focusNew = false; picture.trading = step.blocks?.trade
            let sentences = SpeechText.sentences(step.spoken)
            // A result Bee says in this step waits for her words: the last number counted, the ten the slide makes, or the number her closing
            // sentence states. Any other value is up from the step's first beat, and the last number counted moves down to become a result.
            var slides = false
            if case .slide? = step.event { slides = true }
            let counted = step.counting.map { String($0.numbers.upperBound) }
            let waits: Bool = {
                guard let r = step.running else { return false }
                if slides || r == counted || r == lastCounted.map({ String($0.number) }) { return true }
                return sentences.count > 1 && (sentences.last.map { $0.split(whereSeparator: { !$0.isNumber }).contains { $0 == r[...] } } ?? false)
            }()
            func settle() {
                running = step.running
                if let last = lastCounted, running == String(last.number) { numbers[last.slot] = nil; handedDown = true; lastCounted = nil }
            }
            // The big number clears only when a step lights a different place than the one before; a trade step lights the same place and
            // keeps the total Bee is still talking about (the 12 in 'Trade ten ones for a new ten.').
            if waits { if case .place = step.highlight, litNewPlace, lastCounted == nil { running = nil } } else if step.running != nil { settle() }
            func lines() {
                let endsOnLine = step.event == nil && (step.counting == nil || (step.counting?.after ?? 0) < sentences.count)
                if step.counting?.after == 0 { counts() }
                // The trade happens on the sentence that says it (the one that begins "Trade"), or the last one.
                let tradeSentence = sentences.firstIndex { $0.hasPrefix("Trade") } ?? sentences.count - 1
                for (j, sentence) in sentences.enumerated() {
                    var slide: Range<Int>?
                    if j == 0, case .slide(let r)? = step.event { slide = r }
                    if waits && endsOnLine && j == sentences.count - 1 { settle() }
                    add(.line, step: i, sentence: sentence, playback: clips.playback(for: sentence), highlight: step.highlight, slide: slide, blockStep: step.blocks, tradeHere: j == tradeSentence)
                    if step.counting?.after == j + 1 || (j == sentences.count - 1 && (step.counting?.after ?? 0) > j + 1) { counts() }
                }
                if sentences.isEmpty, (step.counting?.after ?? 0) > 0 { counts() }
            }
            func counts() {
                guard let c = step.counting else { return }
                // A count that continues the row or the group before it keeps those numbers; any other starts with none.
                if !((c.style == .trail && c.trailFrom < c.firstSlot) || (c.style == .said && c.firstSlot > 0)) { numbers = [:] }
                if case .place(let p) = step.highlight, c.style == .said { numbersPlace = p } else { numbersPlace = nil }
                runNumbers = []
                for (k, n) in c.numbers.enumerated() {
                    let slot = c.firstSlot + k
                    var highlight = step.highlight
                    switch c.style {
                    case .trail: marked = c.trailFrom..<(slot + 1); highlight = .dots(0..<(slot + 1))
                    case .light: highlight = .dots(0..<(slot + 1))
                    case .said: break
                    }
                    numbers[slot] = n
                    runNumbers.append(n)
                    lastCounted = (slot, n)
                    running = String(n)
                    var blocks: Int?
                    if case .place = step.highlight, c.style == .said { blocks = k + 1 }
                    add(.count, step: i, sentence: String(n), playback: clips.playback(forNumber: n, ending: c.ends && n == c.numbers.upperBound), highlight: highlight, blocks: blocks)
                }
            }
            lines()
            if case .crossOff(let count)? = step.event {
                for k in 1...max(1, count) {
                    crossed = k
                    add(.silent, step: i, sentence: "", playback: nil, highlight: step.highlight)
                }
            } else if case .slide? = step.event {
                // The result is set once the dots have arrived, a beat after the slide starts.
                if waits { settle() }
                add(.silent, step: i, sentence: "", playback: nil, highlight: step.highlight)
            }
            if beats.count == before { if waits { settle() }; add(.silent, step: i, sentence: "", playback: nil, highlight: step.highlight) }
        }
        return WalkTimeline(beats: beats, stepCount: steps.count, initial: initial)
    }

    /// What the blocks do while Bee says this sentence: the trade moves, each number she says lights its own blocks, the new ten is lit as she says it,
    /// and the blocks to take away are crossed off one at a time from "take away" to the number after it. Updates `picture` to how the sentence leaves it.
    private static func blockCues(sentence: String, duration: Double, highlight: WalkHighlight, step: WalkBlockStep?, tradeHere: Bool, picture: inout WalkPicture,
                                  clips: SpokenClips) -> [WalkCue] {
        guard let step else { return [] }
        var cues: [(Double, (inout WalkPicture) -> Void)] = []
        if tradeHere, let trade = step.trade {
            cues.append((duration * 0.35, { $0.trades.append(WalkTradeProgress(trade: trade, stage: .made)) }))
            cues.append((duration * 0.75, { $0.trades[$0.trades.count - 1].stage = .moved }))
        }
        if let times = clips.partTimes(of: sentence, duration: duration) {
            var numberIndex = 0
            for (i, time) in times.enumerated() {
                switch time.part {
                case .number:
                    let focus = numberIndex < step.focus.count ? step.focus[numberIndex] : .all
                    numberIndex += 1
                    if !step.focus.isEmpty { cues.append((time.start, { if case .number(let n) = focus { $0.group = n } else { $0.group = nil }; $0.focusNew = false })) }
                case .words(let text):
                    if !step.focus.isEmpty, text.contains("new ten") || text.contains("new hundred") { cues.append((time.start, { $0.focusNew = true; $0.group = nil })) }
                    // "take away" before a number crosses off from the words to the end of that number; the step's own opening words do not.
                    if step.crossOff > 0, i > 0, text.contains("take away"), case .place(let place) = highlight {
                        let span = (times[min(i + 1, times.count - 1)].end - time.start)
                        for k in 0..<step.crossOff {
                            cues.append((time.start + span * Double(k) / Double(step.crossOff), { $0.crossed[place] = k + 1 }))
                        }
                    }
                }
            }
        } else if step.crossOff > 0, case .place(let place) = highlight {
            cues.append((duration * 0.5, { $0.crossed[place] = step.crossOff }))
        }
        var out: [WalkCue] = []
        for (offset, change) in cues.sorted(by: { $0.0 < $1.0 }) {
            change(&picture)
            out.append(WalkCue(offset: offset, picture: picture))
        }
        return out
    }
}
