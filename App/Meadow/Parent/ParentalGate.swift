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

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Text(title).font(.rounded(28, .heavy)).accessibilityIdentifier("gateTitle")
            Text("Ask a grown-up to answer.").font(.rounded(17, .semibold)).foregroundColor(Theme.muted)
            Text(question.text).font(.rounded(44, .heavy)).accessibilityIdentifier("gateQuestion")
            if tryAgain { Text("Not quite. Here is a new one.").font(.rounded(15, .semibold)).foregroundColor(Theme.muted) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(Array(question.choices.enumerated()), id: \.offset) { index, value in
                    Button("\(value)") {
                        if value == question.answer { onPass() } else { question = GateQuestion.make(); tryAgain = true }
                    }
                    .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink))
                    .font(.rounded(32, .heavy))
                    .accessibilityLabel("\(value)").accessibilityIdentifier("gateChoice-\(index)")
                }
            }
            Spacer()
            Button("Cancel") { onCancel() }.font(.rounded(18, .heavy)).foregroundColor(Theme.greenEdge)
                .frame(minHeight: 44).accessibilityIdentifier("gateCancel")
        }
        .padding(.horizontal, 24).padding(.bottom, 24)
        .foregroundColor(Theme.ink)
        .background(Theme.cream.ignoresSafeArea())
    }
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
