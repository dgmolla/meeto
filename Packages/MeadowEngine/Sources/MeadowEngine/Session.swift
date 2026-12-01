import Foundation

public enum SessionPhase: String, Equatable {
    case open, warmUp, teach, practice, doItAlone, close
}

public struct SessionConfig {
    /// Placeholders. Counts and thresholds are tuned in the pilot, not guessed here.
    public var practiceItems = 5
    public var maxWarmUpItems = 1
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

    private var warmUpItems: [Item] = []
    private var practiceItems: [Item] = []
    private var checkItems: [Item] = []
    private var cursor = 0

    // Per-item state.
    private var attempts: [Answer] = []
    private var turns: [TutorTurn] = []
    private var itemHadWrong = false

    private var firstTry = 0
    private var checkCorrect = 0
    public private(set) var completed = 0

    public init(skill: Skill, graph: SkillGraph, profile: ChildProfile, config: SessionConfig = SessionConfig(),
                policy: TutorPolicy = ScriptedFallbackPolicy(), seed: UInt64, now: @escaping () -> Date = Date.init) throws {
        self.skill = skill; self.graph = graph; self.profile = profile
        self.policy = policy; self.seed = seed; self.now = now
        // Warm-up: review items from skills already passed, not today's skill.
        let reviewSkills = graph.skills.filter { $0.id != skill.id && graph.state(of: $0.id, in: profile).countsAsPassed }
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
        advanceFrom(.open)
    }

    public func finishTeach() throws {
        guard phase == .teach else { throw EngineError.invalidPhase }
        advanceFrom(.teach)
    }

    private func advanceFrom(_ from: SessionPhase) {
        cursor = 0; resetItemState()
        switch from {
        case .open:
            if !warmUpItems.isEmpty { phase = .warmUp }
            else if teachExample != nil { phase = .teach }
            else { phase = .practice }
        case .warmUp:
            phase = teachExample != nil ? .teach : .practice
        case .teach: phase = .practice
        case .practice: phase = checkItems.isEmpty ? finishSession() : .doItAlone
        case .doItAlone: phase = finishSession()
        case .close: break
        }
    }

    private func resetItemState() { attempts = []; turns = []; itemHadWrong = false }

    // MARK: Answers and the hint ladder

    @discardableResult
    public func submit(_ answer: Answer) throws -> SubmitOutcome {
        guard let item = currentItem else { throw EngineError.invalidPhase }
        if item.check(answer) {
            if phase == .practice, !itemHadWrong { firstTry += 1 }
            if phase == .doItAlone, !itemHadWrong { checkCorrect += 1; firstTry += 1 }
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
        return .wrong(try tutorTurn())
    }

    /// The `?` button. Returns the next rung, or nil where no hint exists (the do-it-alone check).
    public func requestHint() throws -> TutorTurn? {
        guard hintAvailable else { return nil }
        return try tutorTurn()
    }

    private func tutorTurn() throws -> TutorTurn {
        guard let item = currentItem else { throw EngineError.invalidPhase }
        let example = try ItemGenerators.nearby(of: item, generator: generatorForCurrentItem(item), seed: seed &+ UInt64(turns.count))
        let context = TutorContext(item: item, skillName: skill.kidName, attempts: attempts, priorTurns: turns,
                                   nearbyExample: example, doNotState: item.answerText)
        let turn = TutorGuard.sanitize(policy.nextTurn(for: context), context: context)
        turns.append(turn)
        return turn
    }

    private func generatorForCurrentItem(_ item: Item) -> String {
        graph.skill(item.skillId)?.generator ?? skill.generator
    }

    private func nextItem() {
        cursor += 1; resetItemState()
        let count: Int
        switch phase {
        case .warmUp: count = warmUpItems.count
        case .practice: count = practiceItems.count
        case .doItAlone: count = checkItems.count
        default: return
        }
        if cursor >= count { advanceFrom(phase) }
    }

    // MARK: Close

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private func finishSession() -> SessionPhase {
        let passed = checkCorrect >= skill.doItAlone.required && !checkItems.isEmpty
        let total = practiceItems.count + checkItems.count
        var record = profile.records[skill.id] ?? SkillRecord(state: .current)
        record.lastCheck = now()
        record.shaky = !passed
        if passed, record.state == .current || record.state == .notChecked { record.state = .passedAlone }
        profile.records[skill.id] = record
        // Passing adds a tiny next step: skills whose prerequisites are now all passed become current tomorrow.
        // A skill with no record stays "not checked yet" until then; it is never shown as passed.
        if passed {
            for next in graph.skills where profile.records[next.id] == nil && !next.prerequisites.isEmpty
                && next.prerequisites.allSatisfy({ profile.records[$0]?.state.countsAsPassed ?? false }) {
                profile.records[next.id] = SkillRecord(state: .current)
            }
        }
        // Finishing the day counts, whatever the check said. A miss costs no streak.
        let day = Self.dayKey(now())
        if profile.lastStreakDay != day { profile.streak += 1; profile.lastStreakDay = day }
        let sentence = passed
            ? "\(firstTry) of \(total), passed \(skill.parentName) on their own."
            : "\(firstTry) of \(total), still working on \(skill.parentName)."
        summary = SessionSummary(firstTryCorrect: firstTry, totalItems: total, passedAlone: passed, parentSentence: sentence, streak: profile.streak)
        return .close
    }
}

extension ChildProfile {
    /// A later cold-recall check. Passing it makes a skill mastered; failing it moves the skill back to
    /// current, without anything being lost.
    public mutating func recordColdRecall(skillId: String, correct: Bool, at date: Date = Date()) {
        guard var record = records[skillId], record.state.countsAsPassed else { return }
        record.state = correct ? .mastered : .current
        record.lastCheck = date
        records[skillId] = record
    }
}
