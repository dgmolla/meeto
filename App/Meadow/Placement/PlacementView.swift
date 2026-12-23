import SwiftUI
import MeadowEngine

/// Drives "let's see where you are". Kid-facing words never say test, exam, score or grade.
/// No hints and no teaching. A right answer plays the success chime and holds its green tile; a wrong one looks like any other tap, with no sound.
@MainActor
final class PlacementModel: ObservableObject {
    enum Phase { case intro, item, done }
    @Published var phase: Phase = .intro
    @Published var item: Item?
    @Published var tappedSlots: Set<Int> = []
    @Published var progress: Double = 0
    /// The tile that was right, green while the chime plays and before the next question arrives.
    @Published private(set) var rightChoice: Int?
    private var holding = false
    private let engine: PlacementEngine
    private(set) var profile: ChildProfile
    var onCompleted: ((ChildProfile) -> Void)?

    let isRecheck: Bool

    init(graph: SkillGraph, profile: ChildProfile, seed: UInt64, isRecheck: Bool = false) throws {
        self.profile = profile
        self.isRecheck = isRecheck
        Speaker.shared.forgetArrivals()
        engine = isRecheck ? try PlacementEngine.recheck(of: profile, graph: graph, seed: seed) : try PlacementEngine(graph: graph, ageGuess: profile.ageGuess, seed: seed)
    }

    func begin() { item = engine.currentItem; phase = .item }
    func choose(_ index: Int) { submit(.choice(index), tile: index) }
    func checkTapped() { submit(.tapped(tappedSlots.count), tile: nil) }

    private func submit(_ answer: Answer, tile: Int?) {
        guard !holding else { return }
        Speaker.shared.stop()   // a tap ends what Bee was reading
        guard let right = try? engine.submit(answer) else { return }
        var finished = false
        if engine.isFinished {
            if isRecheck { profile.recheck = engine.result } else { engine.apply(to: &profile) }   // a re-check measures; it never replaces progress
            finished = true
            onCompleted?(profile)
        }
        let show = { [self] in
            tappedSlots = []
            progress = engine.progress
            if finished { item = nil; phase = .done } else { item = engine.currentItem }
        }
        guard right else { show(); return }
        Speaker.shared.stop()
        SuccessCue.shared.play(.right)
        holding = true; rightChoice = tile ?? SuccessCue.countTile; SuccessCue.shared.held(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + SuccessCue.holdSeconds) { [self] in
            holding = false; rightChoice = nil; SuccessCue.shared.held(false)
            show()
        }
    }
}

struct PlacementView: View {
    @ObservedObject var model: PlacementModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The right tile as shown, a main-queue turn after the model's, so it fades in on the tile that is on screen.
    @State private var shownRight: Int?
    var onFinish: () -> Void

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case .item: itemScreen
            case .done: done
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // same cap as the other kid screens (see SessionView)
        .animation(reduceMotion ? nil : Motion.fade, value: model.progress)
        .onChange(of: model.rightChoice) { right in
            guard right != nil else { shownRight = nil; return }
            DispatchQueue.main.async { shownRight = right }
        }
        #if DEBUG
        .overlay(alignment: .topLeading) { CueMarker() }
        #endif
    }

    private var intro: some View {
        let title = FixedLines.placementIntroTitle(recheck: model.isRecheck)
        let line = FixedLines.placementIntroLine
        return StageScreen(title: title, titleID: "placementTitle", line: line, lineID: "placementLine", grounded: true, arrivalKey: "placement-intro") {
            VStack(spacing: -22) {
                DottedSeed().frame(width: 97, height: 128)
                SoilMound()
            }
        } foot: {
            Button("Let's go") { model.begin() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("placementStart")
        }
    }

    /// Paper holds the question; the meadow only frames it. Placement has no hints, so the bee here is a plain note, never a control.
    private var itemScreen: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Theme.cream, Theme.skyLow, Theme.greenSoft], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            Hills().ignoresSafeArea()
            // A screen that does not scroll squeezes its text once it is taller than the phone (the largest text size on an
            // iPhone SE), so it scrolls then; the margin under the clock sits outside the scroll view.
            ViewThatFits(in: .vertical) {
                itemContent
                // Keyed by the item, so each new question opens at its top instead of keeping the last one's scroll position.
                ScrollView { itemContent }.id(model.item?.id).transition(.identity).padding(.top, 12)
            }
            .readableWidth()
        }
    }

    private var itemContent: some View {
        VStack(spacing: 14) {
            SeedBar(progress: model.progress)
            if let item = model.item {
                ProblemPanel(item: item, tapped: model.tappedSlots, interactive: item.type == .workspaceTap, arrivalKey: "placement") { slot in
                    if model.tappedSlots.contains(slot) { model.tappedSlots.remove(slot) } else { model.tappedSlots.insert(slot) }
                }
                HStack(spacing: 8) {
                    GuideView(size: 34, animated: false).accessibilityHidden(true)
                    Text("If one is hard, the next one changes.").roundedFont(14, .bold)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
                answerArea(item)
            }
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
        .foregroundColor(Theme.ink)
    }

    @ViewBuilder private func answerArea(_ item: Item) -> some View {
        if item.type == .multipleChoice {
            // Not a lazy grid: when the screen scrolls (the largest text on a small phone) every tile must still exist.
            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                ForEach(0..<((item.choices.count + 1) / 2), id: \.self) { row in
                    GridRow {
                        ForEach(row * 2..<min(row * 2 + 2, item.choices.count), id: \.self) { index in
                            ChoiceTile(value: item.choices[index], state: shownRight == index ? .right : .normal) { model.choose(index) }   // a wrong tap is never colored
                                .accessibilityIdentifier("choice-\(index)")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            Button("That's all") { model.checkTapped() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .overlay { if shownRight == SuccessCue.countTile { PollenBurst() } }
                .accessibilityIdentifier("checkTapped")
        }
    }

    private var done: some View {
        let title = FixedLines.placementDoneTitle(recheck: model.isRecheck)
        let line = FixedLines.placementDoneLine(recheck: model.isRecheck)
        return StageScreen(title: title, titleID: "placementDoneTitle", titleSize: 34, line: line, lineID: "placementDoneLine", grounded: true, arrivalKey: "placement-done") {
            VStack(spacing: 4) {
                GuideView(size: 100)
                SoilMound(sprouted: true)
            }
        } foot: {
            Button("See you soon") { onFinish() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("placementDone")
        }
    }
}

/// A bar that fills as the kid answers and ends in a dotted seed. Not a count and not a clock: placement is as long as the
/// kid needs, so there are no steps to light.
struct SeedBar: View {
    var progress: Double
    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.tileEdge.opacity(0.35))
                    Capsule().fill(LinearGradient(colors: [Color(red: 0.50, green: 0.81, blue: 0.45), Theme.green], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(14, geo.size.width * CGFloat(progress)))
                }
            }
            .frame(height: 14)
            Circle().stroke(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 2.5, dash: [2, 4]))
                .frame(width: 26, height: 26)
        }
        .padding(.horizontal, 14).frame(minHeight: 44)
        .background(Capsule().fill(Color.white).shadow(color: Theme.sceneShadow, radius: 3, y: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The seed is growing")
        .accessibilityIdentifier("seedBar")
    }
}

/// The dotted seed that waits to be planted on the placement start screen. Not a count and not a clock.
struct DottedSeed: View {
    var body: some View {
        ZStack {
            Circle().stroke(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 3, dash: [3, 5])).frame(width: 60, height: 60).offset(y: 20)
            Ellipse().stroke(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 2.5, dash: [2, 4])).frame(width: 20, height: 28).offset(y: 20)
        }
    }
}
