import Foundation

public struct DoItAloneSpec: Codable, Equatable {
    /// Number of items in the check. A placeholder: thresholds are tuned in the pilot, not set here.
    public let items: Int
    /// Number of correct, hint-free answers needed to pass. A placeholder, tuned in the pilot.
    public let required: Int
}

/// A skill node. Content data, not code: a lesson is added by adding a node and a generator id.
public struct Skill: Codable, Equatable, Identifiable {
    public let id: String
    public let kidName: String
    public let parentName: String
    public let prerequisites: [String]
    public let itemTypes: [ItemType]
    public let generator: String
    public let doItAlone: DoItAloneSpec
    /// True while the node is part of the draft map, a proposal still to be reviewed.
    public let draft: Bool?
    /// One reviewed line telling a grown-up how to help with this skill at home. Fixed text, never written by a model.
    public let parentTip: String?
}

/// The states a skill can be in for one child. `notChecked` is its own state and never counts as passed.
public enum SkillState: String, Codable, Equatable {
    /// `inferred`: placement saw a harder skill done alone, so this one is likely known. It is never passed
    /// until the kid does its own confirming item alone.
    case notChecked, locked, current, passedAlone, mastered, inReview, inferred
    /// How far along the meadow draws this state: 0 a seed or an unchecked skill, 1 sprout, 2 bud, 3 bloom, 4 bloom with a bee.
    public var growthStage: Int {
        switch self {
        case .locked, .notChecked: return 0
        case .inferred: return 1
        case .current: return 2
        case .passedAlone, .inReview: return 3
        case .mastered: return 4
        }
    }
    public var countsAsPassed: Bool { self == .passedAlone || self == .mastered || self == .inReview }
    /// Planning may rely on an inferred prerequisite, because the confirming items catch a wrong inference.
    public var satisfiesPrerequisite: Bool { countsAsPassed || self == .inferred }
}

public struct SkillRecord: Codable, Equatable {
    public var state: SkillState
    public var lastCheck: Date?
    public var reviewDue: Date?
    /// True after a missed do-it-alone check, so the next session teaches again before practice.
    public var shaky: Bool
    /// How many cold-recall checks the skill has passed in a row. Picks the next review interval.
    public var reviewCount: Int
    /// Do-it-alone checks missed in a row on this skill. Enough misses step the plan back one prerequisite.
    public var missedChecks: Int
    /// How many of a worked example's last steps the child has finished on their own in this skill's teach step: 0 is watching only.
    /// A skill that is taught again starts at this level.
    public var fadeLevel: Int

    public init(state: SkillState, lastCheck: Date? = nil, reviewDue: Date? = nil, shaky: Bool = false, reviewCount: Int = 0, missedChecks: Int = 0, fadeLevel: Int = 0) {
        self.state = state; self.lastCheck = lastCheck; self.reviewDue = reviewDue; self.shaky = shaky
        self.reviewCount = reviewCount; self.missedChecks = missedChecks; self.fadeLevel = fadeLevel
    }

    // Older stored profiles have no `shaky` key.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = try c.decode(SkillState.self, forKey: .state)
        lastCheck = try c.decodeIfPresent(Date.self, forKey: .lastCheck)
        reviewDue = try c.decodeIfPresent(Date.self, forKey: .reviewDue)
        shaky = try c.decodeIfPresent(Bool.self, forKey: .shaky) ?? false
        reviewCount = try c.decodeIfPresent(Int.self, forKey: .reviewCount) ?? 0
        missedChecks = try c.decodeIfPresent(Int.self, forKey: .missedChecks) ?? 0
        fadeLevel = try c.decodeIfPresent(Int.self, forKey: .fadeLevel) ?? 0
    }

    /// A cold-recall result. Passing with no help makes the skill mastered and schedules the next, longer
    /// review. Failing moves it back to current, with nothing lost and nobody punished.
    public mutating func applyColdRecall(success: Bool, at date: Date, intervalsInDays: [Int]) {
        lastCheck = date
        if success {
            state = .mastered; shaky = false; missedChecks = 0
            let days = intervalsInDays.isEmpty ? 3 : intervalsInDays[min(reviewCount + 1, intervalsInDays.count - 1)]   // entry 0 was the wait before the first cold recall
            reviewDue = Calendar.current.date(byAdding: .day, value: days, to: date)
            reviewCount += 1
        } else {
            state = .current; shaky = true; reviewCount = 0; reviewDue = nil
        }
    }
}

/// Spaced-review timing. Placeholders: the real intervals are tuned in the pilot, not guessed here.
public enum ReviewSchedule {
    /// Days until a skill is due again, by how many cold recalls it has passed in a row. The first
    /// entry is the wait before the first cold recall.
    public static let intervalsInDays = [3, 7, 21, 60]
}

/// One child's local profile. Synthetic data only in v0; nothing leaves the device.
public struct ChildProfile: Codable, Equatable, Identifiable {
    public var id: String
    public var nickname: String
    /// The age guess, used only as the starting point for placement and nowhere else.
    public var ageGuess: Int?
    public var records: [String: SkillRecord]
    public var streak: Int
    /// The calendar day the streak last counted, so finishing twice in one day counts once.
    public var lastStreakDay: String?
    /// What "let's see where you are" found, once the kid has done it. Nil for a kid who has not.
    public var placement: PlacementResult?
    /// Stickers, the growing flower, finished days and parent-granted rest days.
    public var rewards: RewardBook
    /// The parent loop for this kid: plan, misses, what the grown-up did. On this device only.
    public var loop: LoopState
    /// Finished sessions, newest last, kept for the parent's weekly and monthly reports.
    public var sessionLog: [SessionLogEntry]
    /// The same check run again after four weeks: a measurement, never a replacement for progress.
    public var recheck: PlacementResult?
    /// How long first-try right answers took, in seconds, newest last, per problem kind. It sets what "usual" means
    /// for the tapped-before-looking rule, and stays on this device.
    public var answerSeconds: [String: [Double]]

    public init(id: String = UUID().uuidString, nickname: String, ageGuess: Int? = nil, records: [String: SkillRecord] = [:], streak: Int = 0, lastStreakDay: String? = nil, placement: PlacementResult? = nil, rewards: RewardBook = RewardBook(), loop: LoopState = LoopState(), sessionLog: [SessionLogEntry] = [], recheck: PlacementResult? = nil, answerSeconds: [String: [Double]] = [:]) {
        self.id = id; self.nickname = nickname; self.ageGuess = ageGuess
        self.records = records; self.streak = streak; self.lastStreakDay = lastStreakDay; self.placement = placement; self.rewards = rewards; self.loop = loop
        self.sessionLog = sessionLog; self.recheck = recheck; self.answerSeconds = answerSeconds
        self.rewards.migrateLegacyStreak(count: streak, lastDay: lastStreakDay)   // a stored run is rebuilt as finished days
    }

    /// A kid needs placement until it has run, unless they already have progress (older profiles).
    public var needsPlacement: Bool { placement == nil && records.isEmpty }

    // Older stored profiles have no id or age guess.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        nickname = try c.decode(String.self, forKey: .nickname)
        ageGuess = try c.decodeIfPresent(Int.self, forKey: .ageGuess)
        records = try c.decodeIfPresent([String: SkillRecord].self, forKey: .records) ?? [:]
        streak = try c.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        lastStreakDay = try c.decodeIfPresent(String.self, forKey: .lastStreakDay)
        placement = try c.decodeIfPresent(PlacementResult.self, forKey: .placement)
        rewards = try c.decodeIfPresent(RewardBook.self, forKey: .rewards) ?? RewardBook()
        rewards.migrateLegacyStreak(count: streak, lastDay: lastStreakDay)
        loop = try c.decodeIfPresent(LoopState.self, forKey: .loop) ?? LoopState()
        sessionLog = try c.decodeIfPresent([SessionLogEntry].self, forKey: .sessionLog) ?? []
        recheck = try c.decodeIfPresent(PlacementResult.self, forKey: .recheck)
        answerSeconds = try c.decodeIfPresent([String: [Double]].self, forKey: .answerSeconds) ?? [:]
    }
}

/// The local child profiles on one device, and which one is active. A kid added here stops at three; a family merged
/// from several devices can hold more (see `adopt`).
/// A child has a profile, not an account. The minimum data is a nickname and an age guess.
public struct ProfileBook: Codable, Equatable {
    /// The MVP lets a grown-up add up to three kids on a device (docs/validation-and-go-to-market.md line 24, MVP scope; docs/product/architecture.md section 2).
    public static let maxProfiles = 3
    /// The age guess range is a placeholder, only a starting guess for placement.
    public static let ageRange = 4...13

    public private(set) var profiles: [ChildProfile]
    public var activeId: String?

    public init(profiles: [ChildProfile] = [], activeId: String? = nil) {
        self.profiles = Array(profiles.prefix(Self.maxProfiles))
        self.activeId = activeId ?? self.profiles.first?.id
    }

    public enum BookError: Error, Equatable { case full, invalidNickname, invalidAge, notFound }

    public var canAdd: Bool { profiles.count < Self.maxProfiles }
    public var active: ChildProfile? { profiles.first { $0.id == activeId } }

    /// A nickname: 1 to 20 characters, trimmed. No other personal data is collected.
    public static func cleanNickname(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t.count > 20 ? nil : t
    }

    @discardableResult
    public mutating func add(nickname: String, ageGuess: Int?, records: [String: SkillRecord] = [:]) throws -> ChildProfile {
        guard canAdd else { throw BookError.full }
        guard let name = Self.cleanNickname(nickname) else { throw BookError.invalidNickname }
        if let age = ageGuess, !Self.ageRange.contains(age) { throw BookError.invalidAge }
        let p = ChildProfile(nickname: name, ageGuess: ageGuess, records: records)
        profiles.append(p)
        if activeId == nil { activeId = p.id }
        return p
    }

    public mutating func remove(id: String) throws {
        guard let i = profiles.firstIndex(where: { $0.id == id }) else { throw BookError.notFound }
        profiles.remove(at: i)
        if activeId == id { activeId = profiles.first?.id }
    }

    public mutating func update(_ profile: ChildProfile) throws {
        guard let i = profiles.firstIndex(where: { $0.id == profile.id }) else { throw BookError.notFound }
        profiles[i] = profile
    }

    /// Replaces the kids without the cap `init` applies: a family merged from two devices may hold more than three, and
    /// the cap there would silently drop a kid and their progress. Only the sync merge calls this.
    mutating func adopt(_ merged: [ChildProfile]) {
        profiles = merged
        if activeId == nil || !merged.contains(where: { $0.id == activeId }) { activeId = merged.first?.id }
    }

    public mutating func select(id: String) throws {
        guard profiles.contains(where: { $0.id == id }) else { throw BookError.notFound }
        activeId = id
    }
}

public struct SkillGraph {
    public let skills: [Skill]
    private let byId: [String: Skill]

    public init(skills: [Skill]) {
        self.skills = skills
        // The first skill wins on a duplicate id; `validate()` reports duplicates instead of crashing.
        self.byId = Dictionary(skills.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Checks content before it is used: unique ids, known prerequisites, and no cycles.
    public func validate() throws {
        var seen = Set<String>()
        for s in skills {
            if !seen.insert(s.id).inserted { throw EngineError.invalidContent("duplicate skill id \(s.id)") }
        }
        for s in skills {
            for p in s.prerequisites where byId[p] == nil { throw EngineError.invalidContent("\(s.id) has unknown prerequisite \(p)") }
        }
        enum Mark { case visiting, done }
        var marks: [String: Mark] = [:]
        func visit(_ id: String) throws {
            if marks[id] == .done { return }
            if marks[id] == .visiting { throw EngineError.invalidContent("prerequisite cycle at \(id)") }
            marks[id] = .visiting
            for p in byId[id]?.prerequisites ?? [] { try visit(p) }
            marks[id] = .done
        }
        for s in skills { try visit(s.id) }
    }

    public static func loadBundled() throws -> SkillGraph {
        guard let url = Bundle.module.url(forResource: "skills", withExtension: "json") else {
            throw EngineError.missingContent("skills.json")
        }
        struct File: Codable { let version: Int; let note: String?; let skills: [Skill] }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        let graph = SkillGraph(skills: file.skills)
        try graph.validate()
        return graph
    }

    public func skill(_ id: String) -> Skill? { byId[id] }

    /// Skills whose flower grew a stage from `before` to `after`. A skill that moved back, such as a bloom set back to a bud, is not one.
    public func grownSkills(from before: ChildProfile, to after: ChildProfile, now: Date = Date()) -> Set<String> {
        Set(skills.map(\.id).filter { state(of: $0, in: after, now: now).growthStage > state(of: $0, in: before, now: now).growthStage })
    }

    /// The state to show for a skill. A skill with no record is `notChecked` unless a prerequisite
    /// is known to be unmet, in which case it is `locked`. Unchecked skills are never shown as passed.
    public func state(of id: String, in profile: ChildProfile, now: Date = Date()) -> SkillState {
        guard let skill = byId[id] else { return .notChecked }
        if let record = profile.records[id] {
            // A passed or mastered skill whose review date has come shows as "in review" (a watered flower).
            if record.state == .passedAlone || record.state == .mastered, let due = record.reviewDue, due <= now { return .inReview }
            return record.state
        }
        let prereqsPassed = skill.prerequisites.allSatisfy { profile.records[$0]?.state.satisfiesPrerequisite ?? false }
        if !skill.prerequisites.isEmpty && !prereqsPassed { return .locked }
        return .notChecked
    }

    /// Skills placement inferred but the kid has not yet done alone, in graph order. Each gets a light
    /// confirming item in the warm-up of the first sessions.
    public func confirmingSkills(for profile: ChildProfile) -> [Skill] {
        skills.filter { profile.records[$0.id]?.state == .inferred }
    }

    /// Passed skills that are due again, most overdue first. A passed skill with no review date yet is due.
    public func dueReviewSkills(for profile: ChildProfile, now: Date = Date()) -> [Skill] {
        let due: [(Skill, Date)] = skills.compactMap { skill in
            guard let record = profile.records[skill.id], record.state.countsAsPassed else { return nil }
            if let when = record.reviewDue { return when <= now ? (skill, when) : nil }
            return (skill, .distantPast)
        }
        return due.enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }.map(\.element.0)
    }

    /// The skill to practice today: the first skill, in graph order, that is `current`. When nothing is
    /// current (everything reachable is passed), the most overdue review skill, so review never runs dry.
    public func todaySkill(for profile: ChildProfile, now: Date = Date()) -> Skill? {
        skills.first { state(of: $0.id, in: profile, now: now) == .current } ?? dueReviewSkills(for: profile, now: now).first
    }
}

public enum EngineError: Error, Equatable {
    case missingContent(String)
    case unknownGenerator(String)
    case invalidContent(String)
    case invalidPhase
}

/// A stand-in for placement in v0 (the doc allows "placement beyond a stub" out of v0).
public enum PlacementStub {
    public static func synthetic(nickname: String = "Maya") -> ChildProfile {
        ChildProfile(nickname: nickname, records: [
            "count20": SkillRecord(state: .passedAlone),
            "parts5": SkillRecord(state: .current),
        ])
    }
}
