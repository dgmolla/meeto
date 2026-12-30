import Foundation

/// One finished session, kept for the parent's reports. The duration is measured for the grown-up only:
/// the kid never sees a clock (docs/product/engagement-vs-rigor.md).
public struct SessionLogEntry: Codable, Equatable {
    public var day: String
    public var skillId: String
    public var minutes: Int
    public var problems: Int
    public var firstTry: Int
    public var passedAlone: Bool
    /// Names this one session on every device: random for a new one, made from its words for one stored before this field.
    public var uid: String
    /// Its place among its day's sessions, set by `ChildProfile.logSession`; nil for one stored before this field.
    public var placeInDay: Int?
    public init(day: String, skillId: String, minutes: Int, problems: Int, firstTry: Int, passedAlone: Bool, uid: String = UUID().uuidString,
                placeInDay: Int? = nil) {
        self.day = day; self.skillId = skillId; self.minutes = minutes; self.problems = problems; self.firstTry = firstTry; self.passedAlone = passedAlone
        self.uid = uid; self.placeInDay = placeInDay
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(String.self, forKey: .day)
        skillId = try c.decode(String.self, forKey: .skillId)
        minutes = try c.decode(Int.self, forKey: .minutes)
        problems = try c.decode(Int.self, forKey: .problems)
        firstTry = try c.decode(Int.self, forKey: .firstTry)
        passedAlone = try c.decode(Bool.self, forKey: .passedAlone)
        uid = try c.decodeIfPresent(String.self, forKey: .uid)
            ?? LegacyName.of("session/\(day)/\(skillId)/\(minutes)-\(problems)-\(firstTry)-\(passedAlone)")
        placeInDay = try c.decodeIfPresent(Int.self, forKey: .placeInDay)
    }
}

extension ChildProfile {
    /// Adds a finished session after every other one of its day, and keeps the newest 200.
    public mutating func logSession(_ entry: SessionLogEntry) {
        var entry = entry
        entry.placeInDay = sessionLog.nextPlace(on: entry.day)
        sessionLog.append(entry)
        if sessionLog.count > 200 { sessionLog.removeFirst(sessionLog.count - 200) }
    }
}

/// The Sunday report, in plain words, computed on the device (docs/lesson-plans/accountability.md, mockup 09).
public struct WeeklyReport: Equatable {
    public let name: String
    public let week: [WeekDay]
    public let dayMinutes: [DayMinutes]
    public let daysDone: Int
    public let restDays: Int
    public let practiced: [String]
    public let minutesPerDay: Int?
    public let passedAlone: [String]
    public let shaky: [String]
    public let thisWeek: String
    public let next: String
    /// One specific, effort-based thing for the parent to say. Never about a wrong answer.
    public let praise: String
    /// `ChildProfile.recheckGain`: nil until a re-check has been done.
    public let recheckGain: Int?

    public init(profile: ChildProfile, graph: SkillGraph, now: Date) {
        name = profile.nickname
        recheckGain = profile.recheckGain
        week = profile.rewards.week(today: now)
        dayMinutes = DayMinutes.week(profile: profile, now: now)
        let keys = Set(Self.lastSevenDayKeys(now))
        daysDone = Set(profile.rewards.finishedDays).intersection(keys).count
        restDays = Set(profile.rewards.restDays).intersection(keys).count
        let log = profile.sessionLog.filter { keys.contains($0.day) }
        func names(_ ids: [String]) -> [String] {
            var seen = Set<String>()
            return ids.filter { seen.insert($0).inserted }.compactMap { graph.skill($0)?.parentName }
        }
        practiced = names(log.map(\.skillId))
        passedAlone = names(log.filter(\.passedAlone).map(\.skillId))
        let days = Set(log.map(\.day)).count
        minutesPerDay = days == 0 ? nil : max(1, Int((Double(log.map(\.minutes).reduce(0, +)) / Double(days)).rounded()))
        shaky = graph.skills.filter { s in
            guard let r = profile.records[s.id] else { return false }
            return (r.state == .current && (r.shaky || r.missedChecks > 0)) || (r.state == .current && r.reviewCount == 0 && r.shaky)
        }.map(\.parentName)
        let upcoming = graph.skills.filter { profile.records[$0.id]?.state == .current }.map(\.parentName)
        thisWeek = practiced.isEmpty ? "A fresh week." : "This week: " + Self.join(practiced) + "."
        next = upcoming.isEmpty ? "Next: reviewing what is solid." : "Next: " + Self.join(Array(upcoming.prefix(2))) + "."
        // Something to praise, from what actually happened: effort first.
        if let passed = passedAlone.first {
            praise = "You did \(passed) on your own this week."
        } else if let hard = shaky.first, daysDone > 0 {
            praise = "You kept going when \(hard) got tricky."
        } else if profile.rewards.streak(today: now) >= 3 {
            praise = "You kept coming back, \(profile.rewards.streak(today: now)) days in a row."
        } else if daysDone > 0 {
            praise = "You showed up and finished. That is the hard part."
        } else {
            praise = "A new week is a fresh start. One short session is all it takes."
        }
    }

    /// The week as plain text a grown-up can send on. It never holds the nickname: the kid is "my child", so a message
    /// that leaves the device names nobody. Built from this report's own fields, never from the profile.
    public var shareText: String {
        var lines = ["My child's week with Meadow"]
        lines.append("Done on \(daysDone) \(daysDone == 1 ? "day" : "days")" + (restDays > 0 ? ", \(restDays) rest \(restDays == 1 ? "day" : "days")." : "."))
        if let m = minutesPerDay { lines.append("About \(m) \(m == 1 ? "minute" : "minutes") a day.") }
        if !practiced.isEmpty { lines.append("Practiced: " + practiced.joined(separator: ", ") + ".") }
        if !passedAlone.isEmpty { lines.append("Done on their own: " + passedAlone.joined(separator: ", ") + ".") }
        if !shaky.isEmpty { lines.append("Needs more practice: " + shaky.joined(separator: ", ") + ".") }
        if let gain = recheckGain {
            lines.append(gain > 0 ? "Re-check: \(gain) more \(gain == 1 ? "skill" : "skills") on their own than at the start."
                                  : "Re-check: about the same as at the start. Daily practice is still adding up.")
        }
        lines.append(next)
        return lines.joined(separator: "\n")
    }

    static func lastSevenDayKeys(_ now: Date) -> [String] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: now) }.map(Rewards.dayKey)
    }

    static func join(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        default: return items.dropLast().joined(separator: ", ") + " and " + items.last!
        }
    }

    /// The report is surfaced on Sundays and always reachable.
    public static func isReportDay(_ now: Date) -> Bool { Calendar.current.component(.weekday, from: now) == 1 }
}

/// How the kid's frontier compares with where the age guess would start them. For the parent only.
/// A placeholder proxy, not a curriculum claim: the skill map has no grade levels (skill-map.md).
public enum LevelComparison: Equatable { case below, near, ahead, unknown }

/// The monthly conference view, computed on the device.
public struct MonthlyReport: Equatable {
    public let name: String
    public let level: LevelComparison
    public let startedOn: String?
    public let startedWith: [String]
    public let nowOn: String?
    public let passedNow: Int
    public let passedAtStart: Int
    /// What the month page says about the start and now, shared with the Progress tab so the two never disagree.
    public let since: SinceStart
    /// The same check, run again, once four weeks have passed. Offered as an entry point, never called a test.
    public let recheckAvailable: Bool
    public let recheckGain: Int?
    public let planNextMonth: [String]
    public let talkAbout: String

    /// Placeholder: the re-check is offered after four weeks.
    public static let recheckAfterDays = 28

    public init(profile: ChildProfile, graph: SkillGraph, now: Date) {
        name = profile.nickname
        let placement = profile.placement
        startedOn = placement?.startSkillId.flatMap { graph.skill($0)?.parentName }
        startedWith = (placement?.shown ?? []).compactMap { graph.skill($0)?.parentName }
        passedAtStart = placement?.shown.count ?? 0
        since = SinceStart(profile: profile, graph: graph, now: now)
        passedNow = graph.skills.filter { graph.state(of: $0.id, in: profile, now: now).countsAsPassed }.count
        let today = graph.todaySkill(for: profile, now: now)
        nowOn = today?.parentName
        if let index = today.flatMap({ t in graph.skills.firstIndex { $0.id == t.id } }) {
            let expected = PlacementEngine.startIndex(ageGuess: profile.ageGuess, skillCount: graph.skills.count)
            level = profile.ageGuess == nil ? .unknown : (index + 1 < expected ? .below : (index > expected + 1 ? .ahead : .near))
        } else { level = .unknown }
        if let placed = placement?.date, let days = Calendar.current.dateComponents([.day], from: placed, to: now).day {
            recheckAvailable = days >= Self.recheckAfterDays
        } else { recheckAvailable = false }
        recheckGain = profile.recheckGain
        planNextMonth = graph.skills.filter { s in
            let st = graph.state(of: s.id, in: profile, now: now)
            return st == .current || st == .notChecked
        }.prefix(3).map(\.parentName)
        // Days with no session and no rest day, in the last two weeks and after the first finished day.
        let finished = Set(profile.rewards.finishedDays), rest = Set(profile.rewards.restDays)
        let first = profile.rewards.finishedDays.compactMap { Rewards.date(fromDayKey: $0) }.min()
        let missed = (1...14).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: now) }.filter { day in
            guard let first, Calendar.current.startOfDay(for: day) > Calendar.current.startOfDay(for: first) else { return false }
            let k = Rewards.dayKey(day); return !finished.contains(k) && !rest.contains(k)
        }.count
        talkAbout = missed >= 2
            ? "\(missed) days were missed. Would a different time of day help?"
            : "Ask what felt easy this month, and what felt tricky."
    }
}

extension ChildProfile {
    /// Skills the kid did alone at the re-check that the first check had neither shown nor inferred; nil until a re-check.
    /// Each walk shows only the skills it asked and infers the ones beneath them, so comparing shown counts would lose every
    /// skill one walk showed and the other only inferred, and a kid who learned two skills could read zero. A skill the
    /// re-check did not reach, or missed, takes nothing away, so the gain is never below zero (the reports show no drop).
    public var recheckGain: Int? {
        guard let placement, let recheck else { return nil }
        return Set(recheck.shown).subtracting(placement.shown + placement.inferred).count
    }
}
