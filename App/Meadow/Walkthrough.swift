import SwiftUI
import UIKit
import MeadowEngine

/// A gentle pulse for the part of the picture a step points at. Off with Reduce Motion (motion.md: make motion optional).
struct Pulse: ViewModifier {
    var active: Bool
    @State private var grown = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(active && grown ? 1.12 : 1)
            .animation(active ? Motion.loop(Motion.pulseDuration) : .default, value: grown)
            .onAppear { grown = active }
            // The same view stays in place from step to step, so follow the highlight moving on and off it.
            .onChange(of: active) { grown = $0 }
    }
}

/// The last steps of an example that the child answers on their own, with the tiles that stand in for Next.
struct FadedWalk {
    /// The index of the first step the child answers.
    var firstFaded: Int
    var questions: [StepQuestion]
    /// The example's problem and what each of its steps comes to, so a step can show the places already worked out.
    var equation: String
    var recaps: [String]
    /// How many of the child's steps are answered, in order.
    var answered: Int
    /// Sends a tile; returns Bee's line when it slipped.
    var choose: (Int) -> String?
}

/// Plays a walkthrough from its engine timeline. The page keeps time with this clock: each beat starts at its time, shows its picture and asks Speaker
/// to say its clips. The picture moves with the sound off too, because the clock and not a clip's end moves it.
final class WalkPlayer: ObservableObject {
    enum State { case idle, playing, paused, finished }
    let timeline: WalkTimeline
    /// 1 in the app; a UI test's launch argument speeds it up.
    let rate: Double
    @Published private(set) var state = State.idle
    /// The beat last started, or nil before any has.
    @Published private(set) var beat: Int?
    /// True from a play's start until its first beat has started: the lead-in, when the page still shows what came before.
    @Published private(set) var leading = false
    /// How many of the current beat's cues have fired: 0 is the picture as the beat starts.
    @Published private(set) var cue = 0
    /// The steps the last play covered, exclusive end.
    private(set) var through = 0
    private var from = 0
    private var to = 0
    private var work: [DispatchWorkItem] = []

    init(timeline: WalkTimeline, rate: Double) { self.timeline = timeline; self.rate = rate }

    var step: Int { beat.map { timeline.beats[$0].step } ?? 0 }
    var current: WalkBeat? { beat.map { timeline.beats[$0] } }
    /// The blocks' picture now: as the beat started, or as the last cue a moment into it left it. Nil before any beat.
    var picture: WalkPicture? {
        guard let b = current else { return nil }
        return cue > 0 && cue <= b.cues.count ? b.cues[cue - 1].picture : b.picture
    }
    /// The blocks as the play's first beat starts, with no trade or number lit yet: what the page shows during the lead-in.
    var leadPicture: WalkPicture {
        var picture = timeline.beats.indices.contains(from) ? timeline.beats[from].picture : timeline.initial
        picture.group = nil; picture.focusNew = false; picture.trading = nil
        return picture
    }

    /// Plays the beats of these steps, after `lead` seconds. Whatever was playing is cut off.
    func play(steps: Range<Int>, lead: Double = 0) {
        let indices = timeline.beats.indices.filter { steps.contains(timeline.beats[$0].step) }
        through = steps.upperBound
        guard let first = indices.first, let last = indices.last else { cancel(); leading = false; state = .finished; return }
        run(from: first, to: last + 1, lead: lead)
    }

    /// Pauses at once: Bee stops mid-word and the picture holds. Play says that line again from its first word.
    func pause() {
        guard state == .playing else { return }
        cancel(); Speaker.shared.stop(); state = .paused
    }

    /// `lead` is for a pause inside a wrong pick's hold, where Bee says her line again before the step plays.
    func resume(lead: Double = 0) {
        guard state == .paused else { return }
        // A pause before the play's first beat has started leaves the last beat of an earlier play: begin this play again, not that one.
        let resumeAt = beat.flatMap { (from..<to).contains($0) ? $0 : nil } ?? from
        run(from: resumeAt, to: to, lead: lead)
    }

    func toggle() { if state == .playing { pause() } else if state == .paused { resume() } }

    private func run(from first: Int, to end: Int, lead: Double) {
        cancel()
        self.from = first; self.to = end
        state = .playing; leading = true
        let t0 = timeline.beats[first].start
        for i in first..<end {
            let item = DispatchWorkItem { [weak self] in self?.start(i) }
            work.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + (lead + (timeline.beats[i].start - t0)) / rate, execute: item)
        }
        let done = DispatchWorkItem { [weak self] in self?.state = .finished }
        work.append(done)
        DispatchQueue.main.asyncAfter(deadline: .now() + (lead + (timeline.beats[end - 1].end - t0)) / rate, execute: done)
    }

    private func start(_ i: Int) {
        beat = i; leading = false; cue = 0
        let b = timeline.beats[i]
        for (n, c) in b.cues.enumerated() {
            let item = DispatchWorkItem { [weak self] in self?.cue = n + 1 }
            work.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + c.offset / rate, execute: item)
        }
        if b.kind != .silent { Speaker.shared.playBeat(files: b.files, sentence: b.sentence) }
    }

    /// Stops the clock only. Bee is left to finish: a play that follows her slip line must not cut it off, and a beat that starts replaces what she was saying.
    private func cancel() {
        work.forEach { $0.cancel() }; work = []
    }
}

/// Gives the big number the position of the number counted last, so it moves down from its dot when the answer takes its place.
struct HandDownTarget: ViewModifier {
    var space: Namespace.ID
    var active: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if active { content.matchedGeometryEffect(id: "handDown", in: space, properties: .position, anchor: .center) } else { content }
    }
}

/// Plays a worked example on one page: the picture lights, fills, crosses off or moves one part at a time as Bee says it, with the caption and running
/// number under it. Pause holds the picture and Bee; Replay starts again; a step dot replays from that step. The way out (My turn, Try again) appears
/// when it has played, and on a teach example's last steps the child answers on the tiles and the answered step plays.
struct WalkthroughView: View {
    var example: Item
    var steps: [WalkStep]
    var doneTitle: String
    var doneId: String
    var onDone: () -> Void
    var faded: FadedWalk? = nil

    @StateObject private var player: WalkPlayer
    /// Bee's line for a step the child slipped on, by step.
    @State private var lines: [Int: String] = [:]
    /// The step the child just missed, held on screen with its question while Bee says her line; the step plays once she has.
    @State private var slip: (question: StepQuestion, choice: Int, line: String)?
    /// The tile just answered right, green while its note plays.
    @State private var rightPick: Int?
    /// The question just answered right, kept on screen while its tile is green: the example has moved on by then.
    @State private var rightHeld: StepQuestion?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var playFocused: Bool
    /// Joins the number counted last with the answer it becomes.
    @Namespace private var handDown

    init(example: Item, steps: [WalkStep], doneTitle: String, doneId: String, onDone: @escaping () -> Void, faded: FadedWalk? = nil) {
        self.example = example; self.steps = steps; self.doneTitle = doneTitle; self.doneId = doneId; self.onDone = onDone; self.faded = faded
        let rate = LaunchOptions.current.walkRate ?? 1
        _player = StateObject(wrappedValue: WalkPlayer(timeline: WalkTimeline.make(steps: steps), rate: rate))
    }

    /// The steps Bee plays before the child's own: all of them for a watch-only example.
    private var firstFaded: Int { faded?.firstFaded ?? steps.count }
    /// The steps that have played or may: the child's answered ones count as played.
    private var playable: Int { min(steps.count, firstFaded + (faded?.answered ?? 0)) }
    /// What the caption reads now: the line Bee is on, or the numbers she has counted. Before the first beat it shows only a line she is about
    /// to say, never a count.
    private var caption: String {
        if let shown = shownBeat { return shown.caption }
        guard let first = player.timeline.beats.first, first.kind == .line else { return "" }
        return first.caption
    }
    /// The question waiting for the child's tap: the page has played every step before it.
    private var asking: StepQuestion? {
        if let slip, player.leading { return slip.question }
        if let rightHeld { return rightHeld }
        guard let faded, faded.answered < faded.questions.count, player.state == .finished, player.through == firstFaded + faded.answered else { return nil }
        return faded.questions[faded.answered]
    }
    private var shownBeat: WalkBeat? { player.beat == nil ? nil : player.timeline.shown(at: player.beat) }
    private var running: String? { shownBeat?.running }
    /// The answer has taken the place of the last number counted, on this step's beats from there on (so it does not move again).
    private var runningMoves: Bool {
        guard let beat = player.beat, let shown = shownBeat else { return false }
        return player.timeline.beats[...beat].contains { $0.step == shown.step && $0.handedDown }
    }
    private var finishedAll: Bool { player.state == .finished && player.through >= steps.count && asking == nil }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            picture
            if let question = asking {
                yourTurn(question)
            } else {
                VStack(spacing: 6) {
                    if let line = lines[player.step] {
                        Text(line).roundedFont(19, .bold).foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.honey))
                            .accessibilityIdentifier("teachLine")
                    }
                    Text(caption.isEmpty ? " " : caption).roundedFont(24, .heavy).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .animation(nil, value: caption)   // a new line replaces the old at once: crossfading two lines drew them over each other
                        .accessibilityIdentifier("walkCaption")
                    // The big number counts up with Bee at once. When the answer takes the last number counted, that number moves down to it
                    // (with Reduce Motion it fades out of its dot as the answer fades in). No second copy stays over the caption; the moving number passes over it on its way down.
                    Text(running ?? " ").roundedFont(40, .heavy).foregroundColor(Theme.greenEdge)
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .modifier(HandDownTarget(space: handDown, active: runningMoves && !reduceMotion))
                        .id(runningMoves)
                        .transition(reduceMotion ? .opacity : .identity)
                        .accessibilityIdentifier("walkRunning")
                        .accessibilityHidden(running == nil)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 6)
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)
            stepDots
            controls
        }
        // Only the beat where the answer takes the number's place moves anything; every other beat changes at once.
        .animation(shownBeat?.handedDown == true ? (reduceMotion ? Motion.fade : Motion.move) : nil, value: player.beat)
        .onAppear { begin() }
        .onDisappear { player.pause() }
        .onChange(of: scenePhase) { if $0 != .active { player.pause() } }
        // The hold ends when the step's first beat starts; the line stays under that step's caption.
        .onChange(of: player.leading) { if !$0 { slip = nil } }
        .onChange(of: asking?.prompt) { prompt in
            // Bee asks as the page stops on the child's step, the way the old page said it on arrival.
            if let prompt { Speaker.shared.say(FixedLines.nowYou(prompt: prompt)) }
        }
        .accessibilityAction(.magicTap) { toggle() }
    }

    private var picture: some View {
        // Before the first beat starts nothing is counted, crossed off or slid yet; only the first step's highlight and the spots still to fill are known.
        let shown = player.timeline.shown(at: player.beat)
        let b = player.beat == nil ? nil : shown
        let lit = asking?.highlight ?? b?.highlight ?? steps[0].highlight
        var numbers = b?.numbers ?? [:], blocks = b?.blocks
        // Numbers stay on the place they were counted on: the child's own step lights another place, and it shows none of them.
        if case .place(let place) = lit, let counted = b?.numbersPlace, counted != place { numbers = [:]; blocks = nil }
        // Until the play's first beat starts, the blocks are as that beat starts (a wrong pick has moved the answered count on, and a resume restarts the
        // paused beat); while the child is asked their own step they are as the steps before it left them. Otherwise they are the beat's own picture.
        let blocksNow: WalkPicture
        if player.leading { blocksNow = player.leadPicture }
        else if let faded, asking != nil { blocksNow = player.timeline.settled(before: firstFaded + faded.answered) }
        else { blocksNow = player.picture ?? player.timeline.initial }
        let hand = b?.leadSlot.flatMap { reduceMotion ? nil : HandOff(space: handDown, slot: $0) }
        return ProblemPanel(item: example, tapped: [], interactive: false, walk: lit,
                            walkMarked: b?.marked ?? 0..<0, walkCrossed: b?.crossed ?? 0, walkSlide: b?.slide,
                            walkPending: shown?.pendingSlide, walkBlocks: blocks, walkNumbers: numbers, walkHand: hand, walkPicture: blocksNow)
    }

    /// It plays on its own, a moment after the page arrives, except while VoiceOver runs: then Play is the first thing it reads.
    private func begin() {
        if UIAccessibility.isVoiceOverRunning { playFocused = true; return }
        player.play(steps: 0..<firstFaded, lead: WalkPace.steady.start)
    }

    private func toggle() {
        switch player.state {
        case .playing: player.pause()
        case .paused:
            // Paused inside a wrong pick's hold, Bee said half her line: she says it again from its first word, and the step plays after it.
            if let slip, player.leading {
                Speaker.shared.say(slip.line)
                player.resume(lead: WalkTimeline.spokenSeconds(slip.line) + WalkPace.steady.line)
            } else { player.resume() }
        case .idle: player.play(steps: 0..<firstFaded)
        case .finished: replay(from: 0)
        }
    }

    private func replay(from first: Int) { slip = nil; player.play(steps: first..<max(first + 1, playable)) }

    private var controls: some View {
        HStack(spacing: 12) {
            Button { replay(from: 0) } label: {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 20, weight: .heavy)).frame(minWidth: 56, minHeight: 56).contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(fill: Theme.sky, edge: Color(red: 0.31, green: 0.55, blue: 0.72), foreground: Theme.ink))
            .accessibilityLabel("Watch again from the start").accessibilityIdentifier("walkReplay")
            Button { toggle() } label: {
                Image(systemName: player.state == .playing ? "pause.fill" : "play.fill").font(.system(size: 20, weight: .heavy)).frame(minWidth: 56, minHeight: 56).contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink))
            .accessibilityLabel(player.state == .playing ? "Pause" : "Play")
            .accessibilityAddTraits(.startsMediaSession)
            .accessibilityFocused($playFocused)
            .accessibilityIdentifier("walkPause")
            if finishedAll {
                Button(doneTitle) { onDone() }
                    .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier(doneId)
            }
        }
    }

    /// The child's step: Bee says Now you, the question and four tiles. A tile that slips is answered with Bee's line and the step plays.
    private func yourTurn(_ question: StepQuestion) -> some View {
        VStack(spacing: 12) {
            Badge("Your turn").accessibilityIdentifier("teachYourTurn")
            if let faded, !faded.recaps.isEmpty {
                Text(faded.equation).roundedFont(24, .heavy).foregroundColor(Theme.ink.opacity(0.78))
                    .minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("teachEquation")
                let at = firstFaded + faded.answered
                if at > 0 {
                    let done = Array(faded.recaps.prefix(at))
                    Text(done.joined(separator: "  \u{00B7}  ")).roundedFont(15, .bold).foregroundColor(Theme.greenEdge)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Done so far: " + done.joined(separator: ", "))
                        .accessibilityIdentifier("teachRecap")
                }
            }
            if let slip, player.leading {
                Text(slip.line).roundedFont(19, .bold).foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.honey))
                    .accessibilityIdentifier("teachLine")
                    .id(slip.choice)
            }
            HStack(spacing: 12) {
                SpeakDot(text: FixedLines.nowYou(prompt: question.prompt))
                Text(question.prompt).roundedFont(20, .heavy).foregroundColor(Theme.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("teachPrompt")
            }
            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                ForEach(Array(stride(from: 0, to: question.choices.count, by: 2)), id: \.self) { first in
                    GridRow {
                        ForEach(first..<min(first + 2, question.choices.count), id: \.self) { choice in
                            ChoiceTile(value: question.choices[choice], minHeight: 64, state: rightPick == choice ? .right : (slip?.choice == choice && player.leading ? .tryAgain : .normal)) { choose(choice) }
                                .accessibilityIdentifier("teachChoice-\(choice)")
                        }
                    }
                }
            }
            // Not .disabled: that would grey the tiles. Taps during Bee's line are simply ignored.
            .allowsHitTesting(!(slip != nil && player.leading))
        }
    }

    /// A right pick plays that step. A wrong one is answered with Bee's line first, then the step plays after it.
    private func choose(_ choice: Int) {
        guard let faded, rightPick == nil, slip == nil || !player.leading, faded.questions.indices.contains(faded.answered) else { return }
        slip = nil
        let at = firstFaded + faded.answered
        var lead = 0.3
        let question = faded.questions[faded.answered]
        let line = faded.choose(choice)
        if line == nil {
            // The step note plays and the green tile holds before the step does, so the note never runs under Bee.
            lead = SuccessCue.holdSeconds
            rightPick = choice; rightHeld = question
            DispatchQueue.main.asyncAfter(deadline: .now() + lead) { rightPick = nil; rightHeld = nil }
        }
        if let line {
            lines[at] = line
            slip = (question, choice, line)
            Speaker.shared.say(line)
            lead = WalkTimeline.spokenSeconds(line) + WalkPace.steady.line
        }
        player.play(steps: at..<(at + 1), lead: lead)
    }

    /// One dot a step. Tapping one plays from that step to the end of what the child has reached; a step the child has not reached is not a button.
    private var stepDots: some View {
        HStack(spacing: 0) {
            ForEach(0..<steps.count, id: \.self) { i in
                let reached = i < playable
                Button { replay(from: i) } label: {
                    Circle().fill(i == player.step ? Theme.green : Theme.tileEdge).frame(width: i == player.step ? 12 : 9, height: i == player.step ? 12 : 9)
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!reached)
                .accessibilityLabel("Watch step \(i + 1) of \(steps.count)")
                .accessibilityIdentifier("walkStep-\(i)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("walkSteps")
    }
}
