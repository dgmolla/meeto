import Foundation

public enum SessionPhase: String, Equatable {
    case open, warmUp, teach, practice, doItAlone, close
}

public struct SessionConfig {
    /// Placeholders. Counts and thresholds are tuned in the pilot, not guessed here.
    public var practiceItems = 5
    public var maxWarmUpItems = 2
    /// A shaky warm-up shrinks today's new work to this many practice items, so the session still finishes.
    public var shrunkPracticeItems = 3
    /// A kid who gets this many practice items right first try in a row at the start is flying: on to the check.
    public var flyingAfter = 3
    /// This many missed do-it-alone checks in a row step the plan back one prerequisite.
    public var stepBackAfterMisses = 2
    /// A wrong tap faster than this fraction of the usual time for its kind is a tap before looking.
    public var fastTapFraction = 0.1
    /// The usual time for a kind until the child has `usualAnswersNeeded` first-try right answers of it.
    public var placeholderUsualSeconds = 8.0
    public var usualAnswersNeeded = 5
    /// While a skill is new or shaky, this many of its first practice problems are answered a step at a time.
    public var stepProblems = 2
    public init() {}
}

public enum SubmitOutcome: Equatable {
    case correct
    /// A wrong answer. In practice and warm-up the tutor turn is the next rung of the hint ladder.
    /// In the do-it-alone check there is no turn.
    case wrong(TutorTurn?)
}

public struct SessionSummary: Equatable {
    public let firstTryCorrect: Int
    public let totalItems: Int
    public let passedAlone: Bool
    public let parentSentence: String
    public let streak: Int
    /// What finishing earned: a sticker, a flower that grew (or bloomed), and the week strip.
    public let earned: RewardBook.Earned
}

/// The step the child is on in a problem worked a step at a time.
public struct StepProgress: Equatable {
    public let question: StepQuestion
    /// 1-based, for "step 2 of 4".
    public let number: Int
    public let count: Int
    /// The recaps of the steps already done.
    public let done: [String]
}

public enum StepOutcome: Equatable {
    /// The step was right. `finished` is true when it was the last one and the problem is done.
    case right(finished: Bool)
    case wrong(TutorTurn)
}

/// The six-part session as an engine, with no pedagogy in views.
/// open, warm-up, teach (only when new), practice with the hint ladder, do-it-alone, close.
public final class SessionEngine {
    public private(set) var phase: SessionPhase = .open
    public private(set) var profile: ChildProfile
    public private(set) var summary: SessionSummary?
    public let skill: Skill
    public private(set) var teachExample: Item?

    private let graph: SkillGraph
    private let policy: TutorPolicy
    private let seed: UInt64
    private let now: () -> Date
    private var startedAt: Date?
    private let config: SessionConfig
    private let slipLines: SlipLines

    private var warmUpItems: [Item] = []
    private var practiceItems: [Item] = []
    private var checkItems: [Item] = []
    private var cursor = 0

    // Per-item state.
    private var attempts: [Answer] = []
    private var turns: [TutorTurn] = []
    private var itemHadWrong = false
    /// When Bee stopped speaking, or the problem appeared. Nil while Bee is speaking: a tap then comes before looking.
    private var lookStart: Date?
    /// The slip behind each wrong tap on this item, in order; a fast tap is recorded as tapped before looking.
    private var tapSlips: [Slip?] = []
    private var usedHint = false
    /// The steps of this item while it is worked a step at a time; empty otherwise.
    private var stepList: [StepQuestion] = []
    private var stepIndex = 0
    /// The slips behind the wrong taps on the current step.
    private var stepTapSlips: [Slip?] = []
    /// Warm-up and practice bookkeeping for the plan's adjustments.
    private var warmUpShaky = false
    private var practiceAllClean = true

    private var firstTry = 0
    private var checkCorrect = 0
    public private(set) var completed = 0

    public init(skill: Skill, graph: SkillGraph, profile: ChildProfile, config: SessionConfig = SessionConfig(),
                policy: TutorPolicy = ScriptedFallbackPolicy(), slipLines: SlipLines = .bundled, seed: UInt64, now: @escaping () -> Date = Date.init) throws {
        self.slipLines = slipLines
        self.skill = skill; self.graph = graph; self.profile = profile
        self.policy = policy; self.seed = seed; self.now = now
        // Warm-up: review items from skills already passed, not today's skill.
        self.config = config
        // Due review first, then the light confirming items for skills placement only inferred.
        let reviewSkills = (graph.dueReviewSkills(for: profile, now: now()) + graph.confirmingSkills(for: profile)).filter { $0.id != skill.id }
        for (i, review) in reviewSkills.prefix(config.maxWarmUpItems).enumerated() {
            warmUpItems.append(try ItemGenerators.make(generator: review.generator, skillId: review.id, index: i, seed: seed &+ 11))
        }
        for i in 0..<config.practiceItems {
            practiceItems.append(try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: i, seed: seed))
        }
        // The do-it-alone check uses fresh items: none repeats a practice item or another check item.
        var seen = Set(practiceItems.map(\.equation))
        var attempt: UInt64 = 0
        for i in 0..<skill.doItAlone.items {
            var candidate: Item
            repeat {
                candidate = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: 100 + i, seed: seed &+ 29 &+ attempt &* 104_729)
                attempt += 1
            } while seen.contains(candidate.equation) && attempt < 200
            seen.insert(candidate.equation)
            checkItems.append(candidate)
        }
        // Teach only when the skill is new or was shaky.
        let record = profile.records[skill.id]
        if record?.lastCheck == nil || record?.shaky == true, let first = practiceItems.first {
            teachExample = try ItemGenerators.nearby(of: first, generator: skill.generator, seed: seed)
        }
    }

    // MARK: Progress (counted in problems, never a clock)

    public var totalCount: Int { warmUpItems.count + practiceItems.count + checkItems.count }

    public var currentItem: Item? {
        switch phase {
        case .warmUp: return cursor < warmUpItems.count ? warmUpItems[cursor] : nil
        case .practice: return cursor < practiceItems.count ? practiceItems[cursor] : nil
        case .doItAlone: return cursor < checkItems.count ? checkItems[cursor] : nil
        default: return nil
        }
    }

    /// The hint button exists in warm-up and practice. It does not exist in the do-it-alone check.
    public var hintAvailable: Bool { (phase == .warmUp || phase == .practice) && currentItem != nil }

    // MARK: Flow

    public func begin() throws {
        guard phase == .open else { throw EngineError.invalidPhase }
        startedAt = now()
        advanceFrom(.open)
    }

    public func finishTeach() throws {
        guard phase == .teach else { throw EngineError.invalidPhase }
        advanceFrom(.teach)
    }

    private func advanceFrom(_ from: SessionPhase) {
        cursor = 0; resetItemState()
        defer { refreshSteps() }
        switch from {
        case .open:
            if !warmUpItems.isEmpty { phase = .warmUp }
            else if teachExample != nil { phase = .teach }
            else { phase = .practice }
        case .warmUp:
            // Shaky review today means less new work today, so the session still finishes.
            if warmUpShaky { practiceItems = Array(practiceItems.prefix(config.shrunkPracticeItems)) }
            phase = teachExample != nil ? .teach : .practice
        case .teach: phase = .practice
        case .practice: phase = checkItems.isEmpty ? finishSession() : .doItAlone
        case .doItAlone: phase = finishSession()
        case .close: break
        }
    }

    private func resetItemState() {
        attempts = []; turns = []; tapSlips = []; itemHadWrong = false; usedHint = false; lookStart = now()
        stepList = []; stepIndex = 0; stepTapSlips = []
    }

    /// Bee starts speaking: until she stops, a wrong tap counts as before looking.
    public func beeIsSpeaking() { lookStart = nil }
    /// Bee stops speaking. The time a child takes to look is counted from here.
    public func beeStoppedSpeaking() { lookStart = now() }

    private func usualSeconds(for kind: String) -> Double {
        let times = (profile.answerSeconds[kind] ?? []).sorted()
        guard times.count >= config.usualAnswersNeeded else { return config.placeholderUsualSeconds }
        return times.count % 2 == 1 ? times[times.count / 2] : (times[times.count / 2 - 1] + times[times.count / 2]) / 2
    }

    private func tappedBeforeLooking(_ item: Item) -> Bool {
        guard let start = lookStart else { return true }
        return now().timeIntervalSince(start) < usualSeconds(for: item.kind) * config.fastTapFraction
    }

    private func recordAnswerTime(for item: Item) {
        guard !itemHadWrong, let start = lookStart else { return }
        let seconds = now().timeIntervalSince(start)
        guard seconds > 0 else { return }
        var times = profile.answerSeconds[item.kind] ?? []
        times.append(min(seconds, 60))
        profile.answerSeconds[item.kind] = Array(times.suffix(20))
    }

    // MARK: Answers and the hint ladder

    @discardableResult
    public func submit(_ answer: Answer) throws -> SubmitOutcome {
        guard let item = currentItem else { throw EngineError.invalidPhase }
        if item.check(answer) {
            if phase == .warmUp {
                // Cold recall: only an answer with no wrong try and no hint counts as remembered.
                let remembered = !itemHadWrong && !usedHint
                if !remembered { warmUpShaky = true }
                if var record = profile.records[item.skillId] {
                    if record.state == .inferred {
                        // A confirming item: done alone makes the skill passed; otherwise the inference was wrong,
                        // so it becomes current and is taught again. Nothing is lost.
                        record.lastCheck = now()
                        if remembered {
                            record.state = .passedAlone; record.shaky = false; record.reviewCount = 0
                            record.reviewDue = Calendar.current.date(byAdding: .day, value: ReviewSchedule.intervalsInDays[0], to: now())
                        } else {
                            record.state = .current; record.shaky = true
                        }
                    } else {
                        record.applyColdRecall(success: remembered, at: now(), intervalsInDays: ReviewSchedule.intervalsInDays)
                    }
                    profile.records[item.skillId] = record
                }
            }
            if phase == .practice, itemHadWrong || usedHint { practiceAllClean = false }   // a hint is help: not flying
            if phase == .practice, !itemHadWrong { firstTry += 1 }
            if phase == .doItAlone, !itemHadWrong { checkCorrect += 1; firstTry += 1 }
            recordAnswerTime(for: item)
            completed += 1
            nextItem()
            return .correct
        }
        attempts.append(answer); itemHadWrong = true
        if phase == .doItAlone {
            // No hints, no teaching. The item is missed and the check moves on; no penalty beyond staying on the skill.
            completed += 1
            nextItem()
            return .wrong(nil)
        }
        let slip: Slip? = item.type == .multipleChoice ? (tappedBeforeLooking(item) ? .tappedBeforeLooking : item.slip(for: answer)) : nil
        tapSlips.append(slip)
        var opened = false
        // A miss that points to a place opens the steps there, in practice and only on the bigger problems.
        if phase == .practice, stepList.isEmpty, StepList.supports(item.kind), let slip {
            let steps = StepList.steps(for: item)
            if let start = StepList.startIndex(for: slip, in: steps) { stepList = steps; stepIndex = start; stepTapSlips = [slip]; opened = true }
        }
        // The next look is counted from this tap until the app reports Bee speaking and stopping (it does not when her voice is off).
        if lookStart != nil { lookStart = now() }
        let turn = try tutorTurn(slip: slip)
        // On an opened step the child answers with tiles: the one-tap reply chips would skip the line that names the slip.
        return .wrong(opened && turn.kind == .question ? TutorTurn(kind: .question, text: turn.text) : turn)
    }

    /// The `?` button. Returns the next rung, or nil where no hint exists (the do-it-alone check).
    public func requestHint() throws -> TutorTurn? {
        guard hintAvailable else { return nil }
        usedHint = true
        if let item = currentItem, stepList.indices.contains(stepIndex) { return try stepExample(item: item, question: stepList[stepIndex]) }
        return try tutorTurn()
    }

    // MARK: Steps

    /// Steps show on the first problems of practice while the skill is new or shaky; after that it is one tap.
    private func refreshSteps() {
        guard phase == .practice, teachExample != nil, cursor < config.stepProblems, stepList.isEmpty, attempts.isEmpty,
              let item = currentItem, StepList.supports(item.kind) else { return }
        stepList = StepList.steps(for: item); stepIndex = 0
    }

    /// The step the child is on, or nil when the problem is a one-tap problem.
    public var currentStep: StepProgress? {
        guard stepList.indices.contains(stepIndex) else { return nil }
        return StepProgress(question: stepList[stepIndex], number: stepIndex + 1, count: stepList.count, done: stepList[..<stepIndex].map(\.recap))
    }

    /// Answers the current step with the tile at `index`. The last right step answers the problem itself.
    @discardableResult
    public func submitStep(_ index: Int) throws -> StepOutcome {
        guard phase == .practice, let item = currentItem, stepList.indices.contains(stepIndex) else { throw EngineError.invalidPhase }
        let question = stepList[stepIndex]
        guard question.choices.indices.contains(index) else { throw EngineError.invalidPhase }
        if index == question.correctChoice {
            stepTapSlips = []
            if stepIndex + 1 >= stepList.count {
                stepList = []
                // The walk's time is not a one-tap time: with no look start, the answer is not timed into the child's usual time.
                lookStart = nil
                try submit(.choice(item.correctChoice))
                return .right(finished: true)
            }
            stepIndex += 1
            lookStart = now()
            return .right(finished: false)
        }
        itemHadWrong = true
        let slip: Slip? = tappedBeforeLooking(item) ? .tappedBeforeLooking : question.choiceSlips[index]
        stepTapSlips.append(slip)
        if lookStart != nil { lookStart = now() }
        let repeats = slip.map { s in stepTapSlips.filter { $0 == s }.count } ?? 0
        return .wrong(try stepTurn(item: item, question: question, slip: slip, repeats: repeats))
    }

    /// On a step: the slip's first line points to where to look, the same slip again names it, the third shows the step on a nearby example.
    private func stepTurn(item: Item, question: StepQuestion, slip: Slip?, repeats: Int) throws -> TutorTurn {
        if repeats >= 3 { return try stepExample(item: item, question: question) }
        let text = slip.flatMap { slipLines.text(kind: item.kind, slip: $0, rung: max(repeats, 1)) } ?? "Look at the lit part of the picture, then try again."
        let turn = TutorTurn(kind: .question, text: text)
        let safe = TutorGuard.isSafe(turn, answer: String(question.answer)) && TutorGuard.isSafe(turn, answer: item.answerText)
        return safe ? turn : TutorTurn(kind: .question, text: "Look at the lit part of the picture, then try again.")
    }

    /// The current step worked on a nearby example, never on the child's own problem.
    private func stepExample(item: Item, question: StepQuestion) throws -> TutorTurn {
        // The example is the same kind of problem and has this kind of step: a mixed skill would otherwise show the other operation.
        var example = try ItemGenerators.nearby(of: item, generator: generatorForCurrentItem(item), seed: seed &+ UInt64(stepIndex) &+ 77)
        var at = StepList.steps(for: example).firstIndex { $0.kind == question.kind }
        for tries in 1..<40 where at == nil || example.kind != item.kind {
            example = try ItemGenerators.nearby(of: item, generator: generatorForCurrentItem(item), seed: seed &+ UInt64(stepIndex) &+ 77 &+ UInt64(tries) &* 7919)
            at = example.kind == item.kind ? StepList.steps(for: example).firstIndex { $0.kind == question.kind } : nil
        }
        let walk = WorkedExample.steps(for: example)
        let one = at.flatMap { walk.indices.contains($0) ? [walk[$0]] : nil } ?? walk
        return TutorTurn(kind: .workedExample, text: "Watch this step on another one first. Then try yours again.", chips: ["Try again"], walkthrough: one, example: example)
    }

    private func tutorTurn(slip: Slip? = nil) throws -> TutorTurn {
        guard let item = currentItem else { throw EngineError.invalidPhase }
        let example = try ItemGenerators.nearby(of: item, generator: generatorForCurrentItem(item), seed: seed &+ UInt64(turns.count))
        let context = TutorContext(item: item, skillName: skill.kidName, attempts: attempts, priorTurns: turns,
                                   nearbyExample: example, doNotState: item.answerText,
                                   slip: slip, slipRepeats: slip.map { s in tapSlips.filter { $0 == s }.count } ?? 0)
        let turn = TutorGuard.sanitize(policy.nextTurn(for: context), context: context)
        turns.append(turn)
        return turn
    }

    private func generatorForCurrentItem(_ item: Item) -> String {
        graph.skill(item.skillId)?.generator ?? skill.generator
    }

    private func nextItem() {
        cursor += 1; resetItemState()
        defer { refreshSteps() }
        let count: Int
        switch phase {
        case .warmUp: count = warmUpItems.count
        case .practice: count = practiceItems.count
        case .doItAlone: count = checkItems.count
        default: return
        }
        // Flying: the first few practice items all right first try move the kid on to the check sooner.
        if phase == .practice, practiceAllClean, cursor == config.flyingAfter, cursor < practiceItems.count {
            practiceItems = Array(practiceItems.prefix(cursor))
            advanceFrom(.practice); return
        }
        if cursor >= count { advanceFrom(phase) }
    }

    // MARK: Close

    /// One day-key format everywhere: the legacy streak migration parses it.
    static func dayKey(_ date: Date) -> String { Rewards.dayKey(date) }

    private func finishSession() -> SessionPhase {
        let passed = checkCorrect >= skill.doItAlone.required && !checkItems.isEmpty
        let total = practiceItems.count + checkItems.count
        var record = profile.records[skill.id] ?? SkillRecord(state: .current)
        record.lastCheck = now()
        if record.state.countsAsPassed {
            // Extra practice on a due review skill: the check is its cold recall.
            record.applyColdRecall(success: passed, at: now(), intervalsInDays: ReviewSchedule.intervalsInDays)
        } else {
            record.shaky = !passed
            if passed {
                record.state = .passedAlone; record.missedChecks = 0; record.reviewCount = 0
                record.reviewDue = Calendar.current.date(byAdding: .day, value: ReviewSchedule.intervalsInDays[0], to: now())
            } else {
                record.missedChecks += 1
            }
        }
        // Struggling: enough misses in a row step the plan back one prerequisite, to be taught again.
        if !passed, record.state == .current, record.missedChecks >= config.stepBackAfterMisses,
           let back = skill.prerequisites.first(where: { profile.records[$0]?.state.satisfiesPrerequisite ?? false }) {
            var earlier = profile.records[back] ?? SkillRecord(state: .current)
            earlier.state = .current; earlier.shaky = true; earlier.reviewDue = nil; earlier.reviewCount = 0
            profile.records[back] = earlier
            record.missedChecks = 0
        }
        profile.records[skill.id] = record
        // Passing adds a tiny next step: skills whose prerequisites are now all passed become current tomorrow.
        // A skill with no record stays "not checked yet" until then; it is never shown as passed.
        if passed {
            for next in graph.skills where profile.records[next.id] == nil && !next.prerequisites.isEmpty
                && next.prerequisites.allSatisfy({ profile.records[$0]?.state.satisfiesPrerequisite ?? false }) {
                profile.records[next.id] = SkillRecord(state: .current)
            }
        }
        // Finishing the day counts, whatever the check said. A miss costs no streak.
        let earned = profile.rewards.finishSession(on: now())
        profile.streak = earned.streak
        profile.lastStreakDay = Self.dayKey(now())
        let sentence = passed
            ? "\(firstTry) of \(total), passed \(skill.parentName) on their own."
            : "\(firstTry) of \(total), still working on \(skill.parentName)."
        let minutes = startedAt.map { max(1, Int((now().timeIntervalSince($0) / 60).rounded())) } ?? 1
        profile.sessionLog.append(SessionLogEntry(day: Self.dayKey(now()), skillId: skill.id, minutes: minutes, problems: total, firstTry: firstTry, passedAlone: passed))
        if profile.sessionLog.count > 200 { profile.sessionLog.removeFirst(profile.sessionLog.count - 200) }
        profile.recordDoneForParent(sentence: sentence, now: now())
        summary = SessionSummary(firstTryCorrect: firstTry, totalItems: total, passedAlone: passed, parentSentence: sentence, streak: profile.streak, earned: earned)
        return .close
    }
}

extension ChildProfile {
    /// A later cold-recall check. Passing it makes a skill mastered; failing it moves the skill back to
    /// current, without anything being lost.
    public mutating func recordColdRecall(skillId: String, correct: Bool, at date: Date = Date()) {
        guard var record = records[skillId], record.state.countsAsPassed else { return }
        record.applyColdRecall(success: correct, at: date, intervalsInDays: ReviewSchedule.intervalsInDays)
        records[skillId] = record
    }
}
