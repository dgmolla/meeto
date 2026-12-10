import Foundation

/// One day of the week drawn as a bar. Minutes are measured for the grown-up only; the kid never sees a clock.
public struct DayMinutes: Equatable {
    public let initial: String
    /// The whole weekday name, for VoiceOver.
    public let name: String
    public let minutes: Int
    public let mark: DayMark
    public let isToday: Bool

    /// The last seven days, oldest first, ending today. Minutes are the sum of that day's logged sessions; the mark and
    /// initial come from the reward book so the week reads the same wherever it is drawn.
    public static func week(profile: ChildProfile, now: Date) -> [DayMinutes] {
        let names = Calendar.current.weekdaySymbols
        let marks = profile.rewards.week(today: now)
        return marks.enumerated().compactMap { index, d in
            guard let day = Calendar.current.date(byAdding: .day, value: index - (marks.count - 1), to: now) else { return nil }
            let key = Rewards.dayKey(day)
            let minutes = profile.sessionLog.filter { $0.day == key }.map(\.minutes).reduce(0, +)
            return DayMinutes(initial: d.initial, name: names[Calendar.current.component(.weekday, from: day) - 1], minutes: minutes, mark: d.mark, isToday: d.isToday)
        }
    }
}

/// How a skill reads on the learning path. Only `doneAlone` and `review` mean the kid did it on their own;
/// a skill placement guessed at, and a skill nobody checked, both read `notChecked`.
public enum PathMark: Equatable {
    case doneAlone, review, working, notChecked, later

    public var words: String {
        switch self {
        case .doneAlone: return "Done on their own"
        case .review: return "Coming back to review"
        case .working: return "Working on it"
        case .notChecked: return "Not checked yet"
        case .later: return "Later"
        }
    }
}

public struct PathStep: Equatable, Identifiable {
    public let id: String
    public let name: String
    public let mark: PathMark
}

/// The skills in graph order with an honest mark each. No percentage and no count out of a total: it is where a kid is, not a score.
public enum LearningPath {
    public static func steps(profile: ChildProfile, graph: SkillGraph, now: Date) -> [PathStep] {
        graph.skills.map { s in
            let mark: PathMark
            switch graph.state(of: s.id, in: profile, now: now) {
            case .passedAlone, .mastered: mark = .doneAlone
            case .inReview: mark = .review
            case .current: mark = .working
            case .locked: mark = .later
            case .notChecked, .inferred: mark = .notChecked
            }
            return PathStep(id: s.id, name: s.parentName, mark: mark)
        }
    }
}

/// Skills done on their own at the start and now. Until there is enough time and practice to say something true, it says so
/// and gives no pair of numbers; it never shows a drop or a count that is no longer true.
public enum SinceStart: Equatable {
    case tooEarly
    /// Nothing more on their own than at the start. It gives no count: a skill sent back to practice would make the start's number untrue now.
    case same
    case grew(from: Int, to: Int)

    /// Placeholders, tuned in the pilot: two weeks since placement and five finished days.
    public static let minimumDays = 14
    public static let minimumFinishedDays = 5

    public init(profile: ChildProfile, graph: SkillGraph, now: Date) {
        guard let placement = profile.placement,
              let days = Calendar.current.dateComponents([.day], from: placement.date, to: now).day, days >= Self.minimumDays else { self = .tooEarly; return }
        let since = Calendar.current.startOfDay(for: placement.date)
        let finished = profile.rewards.finishedDays.compactMap { Rewards.date(fromDayKey: $0) }.filter { $0 >= since }.count
        guard finished >= Self.minimumFinishedDays else { self = .tooEarly; return }
        let atStart = placement.shown.count
        let nowCount = graph.skills.filter { graph.state(of: $0.id, in: profile, now: now).countsAsPassed }.count
        self = nowCount > atStart ? .grew(from: atStart, to: nowCount) : .same
    }
}

/// One finished session for the list, newest first.
public struct SessionRow: Equatable {
    public let day: Date
    public let isToday: Bool
    public let skill: String
    public let minutes: Int
    public let passedAlone: Bool

    public static func recent(profile: ChildProfile, graph: SkillGraph, now: Date, limit: Int = 10) -> [SessionRow] {
        let today = Rewards.dayKey(now)
        return profile.sessionLog.reversed().prefix(limit).compactMap { e in
            guard let day = Rewards.date(fromDayKey: e.day), let skill = graph.skill(e.skillId) else { return nil }
            return SessionRow(day: day, isToday: e.day == today, skill: skill.parentName, minutes: e.minutes, passedAlone: e.passedAlone)
        }
    }
}
