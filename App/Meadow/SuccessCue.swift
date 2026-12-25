import SwiftUI
import AVFoundation

/// The short chime that answers a right tap, and the finish tune the Done screen plays. Every right answer plays the same one, first try or not: it is never chosen by speed, count or
/// streak, and nothing about it is counted or shown. A step that is not the last, and the teach step, play a softer note. The files are made by
/// `scripts/sounds/make_sounds.py`.
@MainActor
final class SuccessCue: ObservableObject {
    static let shared = SuccessCue()

    enum Kind: String { case right, step }

    /// `rightChoice` for a right count answer, which has no tile.
    static let countTile = -1

    /// The grown-up Sounds switch on the Family page. On by default; kept on this device.
    static let switchKey = "meadow.soundsOn"
    /// The one place the default lives: the cue and the Family switch both read it, so they cannot disagree.
    static let soundsDefault = true
    static var soundsOn: Bool {
        UserDefaults.standard.object(forKey: switchKey) == nil ? soundsDefault : UserDefaults.standard.bool(forKey: switchKey)
    }

    /// How long the green tile holds before the next card arrives, and the shorter hold under Reduce Motion.
    static let hold = 0.7
    static let reducedHold = 0.5
    static var holdSeconds: Double { LaunchOptions.current.holdSeconds ?? (UIAccessibility.isReduceMotionEnabled ? reducedHold : hold) }
    /// When, inside the hold, the pollen lands and the bud fills.
    static let landAfter = 0.45
    /// The Done screen's finish tune: `pollen-finish.wav` is exactly this long. Bee starts reading the card `readAfterTune` after it ends.
    static let finishSeconds = 3.6
    static let readAfterTune = 0.2

    #if DEBUG
    /// What a UI test reads: how many cues were asked for, how many started audio, and the kind of the last.
    @Published private(set) var played = 0
    @Published private(set) var sounded = 0
    @Published private(set) var last: Kind?
    /// True while a right answer is held on screen, so a UI test waits for the next card instead of tapping the held one.
    @Published private(set) var holding = false
    /// How many times the Done screen asked for its tune, and whether the Sounds switch let it sound.
    @Published private(set) var finishAsked = 0
    @Published private(set) var finishSounded = false
    #endif

    /// Told when a right answer's hold starts and ends.
    func held(_ on: Bool) {
        Speaker.shared.holdsArrivals = on
        #if DEBUG
        holding = on
        #endif
    }

    /// Plays the Done screen's finish tune, which the Sounds switch silences, and says whether the player started. Bee's reading of the card is not
    /// this tune's to hold: the caller waits `finishSeconds` only when the tune is really playing.
    @discardableResult
    func playFinish() -> Bool {
        let started = Self.soundsOn && Speaker.shared.playCue(file: "pollen-finish")
        #if DEBUG
        finishAsked += 1; finishSounded = started
        #endif
        return started
    }

    /// Stops Bee, then plays the cue through Speaker's audio session, so it shares the session Bee's voice uses.
    func play(_ kind: Kind) {
        guard Self.soundsOn else { return }
        #if DEBUG
        let started = Speaker.shared.playCue(file: "pollen-\(kind.rawValue)")
        played += 1; last = kind
        if started { sounded += 1 }
        #else
        Speaker.shared.playCue(file: "pollen-\(kind.rawValue)")
        #endif
    }
}

#if DEBUG
/// One-point markers UI tests read: `cuePlayed` after a cue was asked for (label "right 3": the kind and how many so far), `cueSounded` once
/// the audio player really started, and `cueHeld` while a right answer is held.
struct CueMarker: View {
    @ObservedObject private var cue = SuccessCue.shared
    var body: some View {
        if cue.played > 0, let last = cue.last {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement().accessibilityLabel("\(last.rawValue) \(cue.played)").accessibilityIdentifier("cuePlayed")
        }
        if cue.sounded > 0 {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement().accessibilityLabel("\(cue.sounded)").accessibilityIdentifier("cueSounded")
        }
        if cue.finishAsked > 0 {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement().accessibilityLabel(cue.finishSounded ? "sounding" : "muted").accessibilityIdentifier("finishTune")
        }
        if cue.holding {
            Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityLabel("held").accessibilityIdentifier("cueHeld")
        }
    }
}
#endif

/// Where the pollen flies: the middle of the next bud, in the session screen's own coordinate space. Nil where there is no bud (the check's
/// walkthrough, placement), and the pollen then rises.
private struct PollenTargetKey: EnvironmentKey { static let defaultValue: CGPoint? = nil }
extension EnvironmentValues {
    var pollenTarget: CGPoint? {
        get { self[PollenTargetKey.self] }
        set { self[PollenTargetKey.self] = newValue }
    }
}

/// The session screen's coordinate space, shared by the bud that fills and the tile that sends the pollen.
let pollenSpace = "pollenSpace"

/// Pollen flies from the right tile to the next bud (it rises where there is no bud), a sparkle on the tile. Butter yellow, not the honey of a slip.
/// Under Reduce Motion nothing travels: a soft white glow fades in on the tile instead.
struct PollenBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pollenTarget) private var target
    @State private var go = false
    private let spread: [CGFloat] = [-22, -12, -4, 6, 14, 24]

    var body: some View {
        GeometryReader { geo in
            let here = geo.frame(in: .named(pollenSpace))
            let toX = target.map { $0.x - here.midX } ?? 0
            let toY = target.map { $0.y - here.midY } ?? -150
            ZStack {
                if reduceMotion {
                    RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Color.white.opacity(go ? 0.35 : 0))
                } else {
                    ForEach(spread.indices, id: \.self) { i in
                        Circle().fill(Theme.butter).frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1.5))
                            .offset(x: go ? toX + spread[i] * 0.3 : spread[i], y: go ? toY : 0)
                            .scaleEffect(go ? 0.5 : 1)
                            .opacity(go ? 0 : 1)
                            .animation(.easeIn(duration: SuccessCue.landAfter).delay(Double(i) * 0.02), value: go)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .onAppear {
            if reduceMotion { withAnimation(.easeInOut(duration: SuccessCue.reducedHold)) { go = true } }
            else { DispatchQueue.main.async { go = true } }
        }
    }
}

/// The next bud's frame in the session screen's space, reported by the buds bar. The first reading wins.
struct BudFrameKey: PreferenceKey {
    static var defaultValue: CGRect?
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) { value = value ?? nextValue() }
}

/// The Done screen's own animation for the Pollen trail direction, played once as the flower starts to grow: ten grains of pollen fly from the
/// top of the meadow to the top of the flower. Under Reduce Motion nothing travels: a soft glow fades in on the flower and out again.
struct FinishPollen: View {
    /// The stage the flower reaches today: the grains fly to the top of that plant, however tall it is.
    var stage: Int
    /// The hero draws the flower 1.45 times larger from its bottom edge, which sits 18 pt above the hero's bottom (see `CloseView.hero`).
    static let flowerScale: CGFloat = 1.45
    static let flowerLift: CGFloat = 18
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var go = false
    /// The grains are drawn only once the flower starts to grow, so a row of them does not wait at the top before the move.
    @State private var shown = false
    private let count = 10

    var body: some View {
        GeometryReader { geo in
            let tipAbove = Self.flowerLift + (132 - GrowingFlowerArt.tipY(stage: stage)) * Self.flowerScale
            let target = CGPoint(x: geo.size.width / 2, y: geo.size.height - tipAbove - 4)
            ZStack {
                if reduceMotion {
                    Circle().fill(Theme.butter).frame(width: 110, height: 110).blur(radius: 16).opacity(go ? 0.6 : 0).position(target)
                } else {
                    ForEach(0..<count, id: \.self) { i in
                        Circle().fill(Theme.butter).frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1.5))
                            .scaleEffect(go ? 0.5 : 1)
                            .position(x: go ? target.x : target.x - 108 + CGFloat(i) * 24, y: go ? target.y : 12)
                            .animation(.easeIn(duration: 0.8).delay(Double(i) * 0.06), value: go)
                            // After the move's animation, so the fade has its own timing: the grain stays solid for the whole flight and goes only as it reaches the flower.
                            .opacity(shown && !go ? 1 : 0)
                            .animation(.linear(duration: 0.1).delay(Double(i) * 0.06 + 0.7), value: go)
                    }
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task {
            try? await Task.sleep(nanoseconds: UInt64(Motion.growDelay * 1e9))
            if reduceMotion {
                withAnimation(Motion.fade) { go = true }
                try? await Task.sleep(nanoseconds: 900_000_000)
                withAnimation(Motion.fade) { go = false }
            } else {
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { shown = true }
                try? await Task.sleep(nanoseconds: 50_000_000)
                go = true
            }
        }
    }
}
