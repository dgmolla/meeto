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
    /// The result shown big under the picture, which grows with the count and is set only when Bee says it; nil until then.
    public let running: String?
    /// The last counted number moves down to become `running` on this beat.
    public let handedDown: Bool
    public var end: Double { start + duration }
}

/// When everything in a worked example happens. Each beat starts after the clip before it ends plus the pace's pause, so the
/// pictures can keep time with the sound from one clock; the clips' own lengths come from the manifest.
public struct WalkTimeline: Equatable {
    public let beats: [WalkBeat]
    public let stepCount: Int
    public var duration: Double { beats.last?.end ?? 0 }

    /// The beat whose picture is on screen: the one last started, or the first before any has. Everything the picture shows (what is lit, filled,
    /// crossed off, still to slide) comes from this one beat, never partly from the first.
    public func shown(at beat: Int?) -> WalkBeat? { beats.isEmpty ? nil : beats[min(max(beat ?? 0, 0), beats.count - 1)] }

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
        // The last number counted and where it sits, until it becomes the answer.
        var lastCounted: (slot: Int, number: Int)?
        if let slideStep = steps.firstIndex(where: { if case .slide? = $0.event { return true } else { return false } }), case .slide(let r)? = steps[slideStep].event { pending = r }

        func add(_ kind: WalkBeat.Kind, step: Int, sentence: String, playback: SpokenClips.Playback?, highlight: WalkHighlight, slide: Range<Int>? = nil, blocks: Int? = nil) {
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
            beats.append(WalkBeat(kind: kind, step: step, start: start, duration: duration, sentence: sentence, files: playback?.files ?? [],
                                  highlight: highlight, marked: marked, crossed: crossed, slide: slide, pendingSlide: pending, blocks: blocks,
                                  numbers: numbers, running: running, handedDown: handedDown))
            cursor = start + duration
            handedDown = false
        }

        var previousHighlight: WalkHighlight?
        for (i, step) in steps.enumerated() {
            let before = beats.count
            // The step's own result waits for the beat where Bee says it, and the last number counted moves down to become it.
            // A number just counted stays up while the next step begins, until its answer is set.
            if lastCounted == nil { running = nil }
            if case .place = step.highlight, step.highlight != previousHighlight { numbers = [:] }
            previousHighlight = step.highlight
            func settle() {
                running = step.running
                if let last = lastCounted, running == String(last.number) { numbers[last.slot] = nil; handedDown = true; lastCounted = nil }
            }
            func lines() {
                let sentences = SpeechText.sentences(step.spoken)
                let endsOnLine = step.event == nil && (step.counting == nil || (step.counting?.after ?? 0) < sentences.count)
                if step.counting?.after == 0 { counts() }
                for (j, sentence) in sentences.enumerated() {
                    var slide: Range<Int>?
                    if j == 0, case .slide(let r)? = step.event { slide = r }
                    if endsOnLine && j == sentences.count - 1 { settle() }
                    add(.line, step: i, sentence: sentence, playback: clips.playback(for: sentence), highlight: step.highlight, slide: slide)
                    if step.counting?.after == j + 1 || (j == sentences.count - 1 && (step.counting?.after ?? 0) > j + 1) { counts() }
                }
                if sentences.isEmpty, (step.counting?.after ?? 0) > 0 { counts() }
            }
            func counts() {
                guard let c = step.counting else { return }
                // A count that continues the row or the group before it keeps those numbers; any other starts with none.
                if !((c.style == .trail && c.trailFrom < c.firstSlot) || (c.style == .said && c.firstSlot > 0)) { numbers = [:] }
                for (k, n) in c.numbers.enumerated() {
                    let slot = c.firstSlot + k
                    var highlight = step.highlight
                    switch c.style {
                    case .trail: marked = c.trailFrom..<(slot + 1); highlight = .dots(0..<(slot + 1))
                    case .light: highlight = .dots(0..<(slot + 1))
                    case .said: break
                    }
                    numbers[slot] = n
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
                    if k == max(1, count) { settle() }
                    add(.silent, step: i, sentence: "", playback: nil, highlight: step.highlight)
                }
            } else if case .slide? = step.event {
                // The result is set once the dots have arrived, a beat after the slide starts.
                settle()
                add(.silent, step: i, sentence: "", playback: nil, highlight: step.highlight)
            }
            if beats.count == before { settle(); add(.silent, step: i, sentence: "", playback: nil, highlight: step.highlight) }
        }
        return WalkTimeline(beats: beats, stepCount: steps.count)
    }
}
