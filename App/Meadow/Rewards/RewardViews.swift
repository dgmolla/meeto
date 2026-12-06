import SwiftUI
import MeadowEngine

/// A sticker earned for finishing. One drawing per catalog id (SF Symbols, so nothing to license).
struct StickerView: View {
    var id: String
    var size: CGFloat = 64
    static let symbols: [String: String] = [
        "sun": "sun.max.fill", "ladybug": "ladybug.fill", "rainbow": "rainbow", "cloud": "cloud.fill", "star": "star.fill", "leaf": "leaf.fill",
        "tortoise": "tortoise.fill", "hare": "hare.fill", "moon": "moon.fill", "drop": "drop.fill", "heart": "heart.fill", "pawprint": "pawprint.fill"]
    var body: some View {
        ZStack {
            Circle().fill(Color.white).frame(width: size, height: size)
                .overlay(Circle().stroke(Theme.butter, style: StrokeStyle(lineWidth: 3, dash: [2, 4])))
                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
            Image(systemName: Self.symbols[id] ?? "star.fill").font(.system(size: size * 0.44)).foregroundColor(Theme.orange)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sticker: \(id)")
    }
}

/// The flower that grows because the day was finished. Stage 0 is a seed, the top stage is in bloom.
struct GrowingFlower: View {
    var stage: Int
    var petal: Color = Color(red: 0.95, green: 0.55, blue: 0.51)
    var body: some View {
        let top = Rewards.flowerStages
        let s = max(0, min(stage, top))
        let stem = CGFloat(36 + s * 10)
        ZStack(alignment: .bottom) {
            Ellipse().fill(Color(red: 0.62, green: 0.45, blue: 0.27)).frame(width: 54, height: 12)
            if s == 0 {
                Circle().stroke(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 2.5, dash: [2, 4])).frame(width: 18, height: 18).offset(y: -8)
            } else {
                RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.25, green: 0.60, blue: 0.32)).frame(width: 5, height: stem).offset(y: -6)
                if s >= 1 {
                    Ellipse().fill(Color(red: 0.43, green: 0.73, blue: 0.39)).frame(width: 20, height: 9).rotationEffect(.degrees(-25)).offset(x: -12, y: -6 - stem * 0.45)
                }
                if s >= 2 {
                    Ellipse().fill(Color(red: 0.43, green: 0.73, blue: 0.39)).frame(width: 20, height: 9).rotationEffect(.degrees(25)).offset(x: 12, y: -6 - stem * 0.65)
                }
                if s == top {
                    ZStack {
                        ForEach(0..<6) { i in
                            Circle().fill(petal).frame(width: 22, height: 22)
                                .offset(x: 15 * CGFloat(cos(Double(i) * .pi / 3)), y: 15 * CGFloat(sin(Double(i) * .pi / 3)))
                        }
                        Circle().fill(Theme.butter).frame(width: 20, height: 20)
                    }.offset(y: -6 - stem - 6)
                } else if s >= 1 {
                    Capsule().fill(Color(red: 0.55, green: 0.82, blue: 0.54)).frame(width: 8 + CGFloat(s) * 3, height: 12 + CGFloat(s) * 3)
                        .offset(y: -6 - stem - 4)
                }
            }
        }
        .frame(width: 90, height: 132, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s == top ? "A flower in bloom" : (s == 0 ? "A seed" : "A flower growing"))
    }
}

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
