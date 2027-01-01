import SwiftUI

/// One shared parental gate. Everything a child must not reach goes through it: adding or removing a kid,
/// and later the parent loop. It asks a question a young child cannot answer by tapping.
/// The parent side lives in this folder so it can be its own module, whichever app shape is chosen.
struct ParentalGate: View {
    var title = "Grown-ups only"
    var onPass: () -> Void
    var onCancel: () -> Void

    @State private var question = GateQuestion.make()
    @State private var tryAgain = false
    @State private var wrongCount = 0
    @State private var lockedUntil: Date?
    /// Placeholders: three wrong answers pause the gate for 15 seconds. Tuned with real families.
    private let maxWrong = 3
    private let lockSeconds: TimeInterval = LaunchOptions.current.gatePauseSeconds ?? 15
    private var locked: Bool { lockedUntil.map { $0 > Date() } ?? false }

    var body: some View {
        // At the largest text sizes the gate is taller than a small phone, so there it scrolls instead of cutting its
        // lines short; wherever it fits it stays the same still screen.
        // Cancel sits in a bar above, like a Settings page's; the bar is also the top margin outside the scroll view, since
        // one that meets the top of the safe area draws what it scrolls under the clock and battery.
        VStack(spacing: 0) {
            HStack {
                Button { onCancel() } label: { Text("Cancel").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .roundedFont(17, .semibold).foregroundColor(Theme.greenEdge)
                    .accessibilityIdentifier("gateCancel")
                Spacer()
            }
            .padding(.horizontal, 18).padding(.top, 4).readableWidth()
            ViewThatFits(in: .vertical) {
                gate
                FadingScrollView { gate }
            }
        }
        .foregroundColor(Theme.ink)
        .background(Theme.cream.ignoresSafeArea())
    }

    private var gate: some View {
        VStack(spacing: 18) {
            Spacer()
            Text(title).roundedFont(28, .heavy).wraps().accessibilityIdentifier("gateTitle")
            Text("Ask a grown-up to answer.").roundedFont(17, .semibold).foregroundColor(Theme.muted).wraps()
            // An equation reads on one line, so a large text size shrinks it to the width instead of wrapping or cutting it.
            Text(question.text).roundedFont(44, .heavy).lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("gateQuestion")
            if locked { Text("Too many tries. Please wait a moment.").roundedFont(15, .semibold).foregroundColor(Theme.muted).wraps().accessibilityIdentifier("gateLocked") }
            else if tryAgain { Text("Not quite. Here is a new one.").roundedFont(15, .semibold).foregroundColor(Theme.muted).wraps() }
            // Not a lazy grid: inside the scroll view a lazy one draws only the tiles in view, so the last row did not exist
            // for VoiceOver or a UI test until scrolled to.
            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                ForEach([0, 2], id: \.self) { first in
                    GridRow { ForEach(first..<min(first + 2, question.choices.count), id: \.self) { choiceButton($0) } }
                }
            }
            Spacer()
        }
        .padding(.horizontal, 24).padding(.bottom, 24)
        .readableWidth()
    }
}

private extension ParentalGate {
    func choiceButton(_ index: Int) -> some View {
        let value = question.choices[index]
        return Button("\(value)") {
            if value == question.answer { onPass() } else {
                wrongCount += 1; question = GateQuestion.make(); tryAgain = true
                if wrongCount >= maxWrong {
                    lockedUntil = Date().addingTimeInterval(lockSeconds)
                    DispatchQueue.main.asyncAfter(deadline: .now() + lockSeconds) { wrongCount = 0; lockedUntil = nil; tryAgain = false }
                }
            }
        }
        .disabled(locked)
        .buttonStyle(FlatTileStyle())
        .roundedFont(32, .heavy)
        .accessibilityLabel("\(value)").accessibilityIdentifier("gateChoice-\(index)")
    }
}

private extension View {
    /// Centered on as many lines as the words need, never cut short (typography.md > Keep text truncation to a minimum).
    func wraps() -> some View { multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
}

/// A multiplication fact (beyond the youngest kids), with distinct choices.
struct GateQuestion: Equatable {
    let text: String
    let answer: Int
    let choices: [Int]

    static func make() -> GateQuestion {
        let a = Int.random(in: 6...9), b = Int.random(in: 6...9)
        let answer = a * b
        var set: Set<Int> = [answer]
        while set.count < 4 { set.insert(answer + Int.random(in: -9...9)) }
        return GateQuestion(text: "\(a) × \(b) = ?", answer: answer, choices: set.filter { $0 > 0 }.shuffled())
    }
}
