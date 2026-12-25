import SwiftUI
import MeadowEngine

struct SessionView: View {
    @ObservedObject var model: SessionModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onFinish: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            background
            content.readableWidth()
        }
        // The fixed three-zone session layout is capped at the largest non-accessibility text size.
        // This is a judgment call: typography.md asks for layouts that adapt to all sizes, and the parent
        // screens do. The kid screens keep one screen per problem, so they stop at xxxLarge.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(reduceMotion ? nil : Motion.move, value: model.tutorTurn)
        #if DEBUG
        .overlay(alignment: .topLeading) { CueMarker() }
        #endif
    }

    /// The meadow frames the session and plain paper holds the math: sky and hills round the opening and the close,
    /// cream paper with a low strip of grass under every question.
    @ViewBuilder private var background: some View {
        if model.phase == .open || model.phase == .close {
            ZStack {
                LinearGradient(colors: [Theme.skyTop, Theme.skyLow], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                Hills().ignoresSafeArea()
            }
        } else {
            // The strip hangs off the container's bottom, and the container ignores the safe area, so it reaches the screen's edge on a phone with a home indicator.
            Theme.cream
                .overlay(alignment: .bottom) { Hills().frame(height: 56).clipped() }
                .ignoresSafeArea()
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .open: OpenView(model: model)
        case .teach: TeachView(model: model)
        case .warmUp, .practice, .doItAlone: ItemScreen(model: model)
        case .close: CloseView(model: model, onFinish: onFinish)
        }
    }
}

struct OpenView: View {
    @ObservedObject var model: SessionModel

    var body: some View {
        // The scroll fallback keeps Start reachable when the card and the flower do not fit, as at the largest text size on a small phone.
        ViewThatFits(in: .vertical) {
            page
            ScrollView { page }
        }
        // The top margin is outside the scroll view, so what scrolls stops under the clock instead of passing beneath it.
        .padding(.top, 12)
        .foregroundColor(Theme.ink)
    }

    private var page: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)
            ZStack {
                GrowingFlower(stage: model.profile.rewards.flowerStage).scaleEffect(1.35, anchor: .bottom)
                GuideView(size: 64).offset(x: 78, y: -38)
            }
            .frame(height: 190)
            Spacer(minLength: 12)
            VStack(spacing: 14) {
                VStack(spacing: 2) {
                    Text("Today's flower").roundedFont(14, .bold).foregroundColor(Theme.muted)
                    Text(model.skill.kidName).roundedFont(32, .heavy).multilineTextAlignment(.center)
                        .accessibilityLabel("Let's work on \(model.skill.kidName)")
                        .accessibilityIdentifier("openTitle")
                }
                HStack(spacing: 12) {
                    SpeakDot(text: FixedLines.sessionIntro(skill: model.skill.kidName, count: model.totalCount), arrivalKey: "open")
                    Text("\(model.totalCount) problems today.\nWhen you finish them, you're done.")
                        .roundedFont(17, .semibold).multilineTextAlignment(.leading)
                }
                BudsBar(total: model.totalCount, done: 0)
                Button("Start") { model.begin() }
                    .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                    .accessibilityIdentifier("startButton")
            }
            .padding(18).frame(maxWidth: .infinity)
            .paperCard()
            .padding(.horizontal, 12).padding(.bottom, 10)
        }
    }
}

struct TeachView: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        Group {
            if let ex = model.teach {
                // Keyed by example, so each one opens at its first step.
                WalkPage(example: ex.item, steps: ex.steps, doneTitle: model.teachContinues ? "Next one" : "My turn",
                         doneId: model.teachContinues ? "teachNextExample" : "teachDone",
                         bee: beeLine(for: ex),
                         faded: ex.questions.isEmpty ? nil : FadedWalk(firstFaded: ex.firstFaded, questions: ex.questions, equation: ex.item.equation, recaps: ex.recaps, answered: model.teachAnswered) { model.chooseTeachStep($0) }) { model.finishTeachExample() }
                    .id(ex.number)
            }
        }
        .foregroundColor(Theme.ink)
    }

    private func beeLine(for example: TeachExample) -> String {
        switch example.questions.count {
        case 0: return "Watch me do one first."
        case 1: return "Now you finish the last step."
        default: return "Now you finish the last two steps."
        }
    }
}

/// The bee's line over a walkthrough. The page rests as one screen when it fits and scrolls when it does not, as at the
/// largest text size on a small phone. Only the top margin is outside the scroll view, so the page stops under the clock;
/// the side and bottom margins are inside it, because a scroll view clips what it draws (a card's shadow, a button's lower edge) at its own frame.
/// A scroll view with a minimum height, not a fit test, so a longer caption on a later step never swaps the view and loses the step.
struct WalkPage: View {
    var example: Item
    var steps: [WalkStep]
    var doneTitle: String
    var doneId: String
    var bee = "Watch me do one first."
    var faded: FadedWalk? = nil
    var onDone: () -> Void
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {
                    BeeSays(bee)
                    WalkthroughView(example: example, steps: steps, doneTitle: doneTitle, doneId: doneId, onDone: onDone, faded: faded)
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
                .frame(minHeight: geo.size.height)
            }
        }
        .padding(.top, 12)
    }
}

struct ItemScreen: View {
    @ObservedObject var model: SessionModel
    @State private var arrivedItem: String?
    /// The wrong tile as shown, set after the sheet's layout swap has rebuilt the tiles so that the honey fades in
    /// on the rebuilt tile instead of appearing with it. A tile is honey only while the model agrees.
    @State private var honeyChoice: Int?
    /// Counts the bee's hops. Set after a rebuild, so the bee that is on screen is the one that hops.
    @State private var beeHops = 0
    /// The bud that has just filled, so the bar that is rebuilt with each new question can pop it.
    @State private var filledBud: Int?
    /// The right tile as shown, set a main-queue turn after the model's, like `honeyChoice`: a right tap with Bee's sheet open rebuilds the tiles
    /// in the same update, and a tile rebuilt already green would snap instead of fading.
    @State private var shownRight: Int?
    /// True once the pollen has landed in the held answer's bud, so the bud fills with it instead of after the hold.
    @State private var landed = false
    /// The bud the pollen flies to, read before the hold begins and kept until it ends.
    @State private var budFrame: CGRect?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var walkthroughShowing: Bool { model.tutorTurn?.kind == .workedExample && model.phase != .doItAlone }

    /// The tutor's turn and its example while the worked example covers the screen.
    private var workedExample: (turn: TutorTurn, example: Item)? {
        guard let turn = model.tutorTurn, model.phase != .doItAlone, turn.kind == .workedExample, let example = turn.example else { return nil }
        return (turn, example)
    }

    /// The tutor's turn while the talk-through sheet shows.
    private var sheetTurn: TutorTurn? {
        guard let turn = model.tutorTurn, model.phase != .doItAlone, workedExample == nil else { return nil }
        return turn
    }

    var body: some View {
        ZStack {
            // The sheet sits under the problem, not over it: the problem gets only the height the sheet leaves,
            // so neither can be pushed past the status bar or the bottom of a small screen.
            VStack(spacing: 0) {
                problemArea
                    // While the walkthrough covers the screen, VoiceOver must not reach the kid's own problem underneath.
                    .accessibilityHidden(walkthroughShowing)
                if let turn = sheetTurn {
                    TutorSheet(turn: turn, model: model).transition(Motion.slideUp(reduceMotion: reduceMotion))
                        // The sheet keeps its whole height and the problem takes what is left. Left to the stack, the
                        // height was split evenly, and at the largest text size on an iPhone SE that cut off the end
                        // of the question; a layout priority did not change the split.
                        .fixedSize(horizontal: false, vertical: true)
                        // As it slides away the problem is put back in its place, and without this it would cover the sheet.
                        .zIndex(1)
                }
            }
            if let worked = workedExample {
                // The worked example is a walkthrough over a nearby example: it takes the whole screen, then back to the kid's own item.
                ZStack {
                    Theme.cream.ignoresSafeArea()
                    WalkPage(example: worked.example, steps: worked.turn.walkthrough, doneTitle: "Try again", doneId: "tutorReply-0") { model.dismissTutor() }
                }
                .transition(reduceMotion ? .opacity.animation(Motion.fade) : .opacity)
                .accessibilityAddTraits(.isModal)
            }
        }
        .foregroundColor(Theme.ink)
        // On the screen that outlives the sheet's layout swap and each question's rebuild; on the rebuilt views these
        // would start with the new value and never fire.
        .onChange(of: model.lastWrongChoice) { wrong in
            // Set after the turn's rebuild, as the Help tap does: a tile and bee rebuilt in this update start with the
            // new value and would show honey and sit still instead of fading and hopping. Cleared at once so a stale
            // index never makes the next wrong tile start honey.
            guard wrong != nil else { honeyChoice = nil; return }
            DispatchQueue.main.async {
                withAnimation(Motion.fade) { honeyChoice = wrong }
                beeHops += 1
            }
        }
        .onChange(of: model.rightChoice) { right in
            guard right != nil else { shownRight = nil; return }
            DispatchQueue.main.async { shownRight = right }
        }
        .onChange(of: model.landing) { landing in
            guard landing else { landed = false; return }
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.2 : SuccessCue.landAfter)) {
                guard model.landing else { return }
                landed = true; filledBud = model.completed
            }
        }
        // Every finished problem pops its bud, including a do-it-alone miss that no pollen filled, so the bar never shows whether the answer was right.
        .onChange(of: model.completed) { done in if !model.landing { filledBud = done > 0 ? done - 1 : nil } }
        .coordinateSpace(name: pollenSpace)
        .onPreferenceChange(BudFrameKey.self) { frame in if !model.landing { budFrame = frame } }
        .environment(\.pollenTarget, budFrame.map { CGPoint(x: $0.midX, y: $0.midY) })
    }

    /// The top bar, the problem and its answers. While the talk-through sheet shows and they do not fit in the height
    /// it leaves, as on an iPhone SE or a 17 Pro, they scroll. A one-tap problem starts at the top: the title shows
    /// when the sheet opens, its reply chips carry the talk on, and the answers are one scroll away, because the kid
    /// may still answer while the sheet is open. A step rests at its end instead (`restAtTheEnd`).
    /// Without the sheet they rest as one page and scroll only when they do not fit. A fit test there would pick the
    /// scroll at the largest text size on an SE, where the page fits only by shrinking the equation.
    /// Neither version fades in or out: inside the session's animation the two cross-faded, so the problem dimmed
    /// as the sheet opened and showed twice as it closed.
    @ViewBuilder private var problemArea: some View {
        // The top margin is outside any scroll view, so a scrolling problem stops under the clock instead of passing beneath it.
        Group {
            if sheetTurn == nil {
                // A minimum-height scroll view, not a fit test: the page rests as one screen when it fits and scrolls
                // when it does not, so answer tiles keep their full height instead of being squeezed on a small phone.
                // Keyed by the item, so each new question opens at its top instead of keeping the last one's scroll position
                // (a wrong answer keeps the item, and so the position). The identity transition keeps the swap from cross-fading.
                GeometryReader { geo in
                    ScrollView { problem.frame(minHeight: geo.size.height) }
                        .id(model.item?.id)
                        .transition(.identity)
                }
                .transition(.identity)
            } else {
                ViewThatFits(in: .vertical) {
                    problem
                    ScrollViewReader { proxy in
                        // Faded at its top edge: resting at its end on an SE leaves the buds and Help, or the step badge, part-way past it.
                        FadingScrollView { problem.id(Self.pageEnd) }
                            .onAppear { restAtTheEnd(proxy) }
                            // A second slip on the same step keeps this page and changes the line, and with it the sheet's height;
                            // a slip on a one-tap problem with the sheet open can open the steps under it.
                            .onChange(of: model.tutorTurn) { _ in restAtTheEnd(proxy) }
                    }
                }
                .transition(.identity)
            }
        }
        .padding(.top, 12)
    }

    private static let pageEnd = "problemPageEnd"

    /// On a step the sheet holds Bee's line and no reply chips, so the tiles are the child's only way on: the page rests
    /// at its end, with the prompt and every tile above the sheet and the slipped tile in view as it turns honey. Started
    /// at its top, as a one-tap problem is, an iPhone SE left the lower row of tiles under the sheet until the child scrolled.
    /// What no longer fits is the top of the page, which scrolls back. A main-queue turn later, so the page has its height
    /// beside the sheet and moves up with it; a cut under Reduce Motion.
    private func restAtTheEnd(_ proxy: ScrollViewProxy) {
        guard model.step != nil else { return }
        DispatchQueue.main.async {
            withAnimation(reduceMotion ? nil : Motion.move) { proxy.scrollTo(Self.pageEnd, anchor: .bottom) }
        }
    }

    private var problem: some View {
        VStack(spacing: model.step == nil ? 14 : 10) {
            topBar
            if model.phase == .doItAlone { Badge("Show me you can do it") }
            if model.phase == .warmUp { Badge("From yesterday") }
            if let item = model.item, let step = model.step {
                stepBody(item, step)
            } else if let item = model.item {
                ProblemPanel(item: item, tapped: model.tappedSlots, interactive: item.type == .workspaceTap, arrivalKey: "session", reads: model.tutorTurn == nil) { slot in
                    if model.tappedSlots.contains(slot) { model.tappedSlots.remove(slot) } else { model.tappedSlots.insert(slot) }
                }
                .blurFadeIn(key: item.id, seen: $arrivedItem)
                Spacer(minLength: 0)
                answerArea(item)
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 20)
    }

    /// One question of a problem worked a step at a time: the picture lights the place, the steps already done sit in a line,
    /// and the four tiles answer. The same scroll rules as the one-tap page: it rests when it fits and scrolls when it does not.
    @ViewBuilder private func stepBody(_ item: Item, _ step: StepProgress) -> some View {
        Badge("Step \(step.number) of \(step.count)").accessibilityIdentifier("stepCount")
        Text(item.equation).roundedFont(28, .heavy).foregroundColor(Theme.ink.opacity(0.78))
            .minimumScaleFactor(0.6).lineLimit(1)
            .accessibilityIdentifier("equation")
        ProblemPanel(item: item, tapped: [], interactive: false, walk: step.question.highlight)
        if !step.done.isEmpty {
            Text(step.done.joined(separator: "  \u{00B7}  ")).roundedFont(15, .bold).foregroundColor(Theme.greenEdge)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Done so far: " + step.done.joined(separator: ", "))
                .accessibilityIdentifier("stepRecap")
        }
        HStack(spacing: 12) {
            SpeakDot(text: step.question.prompt)
            Text(step.question.prompt).roundedFont(20, .heavy).foregroundColor(Theme.ink)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("stepPrompt")
        }
        .id("step-\(item.id)-\(step.number)")
        Spacer(minLength: 0)
        Grid(horizontalSpacing: 16, verticalSpacing: 16) {
            ForEach(Array(stride(from: 0, to: step.question.choices.count, by: 2)), id: \.self) { first in
                GridRow {
                    ForEach(first..<min(first + 2, step.question.choices.count), id: \.self) { index in
                        ChoiceTile(value: step.question.choices[index], minHeight: 64,
                                   state: tileState(index)) { model.chooseStep(index) }
                            .accessibilityIdentifier("stepChoice-\(index)")
                    }
                }
            }
        }
    }

    private func tileState(_ index: Int) -> ChoiceTile.TileState {
        if shownRight == index { return .right }
        return model.lastWrongChoice == index && honeyChoice == index ? .tryAgain : .normal
    }

    /// Buds for how far along today is, and the bee as Help. The count lives only in the buds' VoiceOver value.
    private var topBar: some View {
        HStack(spacing: 10) {
            BudsBar(total: model.totalCount, done: model.completed + (landed && model.landing ? 1 : 0), justFilled: filledBud)
            if model.hintAvailable {
                BeeHelpButton(identifier: "hintButton", hops: beeHops) {
                    model.askForHint()
                    // The sheet opening rebuilds the bee, so hop the one that is left.
                    DispatchQueue.main.async { beeHops += 1 }
                }
            }
        }
    }

    @ViewBuilder private func answerArea(_ item: Item) -> some View {
        if item.type == .multipleChoice {
            // A plain grid, two answers to a row: inside the scrolling problem a lazy grid left the answers below the sheet
            // out of the accessibility tree until they scrolled in.
            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                ForEach(Array(stride(from: 0, to: item.choices.count, by: 2)), id: \.self) { first in
                    GridRow {
                        ForEach(first..<min(first + 2, item.choices.count), id: \.self) { index in
                            ChoiceTile(value: item.choices[index], state: tileState(index)) { model.choose(index) }
                                .accessibilityIdentifier("choice-\(index)")
                        }
                    }
                }
            }
        } else {
            Button("That's all") { model.checkTapped() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .overlay { if shownRight == SuccessCue.countTile { PollenBurst() } }
                .accessibilityIdentifier("checkTapped")
        }
    }
}

struct Badge: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).roundedFont(14, .heavy).foregroundColor(Theme.greenEdge)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .clayPill()
    }
}

/// The bee says what is happening in one short bubble, as a line of text and never a chat.
struct BeeSays: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(spacing: 10) {
            GuideView(size: 48)
            Text(text).roundedFont(18, .heavy)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .clayPill()
            Spacer(minLength: 0)
        }
    }
}

struct SpeakButton: View {
    var text: String
    @State private var taps = 0
    var body: some View {
        Button { Speaker.shared.say(text); taps += 1 } label: {
            HStack(spacing: 8) {
                SpeakerIcon(size: 16, taps: taps).foregroundColor(Color(red: 0.11, green: 0.37, blue: 0.5))
                    .frame(width: 30, height: 30).background(Circle().fill(Theme.sky))
                Text("Tap to hear it").roundedFont(17, .bold)
            }
            .padding(.vertical, 10).padding(.leading, 12).padding(.trailing, 18)
            .clayPill(fill: .white)
        }
        .accessibilityLabel("Plays aloud").accessibilityIdentifier("speakButton")
        .foregroundColor(Theme.ink)
    }
}

/// The speaker as a round button that sits beside the words it reads. Its 44 pt frame is inside the label, so the whole circle takes the touch.
/// With an `arrivalKey` the card it sits on reads its words aloud about 0.3 s after it opens, while `reads` allows it; the dot then replays them on a tap.
struct SpeakDot: View {
    var text: String
    var arrivalKey: String? = nil
    var reads = true
    @State private var taps = 0
    @State private var ringing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Button { Speaker.shared.say(text); taps += 1 } label: {
            SpeakerIcon(size: 18, taps: taps).foregroundColor(Color(red: 0.11, green: 0.37, blue: 0.5))
                .frame(minWidth: 44, minHeight: 44)
                .background(Circle().fill(Theme.sky.opacity(0.7)))
                // A soft ring while Bee reads on her own; it fades in, or just appears under Reduce Motion.
                .overlay(Circle().stroke(Color(red: 0.11, green: 0.37, blue: 0.5).opacity(0.55), lineWidth: 3).opacity(ringing ? 1 : 0)
                    .animation(reduceMotion ? nil : Motion.fade, value: ringing))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Plays aloud").accessibilityIdentifier("speakButton")
        .modifier(ReadsOnArrival(text: text, key: arrivalKey, reads: reads))
        .onReceive(NotificationCenter.default.publisher(for: Speaker.stateDidChange)) { _ in
            ringing = Speaker.shared.isSpeaking && Speaker.shared.readsOnItsOwn
        }
    }
}

/// Reads a card's line about 0.3 s after the card opens, so Bee starts once the card has settled. The wait restarts
/// when the card changes (its key), and a card that closed before it ended reads nothing.
struct ReadsOnArrival: ViewModifier {
    var text: String
    var key: String?
    var reads = true
    static var settle: Double { LaunchOptions.current.settleSeconds ?? 0.3 }
    func body(content: Content) -> some View {
        content.task(id: key) {
            guard let key else { return }
            try? await Task.sleep(nanoseconds: UInt64(Self.settle * 1e9))
            guard !Task.isCancelled, reads else { return }
            Speaker.shared.readOnArrival(key: key, text: text)
        }
    }
}

struct ChoiceTile: View {
    /// `right` is the tile just answered right: green with a burst of pollen while the cue plays. A wrong tile is honey, never red.
    enum TileState { case normal, tryAgain, right }
    var value: Int
    var minHeight: CGFloat = 92
    var state: TileState
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("\(value)").roundedFont(42, .heavy)
                .frame(maxWidth: .infinity, minHeight: minHeight)
        }
        .buttonStyle(PressableStyle(fill: fill, edge: edge, foreground: state == .right ? .white : Theme.ink))
        // The tile warms to honey, or turns green, instead of snapping to it.
        .animation(Motion.fade, value: state)
        .overlay { if state == .right { PollenBurst() } }
        .accessibilityLabel("\(value)")
    }
    private var fill: Color { state == .tryAgain ? Theme.honey : (state == .right ? Theme.green : .white) }
    private var edge: Color { state == .tryAgain ? Theme.honeyEdge : (state == .right ? Theme.greenEdge : Theme.tileEdge) }
}

extension Item {
    var kindIsCompare: Bool { kind == "compareMore" || kind == "compareLess" }
}

/// Gives a view an accessibility identifier only when `on`, so a view that is not named keeps the identifiers of what it holds.
struct NamedWhen: ViewModifier {
    var id: String
    var on: Bool
    @ViewBuilder func body(content: Content) -> some View { if on { content.accessibilityIdentifier(id) } else { content } }
}

struct ProblemPanel: View {
    var item: Item
    var tapped: Set<Int>
    var interactive: Bool
    var revealAnswer = false
    /// Set only inside a walkthrough: which part of the picture the current step points at.
    /// A walkthrough shows the picture alone; the walkthrough view carries the words.
    var walk: WalkHighlight? = nil
    /// Walkthrough only: the dot slots Bee has counted so far (they fill green), the dots crossed off so far (from the last dot), and the slots
    /// sliding into the frame before them as this beat starts.
    var walkMarked: Range<Int> = 0..<0
    var walkCrossed = 0
    var walkSlide: Range<Int>? = nil
    /// Slots whose dots have not slid yet: they show as empty spots until the slide beat.
    var walkPending: Range<Int>? = nil
    /// How many blocks of the lit place Bee has counted so far.
    var walkBlocks: Int? = nil
    /// The numbers Bee has counted so far, each on the dot slot (or the block of the lit place) it landed on.
    var walkNumbers: [Int: Int] = [:]
    /// The number counted last, which moves down to the big number when the answer takes its place; nil under Reduce Motion, where it fades instead.
    var walkHand: HandOff? = nil
    /// The blocks as the walkthrough has traded, lit and crossed them so far.
    var walkPicture: WalkPicture? = nil
    /// Set where the card reads its question when it opens (practice and placement, never a walkthrough); `reads` holds it back while a sheet is open.
    var arrivalKey: String? = nil
    var reads = true
    var onTap: (Int) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            if walk == nil {
                // The question is the most visible thing on the panel, with the speaker beside it where a kid looks first.
                HStack(spacing: 12) {
                    SpeakDot(text: item.spokenLine, arrivalKey: arrivalKey.map { "\($0)-\(item.id)" }, reads: reads)
                    Text(item.prompt).roundedFont(26, .heavy).foregroundColor(Theme.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("prompt")
                }
            }
            // Picture items are one VoiceOver element describing the whole picture; tap items keep their slots.
            workspaceView
                .accessibilityElement(children: item.type == .workspaceTap ? .contain : .ignore)
                .accessibilityLabel(item.type == .workspaceTap ? "" : pictureDescription)
                .accessibilityValue(walkBlocksValue)
                .modifier(NamedWhen(id: "walkBlocks", on: walk != nil && !item.workspace.blocks.isEmpty))
            if walk == nil {
                // The numbers support the question. A tap item shows how far along the count is.
                Text(isTap ? "\(tapped.count) of \(item.target)" : (revealAnswer ? item.equation.replacingOccurrences(of: "?", with: String(item.target)) : item.equation))
                    .roundedFont(40, .heavy).foregroundColor(Theme.ink.opacity(0.78)).minimumScaleFactor(0.6).lineLimit(1)
                    .accessibilityIdentifier("equation")
            }
        }
        .padding(16).frame(maxWidth: .infinity)
        .paperCard()
    }

    /// In a walkthrough, the blocks as they stand after the trades and the crossing off, for VoiceOver (and so for the UI tests). Empty elsewhere: the
    /// question's picture must not say what the answer is.
    private var walkBlocksValue: String {
        guard walk != nil, !item.workspace.blocks.isEmpty, !Self.placeValueKinds.contains(item.kind) else { return "" }
        return WalkBlocks.layout(numbers: item.workspace.blocks, trades: walkPicture?.trades ?? []).spoken(crossed: walkPicture?.crossed ?? [:])
    }

    /// The skills whose walkthrough counts the blocks aloud, ones included.
    private static let placeValueKinds: Set<String> = ["tensDigit", "onesDigit", "hundredsDigit", "tens3Digit", "ones3Digit"]

    /// One description of the dots for VoiceOver, instead of twenty separate elements.
    private var pictureDescription: String {
        let b = item.workspace.blocks
        if !b.isEmpty {
            // Asking for a place: VoiceOver must not read the answer aloud.
            if Self.placeValueKinds.contains(item.kind) { return "A number shown as big flats, tall sticks and little dots" }
            func words(_ n: Int) -> String { n >= 100 ? "\(n / 100) hundreds, \(n / 10 % 10) tens and \(n % 10) ones" : "\(n / 10) tens and \(n % 10) ones" }
            if item.workspace.takeAway, let first = b.first { return "Start with " + words(first) }
            return b.map(words).joined(separator: ", then ")
        }
        let g = item.workspace.groups
        if !g.isEmpty { return g.map(String.init).joined(separator: " and ") + " dots" + (item.workspace.takeAway ? ", the last group taken away" : "") }
        return "\(item.workspace.filled) filled and \(item.workspace.total - item.workspace.filled) empty spots"
    }

    @ViewBuilder private var workspaceView: some View {
        if !item.workspace.blocks.isEmpty {
            // Place-value blocks: a big flat is a hundred, a tall stick is a ten, a little dot is a one.
            // Three-digit numbers are stacked so two of them fit a phone width.
            let blocks = item.workspace.blocks
            let stacked = blocks.contains { $0 >= 100 }
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 14))
            let traded = WalkBlocks.layout(numbers: blocks, trades: walkPicture?.trades ?? [])
            // Every picture the example's trades pass through: each place keeps the room of its biggest, so a trade moves only the blocks it trades.
            let passing = walkPicture == nil ? [] : WalkBlocks.pictures(numbers: blocks, trades: WorkedExample.steps(for: item).compactMap(\.blocks?.trade))
            let lit: WalkPlace? = { if case .place(let p)? = walk { return p } else { return nil } }()
            // A trade lights both places it moves blocks between; the new ten, as Bee says it, lights the place it sits in.
            let tradePlaces = walkPicture?.trading.map { [$0.from, $0.to] } ?? (walkPicture?.focusNew == true ? walkPicture?.trades.last.map { [$0.trade.to] } ?? [] : [])
            layout {
                ForEach(Array(blocks.enumerated()), id: \.offset) { index, n in
                    let last = index == blocks.count - 1
                    PlaceValueBlocks(number: n, highlight: lit, counted: walkBlocks, numbers: walkNumbers, hand: walkHand,
                                     bigOnes: walk != nil && Self.placeValueKinds.contains(item.kind), alsoLit: tradePlaces,
                                     counts: traded.counts[index], fresh: last ? traded.fresh : [:], transit: last ? traded.transit : nil,
                                     passing: passing.map { BlockPicture(counts: $0.counts[index], transit: last ? $0.transit : nil) },
                                     crossed: walkPicture?.crossed ?? [:], dimmed: walkPicture?.group.map { $0 != index } ?? (walkPicture?.focusNew == true && !last),
                                     newOnly: last && walkPicture?.focusNew == true)
                }
            }
            .animation(reduceMotion ? Motion.fade : Motion.move, value: traded)
        } else if item.kindIsCompare {
            // Two groups, each in its own ten frame, side by side so the kid can compare them.
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(item.workspace.groups.enumerated()), id: \.offset) { index, count in
                    TenFrames(total: count, cell: CGSize(width: 22, height: 26), spacing: 2) { slot in
                        DotView(kind: index == 0 ? .filled : .blue, size: 18)
                            .overlay { numeral(walkNumbers[(index == 0 ? 0 : item.workspace.groups[0]) + slot], slot: (index == 0 ? 0 : item.workspace.groups[0]) + slot, size: 12) }
                    }
                    .padding(4)
                    .opacity(litGroup(index) ? 1 : 0.3)
                    .modifier(Pulse(active: pointsAtGroup(index) && !reduceMotion))
                    .accessibilityLabel("Group \(index + 1)")
                }
            }
        } else {
            // Dots in rows of five and frames of ten. Tap items keep 44 pt hit regions: five across is 236 pt.
            TenFrames(total: item.workspace.total, cell: CGSize(width: 44, height: 44)) { slot in slotView(slot) }
        }
    }

    private var isTap: Bool { item.type == .workspaceTap }

    /// Where a sliding dot starts, relative to the spot it fills: the next free cell of the frame after the dots already there, so before the
    /// slide all of the second group is drawn.
    private func slideOrigin(_ slot: Int) -> CGSize {
        guard let range = walkPending ?? walkSlide, range.contains(slot) else { return .zero }
        let cell = CGSize(width: 44, height: 44)
        let from = TenFrames<EmptyView>.origin(ofSlot: item.workspace.total + (slot - range.lowerBound), cell: cell)
        let to = TenFrames<EmptyView>.origin(ofSlot: slot, cell: cell)
        return CGSize(width: from.x - to.x, height: from.y - to.y)
    }

    private func slotView(_ slot: Int) -> some View {
        let waiting = walkPending?.contains(slot) == true
        let origin = slideOrigin(slot)
        return ZStack {
            // Only the end-place dot slides or fades in, so the waiting dot beside it can fade out on its own.
            DotView(kind: waiting ? .empty : kind(slot), size: 36)
                .overlay { numeral(walkNumbers[slot], slot: slot, size: 18) }
                .modifier(SlideIn(active: walkSlide?.contains(slot) ?? false, from: origin, reduceMotion: reduceMotion))
            // Before the slide the dot waits in the second frame, drawn here at that offset so it can move into the empty spot.
            if waiting { DotView(kind: kind(slot), size: 36).offset(origin).transition(.opacity) }
        }
            // With Reduce Motion the waiting dot fades out as the dot at its end place fades in, with no travel.
            .animation(reduceMotion ? Motion.fade : nil, value: waiting)
            .frame(width: 44, height: 44)   // buttons.md > a hit region of at least 44x44 pt
            .contentShape(Rectangle())
            .onTapGesture { if interactive { onTap(slot) } }
            .accessibilityIdentifier("slot-\(slot)")
            .accessibilityLabel(kind(slot) == .empty ? "Empty spot" : "Filled")
            .accessibilityHidden(!isTap)   // non-tap pictures are described once
            .opacity(litSlot(slot) ? 1 : 0.28)
            .modifier(Pulse(active: pointsAtDots && litSlot(slot) && !reduceMotion))
    }

    /// The number Bee said as this dot filled, kept on it.
    @ViewBuilder private func numeral(_ n: Int?, slot: Int, size: CGFloat) -> some View {
        if let n {
            // Fades out beside the answer that takes its place: the answer's matched position starts from this number, and a view removed with no
            // transition is gone before the match can read where it was.
            Text(String(n)).roundedFont(size, .heavy).foregroundColor(Theme.ink).minimumScaleFactor(0.6).lineLimit(1)
                .padding(.horizontal, 2).accessibilityHidden(true)
                .handsDown(walkHand, slot: slot)
                .transition(.opacity)
        }
    }

    // MARK: Walkthrough highlighting

    private var pointsAtDots: Bool {
        switch walk { case .dots?, .group?, .takenAway?: return true; default: return false }
    }

    private func pointsAtGroup(_ g: Int) -> Bool { if case .group(let w)? = walk { return w == g } else { return false } }

    private func litGroup(_ g: Int) -> Bool {
        switch walk { case .group(let w)?: return w == g; default: return true }
    }

    private func litSlot(_ slot: Int) -> Bool {
        guard let walk else { return true }
        let first = item.workspace.groups.first ?? 0
        switch walk {
        case .none, .allGroups, .place: return true
        case .dots(let r): return r.contains(slot)
        case .group(let g): return g == 0 ? slot < first : slot >= first
        case .takenAway(let n): return slot >= item.workspace.total - n
        }
    }


    private func kind(_ slot: Int) -> DotView.Kind {
        if walk != nil {
            if walkMarked.contains(slot) { return .tapped }
            // A take-away picture in a walkthrough starts with every dot solid; the dots taken away are crossed off from the last one, one at a time.
            if item.workspace.takeAway, item.workspace.blocks.isEmpty { return slot < item.workspace.total - walkCrossed ? .filled : .away }
        }
        if let groups = Optional(item.workspace.groups), !groups.isEmpty {
            let firstGroup = slot < groups[0]
            if firstGroup { return .filled }
            if item.workspace.takeAway {
                // In a walkthrough the dots to take away start solid and are crossed out when the step says so.
                if case .dots(let r)? = walk, r.contains(slot) { return .filled }
                return .away
            }
            return item.kindIsCompare ? .blue : .tapped
        }
        if item.type == .workspaceTap {
            // A walkthrough fills a dot only as Bee counts it (`walkMarked` above); a highlight only lights it.
            if walk != nil { return .empty }
            return tapped.contains(slot) ? .tapped : .empty
        }
        if slot < item.workspace.filled { return .filled }
        if tapped.contains(slot) || (revealAnswer && slot < item.workspace.filled + item.target) { return .tapped }
        return .empty
    }
}

struct TutorBubble: View {
    var text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            GuideView(size: 52)
            Text(text).roundedFont(20, .semibold)
            Spacer(minLength: 0)
        }
        .padding(12)
        .claySurface(RoundedRectangle(cornerRadius: 24, style: .continuous), fill: .white, shade: Theme.soilDark, lift: 0.8)
    }
}

/// The talk-through: a bottom sheet in the hint zone, one question at a time, never a chat screen.
struct TutorSheet: View {
    var turn: TutorTurn
    @ObservedObject var model: SessionModel
    var body: some View {
        VStack(spacing: 12) {
            Capsule().fill(Theme.tileEdge).frame(width: 44, height: 5)
            HStack(alignment: .top, spacing: 10) {
                GuideView(size: 52)
                Text(turn.text).roundedFont(21, .bold).accessibilityIdentifier("tutorText")
                Spacer(minLength: 0)
            }
            HStack {
                Label("plays aloud automatically", systemImage: "speaker.wave.2.fill").roundedFont(13, .semibold).foregroundColor(Theme.muted)
                Spacer()
                Button { model.replay() } label: { Text("Replay").frame(minWidth: 64, minHeight: 44).contentShape(Rectangle()) }
                    .roundedFont(15, .heavy).foregroundColor(Theme.greenEdge)
                    .accessibilityIdentifier("tutorReplay")
            }
            HStack(spacing: 10) {
                ForEach(Array(turn.chips.enumerated()), id: \.offset) { index, chip in
                    Button(chip) { turn.kind == .workedExample ? model.dismissTutor() : model.askForHint() }
                        .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink))
                        .roundedFont(18, .heavy)
                        .accessibilityIdentifier("tutorReply-\(index)")
                }
            }
        }
        .padding(18).padding(.bottom, 10)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Theme.paper).ignoresSafeArea(edges: .bottom))
        .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: -6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tutorSheet")
        .onAppear { UIAccessibility.post(notification: .layoutChanged, argument: nil) }   // VoiceOver reads the new question
    }
}

struct CloseView: View {
    @ObservedObject var model: SessionModel
    var onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set once the page has settled, which rolls the streak up by one.
    @State private var settled = false
    /// The flower stage on show: yesterday's until the card has settled, then today's, so the flower visibly grows.
    @State private var shownStage: Int?
    @State private var glowing = false

    var body: some View {
        // The card rests at the bottom when everything fits and the page scrolls when it does not, so the button is always reachable.
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    if let s = model.summary {
                        Spacer(minLength: 12)
                        hero(s)
                        Spacer(minLength: 12)
                    } else {
                        Spacer(minLength: 12)
                    }
                    card
                        .padding(.horizontal, 12).padding(.bottom, 10)
                }
                .frame(minHeight: geo.size.height)
            }
        }
        .padding(.top, 12)   // outside the scroll view, so the page stops under the clock
        // After the padding, so the petal layer's top edge meets the safe area and ignoresSafeArea can stretch it to the screen's top edge: the petals start beyond it, never on the clock.
        .background(PetalPass().ignoresSafeArea())
        .foregroundColor(Theme.ink)
        .task {
            try? await Task.sleep(nanoseconds: UInt64(Motion.rollDelay * 1e9))
            settled = true
        }
        .task {
            guard let s = model.summary else { return }
            guard s.earned.flowerGrewToday, !reduceMotion else { shownStage = s.earned.flowerStage; glowing = true; return }
            shownStage = max(0, s.earned.flowerStage - 1)
            withAnimation(.easeOut(duration: Motion.glowDuration)) { glowing = true }
            try? await Task.sleep(nanoseconds: UInt64(Motion.growDelay * 1e9))
            withAnimation(Motion.pop) { shownStage = s.earned.flowerStage }
        }
        .task { await tuneThenRead() }
    }

    /// The finish tune starts as the flower starts to grow; Bee reads the card 0.2 s after it ends. Where no tune plays (the Sounds switch is off, or the
    /// player would not start) there is nothing to wait for, so she reads 0.2 s after the flower starts to grow. VoiceOver reads the screen itself, and `readOnArrival` leaves it to it.
    private func tuneThenRead() async {
        guard let s = model.summary else { return }
        try? await Task.sleep(nanoseconds: UInt64(Motion.growDelay * 1e9))
        guard !Task.isCancelled else { return }
        let started = SuccessCue.shared.playFinish()
        let wait = (started ? SuccessCue.finishSeconds : 0) + SuccessCue.readAfterTune
        try? await Task.sleep(nanoseconds: UInt64(wait * 1e9))
        guard !Task.isCancelled else { return }
        Speaker.shared.readOnArrival(key: "done", text: FixedLines.doneText(
            justBloomed: s.earned.flowerJustBloomed, grewToday: s.earned.flowerGrewToday, streak: s.streak, sticker: true))
    }

    /// The kid's other passed skills, the same flowers the home meadow shows, up to six.
    private var meadowSkills: [Skill] {
        model.graph.skills.filter { $0.id != model.skill.id && model.graph.state(of: $0.id, in: model.profile).countsAsPassed }.prefix(6).map { $0 }
    }

    /// The meadow grows: a soft glow, a patch of grass with the kid's other flowers, today's flower growing and the bee.
    private func hero(_ s: SessionSummary) -> some View {
        let slots: [(x: CGFloat, y: CGFloat)] = [(-122, -4), (-92, 12), (92, 12), (122, -4), (-66, 22), (66, 22)]
        let others = meadowSkills
        return ZStack(alignment: .bottom) {
            Circle().fill(RadialGradient(colors: [Theme.sunGlow, Theme.sunGlow.opacity(0)], center: .center, startRadius: 4, endRadius: 100))
                .frame(width: 200, height: 200).offset(y: -20)   // reaches 10 pt above the 220 pt frame; the 12 pt space above the hero keeps it inside the scroll view, so keep that space at least 10 pt
                .opacity(glowing ? 1 : 0)
            Ellipse().fill(LinearGradient(colors: [Theme.hillLight, Theme.hillMid], startPoint: .top, endPoint: .bottom))
                .frame(width: 300, height: 56)
            ZStack(alignment: .bottom) {
                ForEach(Array(others.enumerated()), id: \.element.id) { i, skill in
                    FlowerArt(state: model.graph.state(of: skill.id, in: model.profile), petal: Theme.petal(for: skill.id, in: model.graph))
                        .frame(width: 74, height: 96).scaleEffect(0.5, anchor: .bottom)
                        .offset(x: slots[i].x, y: slots[i].y - 18)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(others.isEmpty ? "Your meadow" : "Your meadow, with \(others.count) other \(others.count == 1 ? "flower" : "flowers")")
            .accessibilityIdentifier("doneMeadow")
            GrowingFlower(stage: shownStage ?? s.earned.flowerStage)
                .id(shownStage)
                .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                .scaleEffect(FinishPollen.flowerScale, anchor: .bottom).offset(y: -FinishPollen.flowerLift)
            GuideView(size: 60).offset(x: 88, y: -118)
            FinishPollen(stage: s.earned.flowerStage)
        }
        .frame(maxWidth: .infinity).frame(height: 220)
    }

    /// The streak rises only on a day that newly counted; a second session the same day leaves it as it was.
    private func rises(_ s: SessionSummary) -> Bool { s.earned.flowerGrewToday && s.streak > 1 }
    private func rolledStreak(_ s: SessionSummary) -> Int { rises(s) && !settled && !reduceMotion ? s.streak - 1 : s.streak }

    private var card: some View {
        VStack(spacing: 14) {
            Text(FixedLines.doneTitle).roundedFont(32, .heavy).multilineTextAlignment(.center).accessibilityIdentifier("doneTitle")
            if let s = model.summary {
                VStack(spacing: 2) {
                    Text(FixedLines.doneFlowerLine(justBloomed: s.earned.flowerJustBloomed, grewToday: s.earned.flowerGrewToday))
                        .roundedFont(18, .heavy).multilineTextAlignment(.center).accessibilityIdentifier("flowerCaption")
                    Text(FixedLines.doneBecause).roundedFont(15, .semibold).foregroundColor(Theme.muted).multilineTextAlignment(.center)
                }
                HStack(spacing: 12) {
                    VStack(spacing: 6) {
                        Spacer(minLength: 0)
                        Image(systemName: "sun.max.fill").font(.system(size: 30)).foregroundColor(Theme.honeyEdge).accessibilityHidden(true)
                        // The count rolls up from the day before; the spoken and tested label is always the final count.
                        Text(FixedLines.streakLine(rolledStreak(s))).roundedFont(16, .heavy).multilineTextAlignment(.center)
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : Motion.move, value: settled)
                            .accessibilityLabel(FixedLines.streakLine(s.streak))
                            .accessibilityIdentifier("streakLabel")
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cream))
                    VStack(spacing: 6) {
                        Spacer(minLength: 0)
                        StickerView(id: s.earned.sticker.id, size: 52).accessibilityIdentifier("stickerEarned")
                        Text(FixedLines.doneSticker).roundedFont(16, .heavy).multilineTextAlignment(.center)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cream))
                }
                .fixedSize(horizontal: false, vertical: true)
                WeekStrip(days: s.earned.week, drawsToday: rises(s))
            }
            Button("Back to my meadow") { onFinish() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("meadowButton")
        }
        .padding(18).frame(maxWidth: .infinity)
        .paperCard()
    }
}


/// One number's blocks in one picture of a walkthrough: how many of each place, and the blocks on their way.
struct BlockPicture: Equatable {
    var counts: WalkCounts
    var transit: WalkBlockLayout.Transit?
}

/// A number drawn as hundreds flats, tens sticks and ones dots. Two or three digits.
/// Decorative: the problem's VoiceOver description lives on the whole picture (see `ProblemPanel.pictureDescription`).
struct PlaceValueBlocks: View {
    var number: Int
    /// In a walkthrough: the place being talked about. The other places soften.
    var highlight: WalkPlace? = nil
    /// In a walkthrough: how many blocks of the lit place Bee has counted so far; the rest of that place stays soft until she counts them.
    var counted: Int? = nil
    /// In a walkthrough: the numbers Bee counted, on the blocks of the lit place by their order.
    var numbers: [Int: Int] = [:]
    var hand: HandOff? = nil
    /// The ones are drawn larger so the number Bee counts fits in them: only in the walkthroughs that count them, one size from the first step to the last.
    var bigOnes = false
    /// In a walkthrough: other places a trade is moving blocks through, lit with the highlight.
    var alsoLit: [WalkPlace] = []
    /// The blocks to draw after the trades so far (the number's own digits when nil).
    var counts: WalkCounts? = nil
    /// Blocks at the end of a place that a finished trade made: drawn with a honey edge.
    var fresh: [WalkPlace: Int] = [:]
    /// Blocks on their way between two places: drawn in the first place's area, then gone once they are in the other.
    var transit: WalkBlockLayout.Transit? = nil
    /// Every picture this number's blocks pass through, so each place keeps the room of its biggest and blocks a trade does not touch stay where they are.
    var passing: [BlockPicture] = []
    /// Blocks crossed off in each place, counted from its last.
    var crossed: [WalkPlace: Int] = [:]
    /// Another number's blocks are the ones Bee is saying: this number's soften.
    var dimmed = false
    /// Only the block a trade made is lit.
    var newOnly = false
    @Namespace private var newBlock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Only the live copy draws the counted numbers and Bee's hand: the hidden copies only hold room, and a second hand would share `handDown`.
    private func blockNumber(_ p: WalkPlace, _ i: Int, size: CGFloat, live: Bool, color: Color = Theme.ink) -> some View {
        Group {
            if live, highlight == p, let n = numbers[i] {
                Text(String(n)).roundedFont(size, .heavy).foregroundColor(color).minimumScaleFactor(0.5).lineLimit(1).fixedSize().accessibilityHidden(true)
                    .handsDown(hand, slot: i)
                    .transition(.opacity)
            }
        }
    }
    private func softUntilCounted(_ p: WalkPlace, _ i: Int) -> Double {
        guard highlight == p, let counted else { return 1 }
        return i < counted ? 1 : 0.3
    }
    private func lit(_ p: WalkPlace) -> Double {
        if dimmed { return 0.3 }
        return highlight == nil || highlight == p || alsoLit.contains(p) ? 1 : 0.3
    }
    /// A block is crossed off (soft, with an × on it) when it is among the last of its place that were taken away.
    private func isCrossed(_ p: WalkPlace, _ i: Int, of count: Int) -> Bool { i >= count - (crossed[p] ?? 0) }
    private func isFresh(_ p: WalkPlace, _ i: Int, of count: Int) -> Bool { i >= count - (fresh[p] ?? 0) }
    private func edge(_ p: WalkPlace, _ i: Int, of count: Int) -> some View {
        Group {
            if isCrossed(p, i, of: count) { Image(systemName: "xmark").font(.system(size: 9, weight: .black)).foregroundColor(Theme.ink.opacity(0.7)).accessibilityHidden(true) }
        }
    }
    private func fade(_ p: WalkPlace, _ i: Int, of count: Int) -> Double {
        if isCrossed(p, i, of: count) { return 0.35 }
        return newOnly && !isFresh(p, i, of: count) ? 0.4 : softUntilCounted(p, i)
    }
    /// What a trade makes: a honey edge round a block, so the child can see which block is the new one.
    private func newEdge(_ on: Bool) -> Color { on ? Theme.honey : .clear }
    private func stick(new: Bool) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(Theme.orange).frame(width: 10, height: 44)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(newEdge(new), lineWidth: 2))
            .shadow(color: Color(red: 0.79, green: 0.48, blue: 0.18), radius: 0, x: 0, y: 2)
    }
    private func dot(new: Bool) -> some View {
        Circle().fill(Color(red: 0.55, green: 0.78, blue: 0.93)).frame(width: oneSize, height: oneSize)
            .overlay(Circle().stroke(newEdge(new), lineWidth: 2))
    }
    private func flat(new: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(Theme.green).frame(width: 22, height: 22)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(newEdge(new), lineWidth: 2))
            .shadow(color: Theme.greenEdge, radius: 0, x: 0, y: 2)
    }
    /// The blocks on their way, in the area of the place they are leaving: a new ten stick, or ten new ones, each fading with Reduce Motion.
    @ViewBuilder private func transitView(_ transit: WalkBlockLayout.Transit?, in area: WalkPlace, live: Bool) -> some View {
        if let t = transit, t.area == area {
            transitBlocks(t, joined: live)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
        }
    }
    @ViewBuilder private func transitBlocks(_ t: WalkBlockLayout.Transit, joined: Bool) -> some View {
        switch t.shape {
        case .tens:
            // Ten new sticks in two rows of five, so they stay inside the width of the hundreds' column.
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(stride(from: 0, to: t.count, by: 5)), id: \.self) { row in
                    HStack(alignment: .bottom, spacing: 3) { ForEach(row..<min(row + 5, t.count), id: \.self) { _ in stick(new: true) } }
                }
            }
            .modifier(Joined(id: "new-tens", space: newBlock, on: joined && t.count == 1))
        case .hundreds: flat(new: true).modifier(Joined(id: "new-hundreds", space: newBlock, on: joined))
        case .ones:
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(oneSize), spacing: 3), count: 5), alignment: .leading, spacing: 3) {
                ForEach(0..<t.count, id: \.self) { _ in dot(new: true) }
            }.frame(width: CGFloat(5) * (oneSize + 3), alignment: .leading)
        }
    }
    private func pulses(_ p: WalkPlace) -> Bool { highlight == p && !reduceMotion }
    /// 12 pt, not larger: with three digits the widest number (999) is then about 300 pt across, inside an iPhone SE's card.
    private var oneSize: CGFloat { bigOnes ? 12 : 10 }
    private var shown: WalkCounts { counts ?? WalkCounts(number) }
    private var hundreds: Int { shown.hundreds }

    /// A place's column: its live blocks on top of hidden copies of every picture it passes through, all from its top-left, so the column keeps the
    /// room of its biggest and its blocks do not slide when another place changes.
    private func column<Content: View>(_ content: @escaping (WalkCounts, WalkBlockLayout.Transit?, Bool) -> Content) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(passing.enumerated()), id: \.offset) { _, picture in
                content(picture.counts, picture.transit, false).hidden().accessibilityHidden(true)
            }
            content(shown, transit, true)
        }
    }

    var body: some View {
        let anyHundreds = hundreds > 0 || transit?.area == .hundreds || passing.contains { $0.counts.hundreds > 0 || $0.transit?.area == .hundreds }
        HStack(alignment: .bottom, spacing: 10) {
            if anyHundreds {
                column { counts, t, live in
                    VStack(alignment: .leading, spacing: 3) {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 3), count: 3), alignment: .leading, spacing: 3) {
                            ForEach(0..<counts.hundreds, id: \.self) { i in
                                flat(new: isFresh(.hundreds, i, of: counts.hundreds))
                                    .modifier(Joined(id: "new-hundreds", space: newBlock, on: live && i == counts.hundreds - 1 && (fresh[.hundreds] ?? 0) > 0))
                                    .overlay { blockNumber(.hundreds, i, size: 14, live: live, color: .white) }   // white on green: about 5:1; ink was 2.8:1
                                    .overlay { edge(.hundreds, i, of: counts.hundreds) }
                                    .opacity(fade(.hundreds, i, of: counts.hundreds))
                                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                            }
                        }.frame(width: CGFloat(min(max(counts.hundreds, 1), 3)) * 25, alignment: .leading)   // three across: keeps the widest number (999) about 300 pt, so it fits an iPhone SE's card
                        transitView(t, in: .hundreds, live: live)
                    }
                }
                .opacity(lit(.hundreds)).modifier(Pulse(active: pulses(.hundreds)))
            }
            // Rows of nine: a take-away that trades a hundred for ten tens holds up to 18 sticks, and nine across is the widest row that still fits
            // an iPhone SE's card beside the hundreds and the ones.
            column { counts, t, live in
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(stride(from: 0, to: counts.tens, by: 9)), id: \.self) { row in
                        HStack(alignment: .bottom, spacing: 3) {
                            ForEach(row..<min(row + 9, counts.tens), id: \.self) { i in
                                stick(new: isFresh(.tens, i, of: counts.tens))
                                    .modifier(Joined(id: "new-tens", space: newBlock, on: live && i == counts.tens - 1 && (fresh[.tens] ?? 0) == 1))
                                    .overlay(alignment: .top) { blockNumber(.tens, i, size: 11, live: live).padding(.top, 3) }
                                    .overlay { edge(.tens, i, of: counts.tens) }
                                    .opacity(fade(.tens, i, of: counts.tens))
                                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                            }
                        }
                    }
                    transitView(t, in: .tens, live: live)
                }
            }
            .opacity(lit(.tens)).modifier(Pulse(active: pulses(.tens)))
            // Ones in rows of five, like every other dot picture.
            column { counts, t, live in
                VStack(alignment: .leading, spacing: 3) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(oneSize), spacing: 3), count: 5), alignment: .leading, spacing: 3) {
                        ForEach(0..<counts.ones, id: \.self) { i in
                            dot(new: isFresh(.ones, i, of: counts.ones))
                                .overlay { blockNumber(.ones, i, size: 10, live: live) }
                                .overlay { edge(.ones, i, of: counts.ones) }
                                .opacity(fade(.ones, i, of: counts.ones))
                                .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                        }
                    }.frame(width: counts.ones == 0 ? 0 : CGFloat(min(max(counts.ones, 1), 5)) * (oneSize + 3), alignment: .leading)
                    transitView(t, in: .ones, live: live)
                }
            }
            .opacity(lit(.ones)).modifier(Pulse(active: pulses(.ones)))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.7)))
    }
}

/// Ties the new block a trade made to the same block on its way, so it moves from the place it was made to its own. With Reduce Motion nothing is tied and
/// the two fade instead.
struct Joined: ViewModifier {
    var id: String
    var space: Namespace.ID
    var on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder func body(content: Content) -> some View {
        if on && !reduceMotion { content.matchedGeometryEffect(id: id, in: space) } else { content }
    }
}

/// Where the number counted last sits while it moves down to become the answer, matched to the big number by `handsDown`.
struct HandOff {
    var space: Namespace.ID
    var slot: Int
}

extension View {
    /// Ties this view's position to the big number that takes its place, when it is the number counted last.
    @ViewBuilder func handsDown(_ hand: HandOff?, slot: Int) -> some View {
        if let hand, hand.slot == slot { matchedGeometryEffect(id: "handDown", in: hand.space, properties: .position, anchor: .center) } else { self }
    }
}

/// A dot that slides from its place in the second frame into the empty spot of the frame before it as its beat starts. With Reduce Motion it fades in at its place instead,
/// with no travel, so nothing flies across the picture.
struct SlideIn: ViewModifier {
    var active: Bool
    var from: CGSize
    var reduceMotion: Bool
    /// 1 while the dot sits at its start, 0 once it is in its place.
    @State private var away: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .offset(reduceMotion ? .zero : CGSize(width: from.width * away, height: from.height * away))
            .opacity(reduceMotion && away > 0 ? 0 : 1)
            .onChange(of: active) { now in
                guard now else { return }
                // Put at the start with no animation and let one frame draw there before the move; set in the same turn, the start is never drawn
                // and the dot would jump to its place.
                var jump = Transaction(); jump.disablesAnimations = true
                withTransaction(jump) { away = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { withAnimation(reduceMotion ? Motion.fade : Motion.move) { away = 0 } }
            }
    }
}
