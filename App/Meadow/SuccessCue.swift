import SwiftUI
import AVFoundation

/// The short chime that answers a right tap. Every right answer plays the same one, first try or not: it is never chosen by
/// speed, count or streak, and nothing about it is counted or shown. A step that is not the last, and the teach step, play a
/// softer note. The files are made by `scripts/sounds/make_sounds.py`.
@MainActor
final class SuccessCue: ObservableObject {
    static let shared = SuccessCue()

    enum Kind: String { case right, step }

    /// The grown-up Sounds switch on the Family page. On by default; kept on this device.
    static let switchKey = "meadow.soundsOn"
    static var soundsOn: Bool {
        get { UserDefaults.standard.object(forKey: switchKey) == nil ? true : UserDefaults.standard.bool(forKey: switchKey) }
        set { UserDefaults.standard.set(newValue, forKey: switchKey) }
    }

    /// How long the green tile holds before the next card arrives, and the shorter hold under Reduce Motion.
    static let hold = 0.7
    static let reducedHold = 0.5
    static var holdSeconds: Double { UIAccessibility.isReduceMotionEnabled ? reducedHold : hold }

    #if DEBUG
    /// What a UI test reads: how many cues were asked for, and the kind of the last. Set even when the audio is silenced for a test run.
    @Published private(set) var played = 0
    @Published private(set) var last: Kind?
    /// True while a right answer is held on screen, so a UI test waits for the next card instead of tapping the held one.
    @Published private(set) var holding = false
    #endif

    /// Told when a right answer's hold starts and ends.
    func held(_ on: Bool) {
        #if DEBUG
        holding = on
        #endif
    }

    /// Stops Bee, then plays the cue through Speaker's audio session, so it shares the session Bee's voice uses.
    func play(_ kind: Kind) {
        guard Self.soundsOn else { return }
        #if DEBUG
        played += 1; last = kind
        #endif
        Speaker.shared.playCue(file: "pollen-\(kind.rawValue)")
    }
}

#if DEBUG
/// A one-point marker UI tests read: present only after a cue was asked for, labelled with its kind and how many so far.
struct CueMarker: View {
    @ObservedObject private var cue = SuccessCue.shared
    var body: some View {
        if cue.played > 0, let last = cue.last {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement().accessibilityLabel("\(last.rawValue) \(cue.played)").accessibilityIdentifier("cuePlayed")
        }
        if cue.holding {
            Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityLabel("held").accessibilityIdentifier("cueHeld")
        }
    }
}
#endif

/// White sparkles (honey is only for a slip) on the right tile and a few specks of pollen that fly up toward the day's buds. Under Reduce Motion the specks do not travel:
/// a soft glow fades in and out in place.
struct PollenBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var go = false
    private let specks: [(dx: CGFloat, delay: Double)] = [(-34, 0), (-16, 0.04), (0, 0.08), (14, 0.02), (30, 0.06), (44, 0.1)]

    var body: some View {
        ZStack {
            if reduceMotion {
                RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Color.white.opacity(go ? 0.35 : 0))
            } else {
                ForEach(specks.indices, id: \.self) { i in
                    Circle().fill(Color.white).frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Theme.greenSoft, lineWidth: 2))
                        .offset(x: specks[i].dx * (go ? 1.8 : 0.4), y: go ? -150 - CGFloat(i) * 12 : 0)
                        .scaleEffect(go ? 0.5 : 1)
                        .opacity(go ? 0 : 1)
                        .animation(.easeOut(duration: 0.6).delay(specks[i].delay), value: go)
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .onAppear {
            if reduceMotion { withAnimation(.easeInOut(duration: SuccessCue.reducedHold)) { go = true } }
            else { DispatchQueue.main.async { go = true } }
        }
    }
}
