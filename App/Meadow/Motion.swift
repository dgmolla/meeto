import SwiftUI

/// The one place for Meadow's motion: timings, springs, fades and the small shared effects live here, so the app
/// moves in one voice. A move is a spring and a change of state is a short fade. Under Reduce Motion a move that
/// travels is replaced by a fade on opacity alone, and a repeating loop is switched off by its caller, so nothing
/// slides, bounces, blurs or sways.
enum Motion {
    // Timings, in seconds.
    static let fadeDuration = 0.2
    static let pulseDuration = 0.7
    static let blinkClose = 0.08
    static let blinkHold = 0.14
    static let blinkGap = 2.5...5.0
    static let wingBeat = 0.14
    static let hoverDuration = 1.5
    static let driftDuration = 48.0
    static let swayBase = 2.6
    static let swayRange = 1.6
    static let blinkOpen = 0.1
    static let popDelay = 0.25
    /// Long enough for the move spring to settle before a repeating loop starts on the view it carries.
    static let arrivalWait = 0.6
    static let hopHeight: CGFloat = 8
    static let hopDuration = 0.18
    static let rollDelay = 0.5
    static let checkDrawDelay = 0.6
    /// The Done screen waits for its card to settle, then the flower grows, then petals fall once.
    static let growDelay = 0.5
    static let petalWait = 0.9
    static let glowDuration = 0.9
    /// One petal falls for `petalFall` plus up to four steps of `petalFallSpread`, each petal starting `petalStagger` after the one before.
    static let petalFall = 2.2
    static let petalFallSpread = 0.2
    static let petalStagger = 0.12

    /// A short fade for a change of state.
    static let fade = Animation.easeOut(duration: fadeDuration)
    /// A gentle spring for a thing that moves into place, such as the talk-through sheet.
    static let move = Animation.spring(response: 0.4, dampingFraction: 0.85)
    /// A small bounce for a flower or bee that has just grown or been tapped.
    static let pop = Animation.spring(response: 0.45, dampingFraction: 0.45)
    /// A quick spring for a button closing under a finger.
    static let press = Animation.spring(response: 0.18, dampingFraction: 0.8)
    /// A slower ease for a mark being drawn.
    static let draw = Animation.easeOut(duration: 0.45)

    /// How a view slides in from the bottom edge, or fades in place under Reduce Motion.
    static func slideUp(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity.animation(fade) : .move(edge: .bottom)
    }

    /// A gentle loop that eases back and forth. Callers switch it off under Reduce Motion.
    static func loop(_ duration: Double) -> Animation { .easeInOut(duration: duration).repeatForever(autoreverses: true) }
    static func blink(closing: Bool) -> Animation { .easeInOut(duration: closing ? blinkClose : blinkOpen) }
}

/// A question arrives with a blur-fade: it comes out of a soft blur and settles. Under Reduce Motion it fades in place.
/// `seen` remembers which question already arrived, so opening the talk-through sheet, which rebuilds the question
/// view, does not play it a second time.
struct BlurFadeIn: ViewModifier {
    var key: String?
    @Binding var seen: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown || reduceMotion ? 0 : 8)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .onAppear {
                guard key != seen else { shown = true; return }
                seen = key
                withAnimation(reduceMotion ? Motion.fade : Motion.move) { shown = true }
            }
    }
}

extension View {
    func blurFadeIn(key: String?, seen: Binding<String?>) -> some View { modifier(BlurFadeIn(key: key, seen: seen)) }
}

/// A speaker whose waves ripple once each time it is tapped. Under Reduce Motion the waves stay still.
struct SpeakerIcon: View {
    var size: CGFloat
    /// How many times it has been tapped; each tap ripples the waves once.
    var taps: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var level = 1.0

    var body: some View {
        Image(systemName: "speaker.wave.3.fill", variableValue: level)
            .font(.system(size: size, weight: .bold))
            .task(id: taps) {
                guard taps > 0, !reduceMotion else { level = 1; return }
                for step in [0.0, 0.4, 0.7, 1.0, 0.4, 0.7, 1.0] {
                    level = step
                    try? await Task.sleep(nanoseconds: 160_000_000)
                }
                level = 1
            }
    }
}

/// A check mark that draws itself, stroke by stroke.
struct CheckShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.12, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.4, y: r.minY + r.height * 0.82))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.9, y: r.minY + r.height * 0.2))
        return p
    }
}
