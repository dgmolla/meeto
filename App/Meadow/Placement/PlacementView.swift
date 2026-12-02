import SwiftUI
import MeadowEngine

/// Drives "let's see where you are". Kid-facing words never say test, exam, score or grade.
/// No hints, no teaching and no feedback: a wrong answer looks exactly like a right one.
final class PlacementModel: ObservableObject {
    enum Phase { case intro, item, done }
    @Published var phase: Phase = .intro
    @Published var item: Item?
    @Published var tappedSlots: Set<Int> = []
    @Published var progress: Double = 0
    private let engine: PlacementEngine
    private(set) var profile: ChildProfile
    var onCompleted: ((ChildProfile) -> Void)?

    let isRecheck: Bool

    init(graph: SkillGraph, profile: ChildProfile, seed: UInt64, isRecheck: Bool = false) throws {
        self.profile = profile
        self.isRecheck = isRecheck
        engine = try PlacementEngine(graph: graph, ageGuess: profile.ageGuess, seed: seed)
    }

    func begin() { item = engine.currentItem; phase = .item }
    func choose(_ index: Int) { submit(.choice(index)) }
    func checkTapped() { submit(.tapped(tappedSlots.count)) }

    private func submit(_ answer: Answer) {
        try? engine.submit(answer)
        tappedSlots = []
        progress = engine.progress
        if engine.isFinished {
            if isRecheck { profile.recheck = engine.result } else { engine.apply(to: &profile) }   // a re-check measures; it never replaces progress
            item = nil; phase = .done
            onCompleted?(profile)
        } else {
            item = engine.currentItem
        }
    }
}

struct PlacementView: View {
    @ObservedObject var model: PlacementModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onFinish: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Theme.sky, Color(red: 0.90, green: 0.95, blue: 0.86), Theme.greenSoft], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            Hills().ignoresSafeArea()
            content.readableWidth()
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // same cap as the other kid screens (see SessionView)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.progress)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .intro: intro
        case .item: itemScreen
        case .done: done
        }
    }

    private var intro: some View {
        VStack(spacing: 20) {
            Spacer()
            DottedSeed().frame(width: 97, height: 128).accessibilityHidden(true)
            Text(model.isRecheck ? "Let's see how far you've come" : "Let's see where you are").roundedFont(32, .heavy).multilineTextAlignment(.center)
                .accessibilityIdentifier("placementTitle")
            SpeakButton(text: "\(model.isRecheck ? "Let's see how far you've come" : "Let's see where you are"). Show me what you know. No hints and no red marks. Some will be easy.")
            Text("Show me what you know.\nNo hints and no red marks. Some will be easy.")
                .roundedFont(18, .bold).multilineTextAlignment(.center)
            Spacer()
            Button("Let's go") { model.begin() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("placementStart")
                .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .foregroundColor(Theme.ink)
    }

    private var itemScreen: some View {
        VStack(spacing: 14) {
            SeedBar(progress: model.progress)
            if let item = model.item {
                ProblemPanel(item: item, tapped: model.tappedSlots, interactive: item.type == .workspaceTap) { slot in
                    if model.tappedSlots.contains(slot) { model.tappedSlots.remove(slot) } else { model.tappedSlots.insert(slot) }
                }
                Text("If one is hard, the next one just changes").roundedFont(15, .bold)
                    .padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(Color.white.opacity(0.85)))
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)
                answerArea(item)
            }
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
        .foregroundColor(Theme.ink)
    }

    @ViewBuilder private func answerArea(_ item: Item) -> some View {
        if item.type == .multipleChoice {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                ForEach(Array(item.choices.enumerated()), id: \.offset) { index, value in
                    ChoiceTile(value: value, state: .normal) { model.choose(index) }   // never a try-again color: no feedback here
                        .accessibilityIdentifier("choice-\(index)")
                }
            }
        } else {
            Button("That's all") { model.checkTapped() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("checkTapped")
        }
    }

    private var done: some View {
        VStack(spacing: 18) {
            Spacer()
            GuideView(size: 100)
            Text(model.isRecheck ? "Look how far you've come!" : "Great start!").roundedFont(36, .heavy).accessibilityIdentifier("placementDoneTitle")
            SpeakButton(text: model.isRecheck ? "Look how far you've come! Thanks for showing me." : "Great start! Your first day is waiting.")
            Text(model.isRecheck ? "Thanks for showing me.\nSee you at the next session." : "Thanks for showing me.\nYour first day is waiting.").roundedFont(18, .bold).multilineTextAlignment(.center)
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text("For your grown-up").roundedFont(13, .bold).foregroundColor(Theme.muted)
                    Text("Short is on purpose. Skills we have not seen yet are not counted as known, and they are checked gently in the first sessions. The full summary is under Grown-ups.")
                        .roundedFont(16, .semibold)
                }
            }
            Spacer()
            Button("See you soon") { onFinish() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("placementDone")
                .padding(.bottom, 24)
        }
        .padding(.horizontal, 20)
        .foregroundColor(Theme.ink)
    }
}

/// The dotted seed that fills in as the kid answers (mockup 07). Not a count and not a clock.
struct SeedBar: View {
    var progress: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white).frame(height: 22)
                Capsule().fill(LinearGradient(colors: [Color(red: 0.56, green: 0.82, blue: 0.49), Theme.green], startPoint: .top, endPoint: .bottom))
                    .frame(width: max(22, geo.size.width * CGFloat(progress)), height: 22)
            }
        }
        .frame(height: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The seed is growing")
        .accessibilityIdentifier("seedBar")
    }
}

struct DottedSeed: View {
    var body: some View {
        ZStack {
            Circle().stroke(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 3, dash: [3, 5])).frame(width: 60, height: 60).offset(y: 20)
            Ellipse().stroke(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 2.5, dash: [2, 4])).frame(width: 20, height: 28).offset(y: 20)
        }
    }
}
