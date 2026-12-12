import Foundation

/// One piece of a family's data as plain values with a stable id, so any store (CloudKit, a Meadow server) can keep
/// it and two devices can merge it. Nothing here knows how records travel.
public struct FamilyRecord: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable { case kid, plan, stats, reconciled, progress, session, dayFact, sticker, growth, tombstone }

    /// What a grown-up edits about a kid. Fields the app changes by itself live in `StatsBody`, so a session on one
    /// device never re-stamps a rename made on another.
    public struct KidBody: Codable, Equatable {
        public var nickname: String
        public var ageGuess: Int?
    }

    public struct StatsBody: Codable, Equatable {
        public var placement: PlacementResult?
        public var recheck: PlacementResult?
        public var streak: Int
        public var lastStreakDay: String?
        public var answerSeconds: [String: [Double]]
    }

    public struct PlanBody: Codable, Equatable {
        public var plan: ParentPlan
        public var setUp: Bool
        public var smallerGoalThrough: String?
    }

    /// What is known about one calendar day. Finished, rest and resolution only ever turn on in a merge; a miss turns off
    /// once the day is finished, rest or moved.
    public struct DayBody: Codable, Equatable {
        public var finished = false
        public var rest = false
        public var missed = false
        public var resolution: MissAction?
        public var doneSentence: String?
    }

    /// The flower. `total` is finished days that grew it, `days` the finished days it counts, so a day two devices both
    /// counted grows it once.
    public struct GrowthBody: Codable, Equatable {
        public var total: Int
        public var days: [String]
        public var lastBloomDay: String?
    }

    public enum Body: Codable, Equatable {
        case kid(KidBody)
        case plan(PlanBody)
        case stats(StatsBody)
        case reconciled(day: String?)
        case progress(skillId: String, record: SkillRecord)
        case session(SessionLogEntry)
        case dayFact(day: String, DayBody)
        case sticker(EarnedSticker)
        case growth(GrowthBody)
        case tombstone
    }

    public var id: String
    public var kidId: String
    /// When this record last changed on the device that changed it. Later wins where a rule says so.
    public var editedAt: Date
    public var body: Body

    public init(id: String, kidId: String, editedAt: Date, body: Body) {
        self.id = id; self.kidId = kidId; self.editedAt = editedAt; self.body = body
    }

    public var kind: Kind {
        switch body {
        case .kid: return .kid
        case .plan: return .plan
        case .stats: return .stats
        case .reconciled: return .reconciled
        case .progress: return .progress
        case .session: return .session
        case .dayFact: return .dayFact
        case .sticker: return .sticker
        case .growth: return .growth
        case .tombstone: return .tombstone
        }
    }
}

/// What a device last held and sent: the edit times it stamped, and the kids it knows are removed.
public struct FamilyLedger: Codable, Equatable {
    public var records: [String: FamilyRecord] = [:]
    public var removedKids: Set<String> = []
    public init() {}
}

public enum FamilyRecords {
    /// A kid as records. A record that did not change since `previous` keeps its edit time; a changed or new one is
    /// stamped `now`. A plan nobody has set up is stamped as the oldest edit, so it never beats a plan a grown-up set.
    public static func split(_ p: ChildProfile, previous: [String: FamilyRecord] = [:], now: Date) -> [FamilyRecord] {
        let k = p.id
        var out: [FamilyRecord] = []
        func add(_ id: String, _ body: FamilyRecord.Body, unset: Bool = false) {
            let stamp = previous[id].flatMap { $0.body == body ? $0.editedAt : nil } ?? (unset ? .distantPast : now)
            out.append(FamilyRecord(id: id, kidId: k, editedAt: stamp, body: body))
        }
        add("kid/\(k)", .kid(.init(nickname: p.nickname, ageGuess: p.ageGuess)))
        add("stats/\(k)", .stats(.init(placement: p.placement, recheck: p.recheck, streak: p.streak, lastStreakDay: p.lastStreakDay,
                                        answerSeconds: p.answerSeconds)))
        add("plan/\(k)", .plan(.init(plan: p.loop.plan, setUp: p.loop.setUp, smallerGoalThrough: p.loop.smallerGoalThrough)), unset: !p.loop.setUp)
        add("reconciled/\(k)", .reconciled(day: p.loop.lastReconciledDay))
        for (skill, record) in p.records { add("progress/\(k)/\(skill)", .progress(skillId: skill, record: record)) }
        for (entry, n) in zip(p.sessionLog, occurrences(p.sessionLog.map(\.uid))) { add("session/\(k)/\(entry.uid)#\(n)", .session(entry)) }
        for (sticker, n) in zip(p.rewards.stickers, occurrences(p.rewards.stickers.map(\.uid))) { add("sticker/\(k)/\(sticker.uid)#\(n)", .sticker(sticker)) }
        var days = Set(p.rewards.finishedDays).union(p.rewards.restDays).union(p.loop.missedDays).union(p.loop.resolutions.keys)
        if let done = p.loop.lastDoneDay { days.insert(done) }
        for day in days {
            let body = FamilyRecord.DayBody(finished: p.rewards.finishedDays.contains(day), rest: p.rewards.restDays.contains(day),
                                            missed: p.loop.missedDays.contains(day), resolution: p.loop.resolutions[day],
                                            doneSentence: p.loop.lastDoneDay == day ? p.loop.lastDoneSentence : nil)
            add("day/\(k)/\(day)", .dayFact(day: day, body))
        }
        add("growth/\(k)", .growth(.init(total: p.rewards.bloomed * Rewards.flowerStages + p.rewards.flowerStage,
                                         days: p.rewards.finishedDays, lastBloomDay: p.rewards.lastBloomDay)))
        return out
    }

    /// The records to send: new ones and ones whose words differ from `previous`.
    public static func diff(previous: [String: FamilyRecord], current: [FamilyRecord]) -> [FamilyRecord] {
        current.filter { previous[$0.id]?.body != $0.body }
    }

    /// Numbers repeats of one name 0, 1, 2. Only entries stored before they had a random name can repeat, and they stay separate records.
    private static func occurrences(_ keys: [String]) -> [Int] {
        var seen: [String: Int] = [:]
        return keys.map { key in defer { seen[key, default: 0] += 1 }; return seen[key, default: 0] }
    }
}
