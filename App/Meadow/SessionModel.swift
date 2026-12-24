import SwiftUI
import MeadowEngine

/// Renders engine state and sends the kid's input back. There is no pedagogy or checking logic here.
@MainActor
final class SessionModel: ObservableObject {
    @Published private(set) var phase: SessionPhase = .open
    @Published private(set) var item: Item?
    @Published private(set) var completed = 0
    @Published private(set) var tutorTurn: TutorTurn?
    @Published private(set) var lastWrongChoice: Int?
    /// The step the child is on while a bigger problem is worked a step at a time.
    @Published private(set) var step: StepProgress?
    private var spokenStep: String?
    /// The teach example on screen, with how many of the child's steps in it are answered.
    @Published private(set) var teach: TeachExample?
    @Published private(set) var teachAnswered = 0
    @Published private(set) var summary: SessionSummary?
    @Published var tappedSlots: Set<Int> = []

    let skill: Skill
    /// The skill graph the session runs on, so the Done screen can show the kid's other flowers.
    let graph: SkillGraph
    /// Called once when the session reaches the close screen, so progress and the streak are saved
    /// even if the app is closed before a button is tapped.
    var onCompleted: ((ChildProfile) -> Void)?
    private let engine: SessionEngine

    init(skill: Skill, graph: SkillGraph, profile: ChildProfile, seed: UInt64, config: SessionConfig = SessionConfig(),
         now: @escaping () -> Date = Date.init) throws {
        self.skill = skill
        self.graph = graph
        self.engine = try SessionEngine(skill: skill, graph: graph, profile: profile, config: config, seed: seed, now: now)
        sync()
        Speaker.shared.forgetArrivals()
        Speaker.shared.onSpeakingChange = { [weak self] speaking in
            Task { @MainActor in speaking ? self?.engine.beeIsSpeaking() : self?.engine.beeStoppedSpeaking() }
        }
    }

    var totalCount: Int { engine.totalCount }
    var hintAvailable: Bool { engine.hintAvailable }
    /// Whether another example follows the one on screen, once its steps are done.
    var teachContinues: Bool { engine.teachContinues }
    var profile: ChildProfile { engine.profile }

    func begin() { try? engine.begin(); sync() }
    func finishTeachExample() { try? engine.finishTeachExample(); sync() }

    /// A tile on a step of a teach example. A slipped one comes back as Bee's line; the step is then shown worked.
    func chooseTeachStep(_ index: Int) -> String? {
        guard let outcome = try? engine.submitTeachStep(index) else { return nil }
        sync()
        if case .missed(let turn) = outcome { return turn.text }
        return nil
    }

    func choose(_ index: Int) { submit(.choice(index)); lastWrongChoice = wrongTurnShown && step == nil ? index : nil }

    /// A tile on a step. A right one moves on; one that slips turns honey and Bee answers it.
    func chooseStep(_ index: Int) {
        guard let outcome = try? engine.submitStep(index) else { return }
        switch outcome {
        case .right:
            Speaker.shared.stop()   // a right tap ends what Bee was reading; a wrong one is answered by her next line
            tutorTurn = nil; lastWrongChoice = nil
        case .wrong(let turn):
            tutorTurn = turn; lastWrongChoice = index
            if turn.kind != .workedExample { beeSays(turn.text) }
        }
        sync()
        if phase == .close { onCompleted?(engine.profile) }
    }
    func checkTapped() { submit(.tapped(tappedSlots.count)) }

    private var wrongTurnShown: Bool { tutorTurn != nil }

    private func submit(_ answer: Answer) {
        let before = item
        guard let outcome = try? engine.submit(answer) else { return }
        switch outcome {
        case .correct:
            Speaker.shared.stop()
            tutorTurn = nil; lastWrongChoice = nil
        case .wrong(let turn):
            tutorTurn = turn
            // A wrong tap in the check has no turn and moves on, so Bee stops there too; the walkthrough speaks its own steps.
            if let turn { if turn.kind != .workedExample { beeSays(turn.text) } } else { Speaker.shared.stop() }
        }
        if item?.id != before?.id || outcome == .correct { tappedSlots = [] }
        sync()
        if phase == .close { onCompleted?(engine.profile) }
    }

    /// The bee's Help button, or a reply chip: the next rung of the hint ladder.
    func askForHint() {
        guard let turn = try? engine.requestHint() else { return }
        tutorTurn = turn
        if turn.kind != .workedExample { beeSays(turn.text) }
    }

    func replay() { if let t = tutorTurn { beeSays(t.text) } }

    /// The engine counts how long a child takes to look from when Bee stops speaking, whatever she was saying.
    private func beeSays(_ text: String) { Speaker.shared.say(text) }

    /// "Try again" after the worked example: back to retrying the same item.
    func dismissTutor() { tutorTurn = nil; lastWrongChoice = nil }

    private func sync() {
        phase = engine.phase; item = engine.currentItem
        completed = engine.completed; summary = engine.summary
        step = engine.currentStep
        teach = engine.teach; teachAnswered = engine.teachAnswered
        // Bee reads each new step's question once; a slipped tile speaks its own line instead.
        let key = step.map { "\(item?.id ?? "")-\($0.number)" }
        if let step, key != spokenStep, tutorTurn == nil { beeSays(step.question.prompt) }
        spokenStep = key
    }
}
