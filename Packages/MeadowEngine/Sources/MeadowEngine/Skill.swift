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
}

/// The states a skill can be in for one child. `notChecked` is its own state and never counts as passed.
public enum SkillState: String, Codable, Equatable {
    case notChecked, locked, current, passedAlone, mastered, inReview
    public var countsAsPassed: Bool { self == .passedAlone || self == .mastered || self == .inReview }
}

public struct SkillRecord: Codable, Equatable {
    public var state: SkillState
    public var lastCheck: Date?
    public var reviewDue: Date?
    /// True after a missed do-it-alone check, so the next session teaches again before practice.
    public var shaky: Bool

    public init(state: SkillState, lastCheck: Date? = nil, reviewDue: Date? = nil, shaky: Bool = false) {
        self.state = state; self.lastCheck = lastCheck; self.reviewDue = reviewDue; self.shaky = shaky
    }

    // Older stored profiles have no `shaky` key.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = try c.decode(SkillState.self, forKey: .state)
        lastCheck = try c.decodeIfPresent(Date.self, forKey: .lastCheck)
        reviewDue = try c.decodeIfPresent(Date.self, forKey: .reviewDue)
        shaky = try c.decodeIfPresent(Bool.self, forKey: .shaky) ?? false
    }
}

/// One child's local profile. Synthetic data only in v0; nothing leaves the device.
public struct ChildProfile: Codable, Equatable {
    public var nickname: String
    public var records: [String: SkillRecord]
    public var streak: Int
    /// The calendar day the streak last counted, so finishing twice in one day counts once.
    public var lastStreakDay: String?
    public init(nickname: String, records: [String: SkillRecord] = [:], streak: Int = 0, lastStreakDay: String? = nil) {
        self.nickname = nickname; self.records = records; self.streak = streak; self.lastStreakDay = lastStreakDay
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

    /// The state to show for a skill. A skill with no record is `notChecked` unless a prerequisite
    /// is known to be unmet, in which case it is `locked`. Unchecked skills are never shown as passed.
    public func state(of id: String, in profile: ChildProfile) -> SkillState {
        guard let skill = byId[id] else { return .notChecked }
        if let record = profile.records[id] { return record.state }
        let prereqsPassed = skill.prerequisites.allSatisfy { profile.records[$0]?.state.countsAsPassed ?? false }
        if !skill.prerequisites.isEmpty && !prereqsPassed { return .locked }
        return .notChecked
    }

    /// The skill to practice today: the first skill, in graph order, that is `current`.
    public func todaySkill(for profile: ChildProfile) -> Skill? {
        skills.first { state(of: $0.id, in: profile) == .current }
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
