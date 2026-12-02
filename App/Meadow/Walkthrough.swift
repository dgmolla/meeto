import SwiftUI
import MeadowEngine

/// A gentle pulse for the part of the picture a step points at. Off with Reduce Motion (motion.md: make motion optional).
struct Pulse: ViewModifier {
    var active: Bool
    @State private var grown = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(active && grown ? 1.12 : 1)
            .animation(active ? .easeInOut(duration: 0.7).repeatForever(autoreverses: true) : .default, value: grown)
            .onAppear { grown = active }
            // The same view stays in place from step to step, so follow the highlight moving on and off it.
            .onChange(of: active) { grown = $0 }
    }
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

    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var step: WalkStep { steps[min(index, steps.count - 1)] }
    private var isLast: Bool { index >= steps.count - 1 }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            ProblemPanel(item: example, tapped: [], interactive: false, walk: step.highlight)
            VStack(spacing: 6) {
                Text(step.caption).roundedFont(24, .heavy).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("walkCaption")
                Text(step.running ?? " ").roundedFont(40, .heavy).foregroundColor(Theme.greenEdge)
                    .minimumScaleFactor(0.6).lineLimit(1)
                    .accessibilityIdentifier("walkRunning")
                    .accessibilityHidden(step.running == nil)
            }
            .frame(maxWidth: .infinity).padding(.horizontal, 6)
            Spacer(minLength: 0)
            Spacer(minLength: 0)
            stepDots
            HStack(spacing: 12) {
                Button { index = max(0, index - 1) } label: { Image(systemName: "chevron.left").font(.system(size: 20, weight: .heavy)).frame(width: 56, height: 56) }
                    .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink))
                    .disabled(index == 0).opacity(index == 0 ? 0.4 : 1)
                    .accessibilityLabel("Back one step").accessibilityIdentifier("walkBack")
                Button { Speaker.shared.say(step.spoken) } label: { Image(systemName: "speaker.wave.2.fill").font(.system(size: 20, weight: .heavy)).frame(width: 56, height: 56) }
                    .buttonStyle(PressableStyle(fill: Theme.sky, edge: Color(red: 0.31, green: 0.55, blue: 0.72), foreground: Theme.ink))
                    .accessibilityLabel("Hear this step again").accessibilityIdentifier("walkReplay")
                if isLast {
                    Button(doneTitle) { onDone() }
                        .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier(doneId)
                } else {
                    Button("Next") { index += 1 }
                        .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier("walkNext")
                }
            }
        }
        .onAppear { Speaker.shared.say(step.spoken) }
        .onChange(of: index) { _ in Speaker.shared.say(step.spoken) }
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
