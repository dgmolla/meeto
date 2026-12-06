import SwiftUI

/// The one place for Meadow's motion: every timing, spring and fade lives here, so the app moves in one voice.
/// Moves are springs; a change of state is a short fade. With Reduce Motion on, a move becomes a fade and a
/// repeating loop is switched off by its caller, so nothing slides, bounces or sways.
enum Motion {
    // Timings, in seconds.
    static let fadeDuration = 0.2
    static let pulseDuration = 0.7
    static let blinkClose = 0.08
    static let blinkOpen = 0.1
    static let wingBeat = 0.14
    static let hoverDuration = 1.5
    static let driftDuration = 48.0
    static let swayBase = 2.6
    static let swayRange = 1.6

    /// A short fade for a change of state.
    static let fade = Animation.easeOut(duration: fadeDuration)
    /// A gentle spring for a thing that moves into place, such as the talk-through sheet.
    static let move = Animation.spring(response: 0.4, dampingFraction: 0.85)
    /// A small bounce for a flower that has just grown.
    static let pop = Animation.spring(response: 0.45, dampingFraction: 0.45)

    /// The animation for a move: a spring, or a fade under Reduce Motion.
    static func moving(reduceMotion: Bool) -> Animation { reduceMotion ? fade : move }

    /// How a view slides in from the bottom edge, or fades under Reduce Motion.
    static func slideUp(reduceMotion: Bool) -> AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom) }

    /// A gentle loop that eases back and forth. Callers switch it off under Reduce Motion.
    static func loop(_ duration: Double) -> Animation { .easeInOut(duration: duration).repeatForever(autoreverses: true) }
    static func blink(closing: Bool) -> Animation { .easeInOut(duration: closing ? blinkClose : blinkOpen) }
}
