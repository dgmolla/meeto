import Foundation

/// What "let's see where you are" found, per docs/lesson-plans/placement.md.
/// Shown skills were done alone. Inferred skills are ancestors of a Shown skill: likely known, not passed.
/// Everything else is unverified: never counted as passed.
public struct PlacementResult: Codable, Equatable {
    public var shown: [String]
    public var inferred: [String]
    public var unverified: [String]
    /// The one skill the kid starts on. Nil when everything was shown.
    public var startSkillId: String?
    /// True when the start is below where the age guess would put a kid, so the parent gets the explanation.
    public var startedBelowAgeGuess: Bool
    public var ageGuess: Int?
    public var date: Date
    public init(shown: [String], inferred: [String], unverified: [String], startSkillId: String?, startedBelowAgeGuess: Bool, ageGuess: Int?, date: Date) {
        self.shown = shown; self.inferred = inferred; self.unverified = unverified; self.startSkillId = startSkillId
        self.startedBelowAgeGuess = startedBelowAgeGuess; self.ageGuess = ageGuess; self.date = date
    }
}

/// The plain summary a grown-up sees after placement.
public struct PlacementSummary: Equatable {
    public let canDoAlone: [String]
    public let likelyKnown: [String]
    public let notCheckedYet: [String]
    public let startingOn: String?
    /// Shown only when the start is below the age guess. The wording is a placeholder, to be tested in the parent interviews.
    public let belowAgeNote: String?

    public init(result: PlacementResult, graph: SkillGraph) {
        func names(_ ids: [String]) -> [String] { ids.compactMap { graph.skill($0)?.parentName } }
        canDoAlone = names(result.shown)
        likelyKnown = names(result.inferred)
        notCheckedYet = names(result.unverified)
        startingOn = result.startSkillId.flatMap { graph.skill($0)?.parentName }
        belowAgeNote = result.startedBelowAgeGuess
            ? "Starting here on purpose. The first week is meant to be mostly success, and the plan moves forward sooner if it is too easy."
            : nil
    }
}

/// "Let's see where you are": a short adaptive check, never called a test.
/// Start near the age guess, drop to a prerequisite on a miss, climb a little when solid, stop when the floor is known.
/// No hints, no teaching, no red marks. A wrong answer is never marked: the next item just changes. `submit` says whether an answer was right so the app can chime for a right one (the captain's choice for the check and placement).
/// Item counts and the start table are placeholders, tuned in the pilot. The stopping rule is an open question in placement.md.
public final class PlacementEngine {
    public struct Config {
        /// Items per probed skill, and how many must be right for the skill to count as solid. Placeholders.
        public var itemsPerProbe = 2
        public var solidNeeded = 2
        /// A hard stop so the check stays short (about 8-15 minutes). Placeholder.
        public var maxItems = 16
        public init() {}
    }

    public private(set) var currentItem: Item?
    public private(set) var isFinished = false
    public private(set) var itemsAnswered = 0
    public private(set) var result: PlacementResult?

    private let graph: SkillGraph
    private let config: Config
    private let seed: UInt64
    private let ageGuess: Int?
    private let now: () -> Date

    private var shown: Set<String> = []
    private var failed: [String] = []
    private var probed: Set<String> = []
    private var probeSkill: Skill?
    private var probeItems: [Item] = []
    private var probeIndex = 0
    private var probeCorrect = 0
    private var probeCount = 0

    /// `startSkillId` replaces the age guess's start when the map still has that skill; the age guess still decides `startedBelowAgeGuess`.
    public init(graph: SkillGraph, ageGuess: Int?, startingAt startSkillId: String? = nil, config: Config = Config(), seed: UInt64, now: @escaping () -> Date = Date.init) throws {
        self.graph = graph; self.config = config; self.seed = seed; self.ageGuess = ageGuess; self.now = now
        let start = startSkillId.flatMap(graph.skill) ?? graph.skills[Self.startIndex(ageGuess: ageGuess, skillCount: graph.skills.count)]
        try beginProbe(start)
    }

    /// "Let's see how far you've come": the same walk, started on the skill the first check started the kid on.
    /// From the age guess, a behind kid would miss the start again. After a miss the walk only drops to the missed skill's
    /// prerequisites and never climbs, so a skill learned since on another branch, such as Compare, is never reached.
    /// From the first check's start the walk climbs to those skills before any miss.
    public static func recheck(of profile: ChildProfile, graph: SkillGraph, config: Config = Config(), seed: UInt64, now: @escaping () -> Date = Date.init) throws -> PlacementEngine {
        try PlacementEngine(graph: graph, ageGuess: profile.ageGuess, startingAt: profile.placement?.startSkillId, config: config, seed: seed, now: now)
    }

    /// Placeholder map from the age guess to where to start, in graph order. It starts low on purpose
    /// (Kumon-style): the kid should meet success first. Tuned in the pilot.
    public static func startIndex(ageGuess: Int?, skillCount: Int) -> Int {
        let table: [Int: Int] = [4: 0, 5: 0, 6: 2, 7: 4, 8: 6, 9: 8, 10: 10, 11: 11, 12: 12, 13: 12]
        let index = ageGuess.map { table[$0] ?? ($0 < 4 ? 0 : 12) } ?? 4
        return min(index, max(skillCount - 1, 0))
    }

    /// How far along, for the filling seed. Not a count the kid sees and not a clock.
    public var progress: Double { min(Double(itemsAnswered) / Double(config.maxItems), 1) }

    /// Records an answer and says whether it was right, so the app can play its success chime for a right one. Nothing else changes: grading, the
    /// next probe and the result are the same whatever the app does with the answer.
    @discardableResult
    public func submit(_ answer: Answer) throws -> Bool {
        guard !isFinished, let item = currentItem else { throw EngineError.invalidPhase }
        itemsAnswered += 1
        let right = item.check(answer)
        if right { probeCorrect += 1 }
        probeIndex += 1
        if probeIndex < probeItems.count, itemsAnswered < config.maxItems {
            currentItem = probeItems[probeIndex]
            return right
        }
        try finishProbe()
        return right
    }

    // MARK: Procedure

    private var known: Set<String> { shown.union(ancestors(of: shown)) }

    private func ancestors(of ids: Set<String>) -> Set<String> {
        var seen = Set<String>()
        func visit(_ id: String) { for p in graph.skill(id)?.prerequisites ?? [] where !seen.contains(p) { seen.insert(p); visit(p) } }
        for id in ids { visit(id) }
        return seen
    }

    private func beginProbe(_ skill: Skill) throws {
        probed.insert(skill.id)
        probeSkill = skill; probeIndex = 0; probeCorrect = 0; probeCount += 1
        var items: [Item] = []
        var seen = Set<String>()
        var attempt: UInt64 = 0
        while items.count < config.itemsPerProbe {
            let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: 200 + items.count, seed: seed &+ UInt64(probeCount) &* 977 &+ attempt &* 104_729)
            attempt += 1
            if seen.insert(item.equation).inserted || attempt > 50 { items.append(item) }
        }
        probeItems = items
        currentItem = items[0]
    }

    private func finishProbe() throws {
        guard let skill = probeSkill else { return }
        if probeCorrect >= config.solidNeeded { shown.insert(skill.id) } else { failed.append(skill.id) }
        if itemsAnswered >= config.maxItems { finish(); return }
        if let next = nextProbe() { try beginProbe(next) } else { finish() }
    }

    /// 1. After a miss, drop to the first prerequisite not yet known or tried.
    /// 2. With no miss yet, climb to the first untried skill whose prerequisites are all known.
    /// 3. Otherwise the floor is known and placement stops.
    private func nextProbe() -> Skill? {
        let known = self.known
        for id in failed {
            guard let skill = graph.skill(id) else { continue }
            if let prereq = skill.prerequisites.first(where: { !known.contains($0) && !probed.contains($0) }) { return graph.skill(prereq) }
        }
        if failed.isEmpty {
            return graph.skills.first { !probed.contains($0.id) && !known.contains($0.id) && $0.prerequisites.allSatisfy { known.contains($0) } }
        }
        return nil
    }

    private func finish() {
        isFinished = true; currentItem = nil
        let when = now()
        let known = self.known
        var records: [String: SkillRecord] = [:]
        for skill in graph.skills {
            if shown.contains(skill.id) {
                records[skill.id] = SkillRecord(state: .passedAlone, lastCheck: when,
                                                reviewDue: Calendar.current.date(byAdding: .day, value: ReviewSchedule.intervalsInDays[0], to: when))
            } else if known.contains(skill.id) {
                records[skill.id] = SkillRecord(state: .inferred)
            }
        }
        // Current: not yet done alone, with every prerequisite shown or inferred.
        for skill in graph.skills where records[skill.id] == nil && skill.prerequisites.allSatisfy({ known.contains($0) }) {
            records[skill.id] = SkillRecord(state: .current)
        }
        let start = graph.skills.first { records[$0.id]?.state == .current }
        let startIndex = start.flatMap { s in graph.skills.firstIndex { $0.id == s.id } }
        let ageIndex = Self.startIndex(ageGuess: ageGuess, skillCount: graph.skills.count)
        result = PlacementResult(
            shown: graph.skills.filter { shown.contains($0.id) }.map(\.id),
            inferred: graph.skills.filter { records[$0.id]?.state == .inferred }.map(\.id),
            unverified: graph.skills.filter { records[$0.id] == nil }.map(\.id),
            startSkillId: start?.id,
            startedBelowAgeGuess: startIndex.map { $0 < ageIndex } ?? false,
            ageGuess: ageGuess, date: when)
        placedRecords = records
    }

    /// The skill records placement produced, to merge into the kid's profile.
    public private(set) var placedRecords: [String: SkillRecord] = [:]

    /// Applies the result to a profile: records, the placement result, nothing else.
    public func apply(to profile: inout ChildProfile) {
        guard isFinished, let result else { return }
        profile.records = placedRecords
        profile.placement = result
    }
}
