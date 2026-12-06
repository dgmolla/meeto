import SwiftUI
import MeadowEngine

/// The week on the close screen: finished days are filled, rest days are a soft ring, open days are plain.
struct WeekStrip: View {
    var days: [WeekDay]
    /// On the Done screen, when today newly counted, today's check starts hidden and draws itself after a short wait; elsewhere every check is simply there.
    var drawsToday = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false
    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, d in
                VStack(spacing: 3) {
                    Text(d.initial).roundedFont(12, .heavy).foregroundColor(Theme.muted)
                    ZStack {
                        Circle().fill(d.mark == .finished ? Theme.green : Color.white).frame(width: 26, height: 26)
                        if d.mark == .rest { Circle().stroke(Theme.green, style: StrokeStyle(lineWidth: 2, dash: [2, 3])).frame(width: 24, height: 24) }
                        if d.mark == .finished {
                            CheckShape().trim(from: 0, to: d.isToday && drawsToday && !drawn && !reduceMotion ? 0 : 1)
                                .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                                .frame(width: 12, height: 12)
                        }
                    }
                    .overlay(Circle().stroke(Theme.ink.opacity(d.isToday ? 0.5 : 0), lineWidth: 2).frame(width: 30, height: 30))
                }
            }
        }
        .task(id: drawsToday) {
            guard drawsToday, !reduceMotion else { return }
            try? await Task.sleep(nanoseconds: UInt64(Motion.checkDrawDelay * 1e9))
            withAnimation(Motion.draw) { drawn = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week")
        .accessibilityValue(days.map { "\($0.initial) \($0.mark == .finished ? "done" : ($0.mark == .rest ? "rest day" : "not yet"))" }.joined(separator: ", "))
        .accessibilityIdentifier("weekStrip")
    }
}
