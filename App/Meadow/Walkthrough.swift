import SwiftUI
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

/// Walks through a worked example one step at a time: the picture lights up the part being talked about,
/// one short line says it (and is spoken), and the running result sits under the picture.
/// Tap Next to move on, Back to go back, Replay to hear a step again. The last step offers the way out.
struct WalkthroughView: View {
    var example: Item
    var steps: [WalkStep]
    var doneTitle: String
    var doneId: String
    var onDone: () -> Void
    var faded: FadedWalk? = nil

    @State private var index = 0
    /// Bee's line for a step the child slipped on, by step.
    @State private var lines: [Int: String] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var step: WalkStep { steps[min(index, steps.count - 1)] }
    private var isLast: Bool { index >= steps.count - 1 }
    /// The position among the child's own steps when this step is one of them.
    private func position(_ i: Int) -> Int? { faded.flatMap { i >= $0.firstFaded ? i - $0.firstFaded : nil } }
    /// The question waiting for the child's tap on this step, if any.
    private var asking: StepQuestion? {
        guard let faded, let pos = position(index), pos >= faded.answered, faded.questions.indices.contains(pos) else { return nil }
        return faded.questions[pos]
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            ProblemPanel(item: example, tapped: [], interactive: false, walk: asking?.highlight ?? step.highlight)
            if let question = asking {
                yourTurn(question)
            } else {
                VStack(spacing: 6) {
                    if let line = lines[index] {
                        Text(line).roundedFont(19, .bold).foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.honey))
                            .accessibilityIdentifier("teachLine")
                    }
                    Text(step.caption).roundedFont(24, .heavy).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("walkCaption")
                    Text(step.running ?? " ").roundedFont(40, .heavy).foregroundColor(Theme.greenEdge)
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .accessibilityIdentifier("walkRunning")
                        .accessibilityHidden(step.running == nil)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 6)
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)
            stepDots
            HStack(spacing: 12) {
                Button { index = max(0, index - 1) } label: { Image(systemName: "chevron.left").font(.system(size: 20, weight: .heavy)).frame(width: 56, height: 56) }
                    .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink))
                    .disabled(index == 0).opacity(index == 0 ? 0.4 : 1)
                    .accessibilityLabel("Back one step").accessibilityIdentifier("walkBack")
                // On the child's own step the worked caption states the answer, so replay says what Bee said on arrival.
                Button { speakStep() } label: { Image(systemName: "speaker.wave.2.fill").font(.system(size: 20, weight: .heavy)).frame(width: 56, height: 56) }
                    .buttonStyle(PressableStyle(fill: Theme.sky, edge: Color(red: 0.31, green: 0.55, blue: 0.72), foreground: Theme.ink))
                    .accessibilityLabel("Hear this step again").accessibilityIdentifier("walkReplay")
                if asking != nil {
                    // The child's own step: the tiles above answer it, so there is no Next.
                } else if isLast {
                    Button(doneTitle) { onDone() }
                        .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier(doneId)
                } else {
                    Button("Next") { index += 1 }
                        .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier("walkNext")
                }
            }
        }
        .onAppear { speakStep() }
        .onChange(of: index) { _ in speakStep() }
    }

    private func speakStep() { Speaker.shared.say(asking.map { FixedLines.nowYou(prompt: $0.prompt) } ?? step.spoken) }

    /// The child's step: Bee says Now you, the question and four tiles. A tile that slips is answered with Bee's line and the step shown worked.
    private func yourTurn(_ question: StepQuestion) -> some View {
        VStack(spacing: 12) {
            Badge("Your turn").accessibilityIdentifier("teachYourTurn")
            if let faded, !faded.recaps.isEmpty {
                Text(faded.equation).roundedFont(24, .heavy).foregroundColor(Theme.ink.opacity(0.78))
                    .minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("teachEquation")
                if index > 0 {
                    let done = Array(faded.recaps.prefix(index))
                    Text(done.joined(separator: "  \u{00B7}  ")).roundedFont(15, .bold).foregroundColor(Theme.greenEdge)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Done so far: " + done.joined(separator: ", "))
                        .accessibilityIdentifier("teachRecap")
                }
            }
            HStack(spacing: 12) {
                SpeakDot(text: question.prompt)
                Text(question.prompt).roundedFont(20, .heavy).foregroundColor(Theme.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("teachPrompt")
            }
            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                ForEach(Array(stride(from: 0, to: question.choices.count, by: 2)), id: \.self) { first in
                    GridRow {
                        ForEach(first..<min(first + 2, question.choices.count), id: \.self) { choice in
                            ChoiceTile(value: question.choices[choice], minHeight: 64, state: .normal) { choose(choice) }
                                .accessibilityIdentifier("teachChoice-\(choice)")
                        }
                    }
                }
            }
        }
    }

    private func choose(_ choice: Int) {
        guard let faded else { return }
        let at = index
        if let line = faded.choose(choice) { lines[at] = line; Speaker.shared.say(line) } else { DispatchQueue.main.async { Speaker.shared.say(step.spoken) } }
    }

    private var stepDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<steps.count, id: \.self) { i in
                Circle().fill(i == index ? Theme.green : Theme.tileEdge).frame(width: i == index ? 12 : 9, height: i == index ? 12 : 9)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(index + 1) of \(steps.count)")
        .accessibilityIdentifier("walkSteps")
    }
}
