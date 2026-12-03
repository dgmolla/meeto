import SwiftUI
import MeadowEngine

struct SessionView: View {
    @ObservedObject var model: SessionModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onFinish: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Theme.sky, Color(red: 0.90, green: 0.95, blue: 0.86), Theme.greenSoft], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            Hills().ignoresSafeArea()
            content.readableWidth()
        }
        // The fixed three-zone session layout is capped at the largest non-accessibility text size.
        // This is a judgment call: typography.md asks for layouts that adapt to all sizes, and the parent
        // screens do. The kid screens keep one screen per problem, so they stop at xxxLarge.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.tutorTurn)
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
        VStack(spacing: 20) {
            Spacer()
            GuideView(size: 110)
            Text("Let's work on \(model.skill.kidName)")
                .roundedFont(32, .heavy).multilineTextAlignment(.center)
                .accessibilityIdentifier("openTitle")
            SpeakButton(text: "Let's work on \(model.skill.kidName). \(model.totalCount) problems today. When you finish them, you're done.")
            Text("\(model.totalCount) problems today.\nWhen you finish them, you're done.")
                .roundedFont(18).multilineTextAlignment(.center)
            Spacer()
            Button("Start") { model.begin() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("startButton")
                .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .foregroundColor(Theme.ink)
    }
}

struct TeachView: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        VStack(spacing: 14) {
            Badge("Watch one first")
            if let ex = model.teachExample {
                WalkthroughView(example: ex, steps: WorkedExample.steps(for: ex), doneTitle: "My turn", doneId: "teachDone") { model.finishTeach() }
            }
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
        .foregroundColor(Theme.ink)
    }
}

struct ItemScreen: View {
    @ObservedObject var model: SessionModel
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
                    TutorSheet(turn: turn, model: model).transition(reduceMotion ? .opacity : .move(edge: .bottom))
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
                    LinearGradient(colors: [Theme.sky, Color(red: 0.90, green: 0.95, blue: 0.86), Theme.greenSoft], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                    VStack(spacing: 14) {
                        Badge("Watch one first")
                        WalkthroughView(example: worked.example, steps: worked.turn.walkthrough, doneTitle: "Try again", doneId: "tutorReply-0") { model.dismissTutor() }
                    }
                    .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
                }
                .transition(.opacity)
                .accessibilityAddTraits(.isModal)
            }
        }
        .foregroundColor(Theme.ink)
    }

    /// The top bar, the problem and its answers. While the talk-through sheet shows and they do not fit in the height
    /// it leaves, as on an iPhone SE or a 17 Pro, they scroll, starting at the top: the title shows when the sheet
    /// opens and the answers are one scroll away, because the kid may still answer while the sheet is open.
    /// Without the sheet they stay one fixed page. A fit test there would pick the scroll at the largest text size
    /// on an SE, where the page fits only by shrinking the equation.
    /// Neither version fades in or out: inside the session's animation the two cross-faded, so the problem dimmed
    /// as the sheet opened and showed twice as it closed.
    @ViewBuilder private var problemArea: some View {
        if sheetTurn == nil {
            problem.transition(.identity)
        } else {
            ViewThatFits(in: .vertical) {
                problem
                ScrollView { problem }
            }
            .transition(.identity)
        }
    }

    private var problem: some View {
        VStack(spacing: 14) {
            topBar
            if model.phase == .doItAlone { Badge("Show me you can do it") }
            if model.phase == .warmUp { Badge("From yesterday") }
            if let item = model.item {
                ProblemPanel(item: item, tapped: model.tappedSlots, interactive: item.type == .workspaceTap) { slot in
                    if model.tappedSlots.contains(slot) { model.tappedSlots.remove(slot) } else { model.tappedSlots.insert(slot) }
                }
                Spacer(minLength: 0)
                answerArea(item)
            }
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            ProgressBar(completed: model.completed, total: model.totalCount)
            Text("\(model.completed) / \(model.totalCount)").roundedFont(15, .heavy).foregroundColor(Theme.muted)
                .accessibilityIdentifier("progressLabel")
            if model.hintAvailable {
                Button { model.askForHint() } label: {
                    Text("?").roundedFont(30, .heavy).foregroundColor(Theme.ink)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Theme.butter)
                            .shadow(color: Color(red: 0.79, green: 0.60, blue: 0.12), radius: 0, x: 0, y: 5))
                }
                .accessibilityLabel("Hint").accessibilityIdentifier("hintButton")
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
                            ChoiceTile(value: item.choices[index], state: model.lastWrongChoice == index ? .tryAgain : .normal) { model.choose(index) }
                                .accessibilityIdentifier("choice-\(index)")
                        }
                    }
                }
            }
        } else {
            Button("That's all") { model.checkTapped() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("checkTapped")
        }
    }
}

struct ProgressBar: View {
    var completed: Int
    var total: Int
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white).frame(height: 22)
                Capsule().fill(LinearGradient(colors: [Color(red: 0.56, green: 0.82, blue: 0.49), Theme.green], startPoint: .top, endPoint: .bottom))
                    .frame(width: max(22, geo.size.width * CGFloat(completed) / CGFloat(max(total, 1))), height: 22)
            }
        }
        .frame(height: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress toward done")
        .accessibilityValue("\(completed) of \(total)")
        .accessibilityIdentifier("progressBar")
    }
}

struct Badge: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).roundedFont(14, .heavy).foregroundColor(Theme.greenEdge)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(Color.white))
    }
}

struct SpeakButton: View {
    var text: String
    var body: some View {
        Button { Speaker.shared.say(text) } label: {
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.2.fill").foregroundColor(Color(red: 0.11, green: 0.37, blue: 0.5))
                    .frame(width: 30, height: 30).background(Circle().fill(Theme.sky))
                Text("Tap to hear it").roundedFont(17, .bold)
            }
            .padding(.vertical, 10).padding(.leading, 12).padding(.trailing, 18)
            .background(Capsule().fill(Color.white))
        }
        .accessibilityLabel("Plays aloud").accessibilityIdentifier("speakButton")
        .foregroundColor(Theme.ink)
    }
}

struct ChoiceTile: View {
    enum TileState { case normal, tryAgain }
    var value: Int
    var state: TileState
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("\(value)").roundedFont(42, .heavy)
                .frame(maxWidth: .infinity, minHeight: 72)
        }
        .buttonStyle(PressableStyle(fill: state == .tryAgain ? Theme.honey : .white,
                                    edge: state == .tryAgain ? Theme.honeyEdge : Theme.tileEdge,
                                    foreground: Theme.ink))
        .accessibilityLabel("\(value)")
    }
}

extension Item {
    var kindIsCompare: Bool { kind == "compareMore" || kind == "compareLess" }
}

struct ProblemPanel: View {
    var item: Item
    var tapped: Set<Int>
    var interactive: Bool
    var revealAnswer = false
    /// Set only inside a walkthrough: which part of the picture the current step points at.
    /// A walkthrough shows the picture alone; the walkthrough view carries the words.
    var walk: WalkHighlight? = nil
    var onTap: (Int) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            if walk == nil {
                // The question is the most visible thing on the panel: big and dark, the numbers underneath it.
                Text(item.prompt).roundedFont(26, .heavy).foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("prompt")
            }
            // Picture items are one VoiceOver element describing the whole picture; tap items keep their slots.
            workspaceView
                .accessibilityElement(children: item.type == .workspaceTap ? .contain : .ignore)
                .accessibilityLabel(item.type == .workspaceTap ? "" : pictureDescription)
            if walk == nil {
                // The numbers support the question. A tap item shows how far along the count is.
                Text(isTap ? "\(tapped.count) of \(item.target)" : (revealAnswer ? item.equation.replacingOccurrences(of: "?", with: String(item.target)) : item.equation))
                    .roundedFont(40, .heavy).foregroundColor(Theme.ink.opacity(0.78)).minimumScaleFactor(0.6).lineLimit(1)
                    .accessibilityIdentifier("equation")
                SpeakButton(text: item.spokenLine)
            }
        }
        .padding(16).frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.paper))
        .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
    }

    /// One description of the dots for VoiceOver, instead of twenty separate elements.
    private var pictureDescription: String {
        let b = item.workspace.blocks
        if !b.isEmpty {
            // Asking for a place: VoiceOver must not read the answer aloud.
            if ["tensDigit", "onesDigit", "hundredsDigit", "tens3Digit", "ones3Digit"].contains(item.kind) { return "A number shown as big flats, tall sticks and little dots" }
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
            let stacked = item.workspace.blocks.contains { $0 >= 100 }
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 14))
            layout {
                ForEach(Array(item.workspace.blocks.enumerated()), id: \.offset) { _, n in
                    PlaceValueBlocks(number: n, highlight: { if case .place(let p)? = walk { return p } else { return nil } }())
                }
            }
        } else if item.kindIsCompare {
            // Two groups, each in its own ten frame, side by side so the kid can compare them.
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(item.workspace.groups.enumerated()), id: \.offset) { index, count in
                    TenFrames(total: count, cell: CGSize(width: 22, height: 26), spacing: 2) { _ in
                        DotView(kind: index == 0 ? .filled : .blue, size: 18)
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

    private func slotView(_ slot: Int) -> some View {
        return DotView(kind: kind(slot), size: 36)
            .frame(width: 44, height: 44)   // buttons.md > a hit region of at least 44x44 pt
            .contentShape(Rectangle())
            .onTapGesture { if interactive { onTap(slot) } }
            .accessibilityIdentifier("slot-\(slot)")
            .accessibilityLabel(kind(slot) == .empty ? "Empty spot" : "Filled")
            .accessibilityHidden(!isTap)   // non-tap pictures are described once
            .opacity(litSlot(slot) ? 1 : 0.28)
            .modifier(Pulse(active: pointsAtDots && litSlot(slot) && !reduceMotion))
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
            if case .dots(let r)? = walk { return r.contains(slot) ? .tapped : .empty }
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
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white))
        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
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
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Done!").roundedFont(40, .heavy).accessibilityIdentifier("doneTitle").padding(.top, 24)
                if let s = model.summary {
                    Text("\(s.streak) \(s.streak == 1 ? "day" : "days") in a row").roundedFont(20, .heavy).accessibilityIdentifier("streakLabel")
                    WeekStrip(days: s.earned.week)
                    HStack(alignment: .bottom, spacing: 16) {
                        VStack(spacing: 6) {
                            GrowingFlower(stage: s.earned.flowerStage).padding(.top, 4)
                            Text(s.earned.flowerJustBloomed ? "Your flower bloomed!" : (s.earned.flowerGrewToday ? "Your flower grew today" : "Your flower is growing"))
                                .roundedFont(16, .heavy).multilineTextAlignment(.center).accessibilityIdentifier("flowerCaption")
                            Text("It grew because you finished.").roundedFont(14, .semibold).foregroundColor(Theme.muted).multilineTextAlignment(.center)
                        }.frame(maxWidth: .infinity)
                        VStack(spacing: 6) {
                            StickerView(id: s.earned.sticker.id, size: 72).accessibilityIdentifier("stickerEarned")
                            Text("A sticker for you").roundedFont(16, .heavy).multilineTextAlignment(.center)
                        }.frame(maxWidth: .infinity)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(0.6)))   // the flower's bed: the sky above a seedling reads as room to grow
                }
                Button("Back to my meadow") { onFinish() }
                    .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                    .accessibilityIdentifier("meadowButton")
                    .padding(.bottom, 16)
            }
            .padding(.horizontal, 20)
        }
        .foregroundColor(Theme.ink)
    }
}


/// A number drawn as hundreds flats, tens sticks and ones dots. Two or three digits.
/// Decorative: the problem's VoiceOver description lives on the whole picture (see `ProblemPanel.pictureDescription`).
struct PlaceValueBlocks: View {
    var number: Int
    /// In a walkthrough: the place being talked about. The other places soften.
    var highlight: WalkPlace? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private func lit(_ p: WalkPlace) -> Double { highlight == nil || highlight == p ? 1 : 0.3 }
    private func pulses(_ p: WalkPlace) -> Bool { highlight == p && !reduceMotion }
    private var hundreds: Int { number / 100 }
    private var tens: Int { number / 10 % 10 }
    private var ones: Int { number % 10 }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if hundreds > 0 {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 3), count: 3), alignment: .leading, spacing: 3) {
                    ForEach(0..<hundreds, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 4).fill(Theme.green).frame(width: 22, height: 22)
                            .shadow(color: Theme.greenEdge, radius: 0, x: 0, y: 2)
                    }
                }.frame(width: CGFloat(min(hundreds, 3)) * 25, alignment: .leading)   // three across: the widest number (999) stays about 270 pt, so it fits a 375 pt phone
                .opacity(lit(.hundreds)).modifier(Pulse(active: pulses(.hundreds)))
            }
            HStack(alignment: .bottom, spacing: 3) {   // one row, so the sticks are easy to count
                ForEach(0..<tens, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3).fill(Theme.orange).frame(width: 10, height: 44)
                        .shadow(color: Color(red: 0.79, green: 0.48, blue: 0.18), radius: 0, x: 0, y: 2)
                }
            }
            .opacity(lit(.tens)).modifier(Pulse(active: pulses(.tens)))
            // Ones in rows of five, like every other dot picture.
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(10), spacing: 3), count: 5), alignment: .leading, spacing: 3) {
                ForEach(0..<ones, id: \.self) { _ in
                    Circle().fill(Color(red: 0.55, green: 0.78, blue: 0.93)).frame(width: 10, height: 10)
                }
            }.frame(width: ones == 0 ? 0 : CGFloat(min(max(ones, 1), 5)) * 13, alignment: .leading)
            .opacity(lit(.ones)).modifier(Pulse(active: pulses(.ones)))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.7)))
    }
}
