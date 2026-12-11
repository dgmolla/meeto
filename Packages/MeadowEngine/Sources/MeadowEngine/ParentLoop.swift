import Foundation

/// The parent loop, on this device only (docs/lesson-plans/accountability.md, mockup 08).
/// Pure logic with an injected clock: setup, the quiet done summary, the miss card with four actions, the
/// two-misses adjustment suggestion, the one-alert-a-day budget, and when reminders may fire.
/// Times, counts and wording are a design proposal and placeholders, tuned in the pilot.
public struct TimeOfDay: Codable, Equatable {
    public var hour: Int
    public var minute: Int
    public init(_ hour: Int, _ minute: Int = 0) { self.hour = hour; self.minute = minute }
    public var minutes: Int { hour * 60 + minute }
    public func on(_ day: Date) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }
}

/// What the grown-up sets once and can edit. The goal is one session a day.
public struct ParentPlan: Codable, Equatable {
    /// The deadline: if the day's session is not done by then, the parent hears once.
    public var deadline = TimeOfDay(19, 0)
    /// Quiet hours: no reminder or alert fires inside them. They can cross midnight.
    public var quietStart = TimeOfDay(21, 0)
    public var quietEnd = TimeOfDay(7, 0)
    /// When the kid's friendly reminder fires, after school. Only the kid hears it.
    public var reminder = TimeOfDay(15, 30)
    /// A real-world reward the parent promises, in their words. Optional.
    public var reward = ""
    public static let maxRewardLength = 60
    public init() {}

    public func isQuiet(_ date: Date) -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let s = quietStart.minutes, e = quietEnd.minutes
        if s == e { return false }
        return s < e ? (m >= s && m < e) : (m >= s || m < e)
    }

    /// The first moment at or after `date` that is not inside quiet hours.
    public func outOfQuiet(_ date: Date) -> Date {
        guard isQuiet(date) else { return date }
        let end = quietEnd.on(date)
        if end > date { return end }
        return Calendar.current.date(byAdding: .day, value: 1, to: end) ?? date
    }
}

/// One moment of the plan's day, for the grown-up's timeline.
public struct DayStep: Equatable {
    /// Declared in the order a tie is listed: at the minute quiet hours start, a reminder or alert is already held, so
    /// it comes after the start.
    public enum Event: Int, Equatable { case quietEnds, quietStarts, reminder, deadline }
    public var event: Event
    public var time: TimeOfDay
}

extension ParentPlan {
    /// The plan as one day in clock order. Equal quiet start and end mean no quiet hours (as `isQuiet` reads them), so
    /// neither is listed. A tie follows `DayStep.Event`'s order.
    public var dayTimeline: [DayStep] {
        var steps = [DayStep(event: .reminder, time: reminder), DayStep(event: .deadline, time: deadline)]
        if quietStart.minutes != quietEnd.minutes {
            steps.append(DayStep(event: .quietEnds, time: quietEnd))
            steps.append(DayStep(event: .quietStarts, time: quietStart))
        }
        return steps.sorted { ($0.time.minutes, $0.event.rawValue) < ($1.time.minutes, $1.event.rawValue) }
    }
}

public enum MissAction: String, Codable, Equatable, CaseIterable {
    case nudge, restDay, moveToTomorrow, shorterToday
}

public enum LoopStatus: Equatable {
    case notSetUp
    /// Done: the quiet summary for the parent, from the session's one-sentence close.
    case done(sentence: String)
    case restDay
    case movedToTomorrow
    case waiting(deadline: Date)
    /// The deadline passed and the day is not done: one alert with four actions.
    case missed(MissCard)
    /// The second miss in a row: adjust the goal instead of another alert that reads like the first.
    case adjust(AdjustSuggestion)
}

public struct MissCard: Equatable {
    public let text: String
    public let actions: [MissAction]
    public let script: String
}

public struct AdjustSuggestion: Equatable {
    public let text: String
    public let options: [String]
    public let script: String
}

public enum ParentScripts {
    /// A warm, concrete thing for the parent to say after a finished day. Never about errors.
    public static let warm = ["You stuck with it today. I saw you finish.", "Thank you for finishing. How did it feel?", "I noticed you kept going. That is the hard part."]
    /// Said before a session starts: an invitation, never a check on the kid.
    public static let start = "Ready when you are. I'll be right here."
    public static let miss = "No big deal. What would make it easier to start today?"
    public static let adjust = "Let's make it easier to start. What time feels best?"
}

/// Everything the loop remembers for one kid, on the device.
public struct LoopState: Codable, Equatable {
    public var plan = ParentPlan()
    public var setUp = false
    /// Days with no session, no rest day and no move: the misses. Reconciled when the app opens.
    public var missedDays: [String] = []
    public var lastReconciledDay: String?
    /// What the grown-up did about a day.
    public var resolutions: [String: MissAction] = [:]
    /// The one alert a day budget: the day an alert last fired.
    public var alertedDay: String?
    /// The latest finished day's one-sentence close.
    public var lastDoneDay: String?
    public var lastDoneSentence: String?
    /// "Make the goal smaller for a week": shorter sessions through this day.
    public var smallerGoalThrough: String?
    /// The day the quiet "finished" note was sent, so it goes out once.
    public var doneNotedDay: String?
    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plan = try c.decodeIfPresent(ParentPlan.self, forKey: .plan) ?? ParentPlan()
        setUp = try c.decodeIfPresent(Bool.self, forKey: .setUp) ?? false
        missedDays = try c.decodeIfPresent([String].self, forKey: .missedDays) ?? []
        lastReconciledDay = try c.decodeIfPresent(String.self, forKey: .lastReconciledDay)
        resolutions = try c.decodeIfPresent([String: MissAction].self, forKey: .resolutions) ?? [:]
        alertedDay = try c.decodeIfPresent(String.self, forKey: .alertedDay)
        lastDoneDay = try c.decodeIfPresent(String.self, forKey: .lastDoneDay)
        lastDoneSentence = try c.decodeIfPresent(String.self, forKey: .lastDoneSentence)
        smallerGoalThrough = try c.decodeIfPresent(String.self, forKey: .smallerGoalThrough)
        doneNotedDay = try c.decodeIfPresent(String.self, forKey: .doneNotedDay)
    }
}

/// What a nudge asks the device to do: a friendly reminder to the kid, at a time that honors quiet hours.
public struct ReminderRequest: Equatable {
    public let fireAt: Date
    public let text: String
}

public extension ChildProfile {
    private func key(_ date: Date) -> String { Rewards.dayKey(date) }
    private func addDays(_ n: Int, _ date: Date) -> Date { Calendar.current.date(byAdding: .day, value: n, to: date) ?? date }

    /// Saving the setup. Days before it are never counted as misses.
    mutating func saveParentPlan(_ plan: ParentPlan, now: Date) {
        var p = plan
        p.reward = String(p.reward.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ParentPlan.maxRewardLength))
        loop.plan = p
        if !loop.setUp { loop.setUp = true; loop.lastReconciledDay = key(addDays(-1, now)) }
    }

    /// Records yesterday's and earlier days: a day with no session, no rest day and no move is a miss.
    mutating func reconcileLoop(now: Date) {
        guard loop.setUp, let last = loop.lastReconciledDay, let lastDate = Rewards.date(fromDayKey: last) else { return }
        let finished = Set(rewards.finishedDays), rest = Set(rewards.restDays)
        var day = addDays(1, lastDate)
        let today = key(now)
        var guardCount = 0
        while key(day) != today, day < now, guardCount < 400 {
            let k = key(day)
            let handled = finished.contains(k) || rest.contains(k) || loop.resolutions[k] == .moveToTomorrow || loop.resolutions[k] == .restDay
            if !handled, !loop.missedDays.contains(k) { loop.missedDays.append(k) }
            loop.lastReconciledDay = k
            day = addDays(1, day); guardCount += 1
        }
    }

    /// Misses in a row ending yesterday.
    fileprivate func missesEndingYesterday(now: Date) -> Int {
        let missed = Set(loop.missedDays)
        var n = 0, d = addDays(-1, now)
        while missed.contains(key(d)), n < 60 { n += 1; d = addDays(-1, d) }
        return n
    }

    /// Where the loop stands right now. Call `reconcileLoop` first.
    func loopStatus(now: Date) -> LoopStatus {
        guard loop.setUp else { return .notSetUp }
        let today = key(now)
        if rewards.finishedDays.contains(today) { return .done(sentence: loop.lastDoneDay == today ? (loop.lastDoneSentence ?? "Done for today.") : "Done for today.") }
        if rewards.restDays.contains(today) || loop.resolutions[today] == .restDay { return .restDay }
        if loop.resolutions[today] == .moveToTomorrow { return .movedToTomorrow }
        let deadline = loop.plan.deadline.on(now)
        if now < deadline { return .waiting(deadline: deadline) }
        let name = nickname
        if missesEndingYesterday(now: now) >= 1 {
            return .adjust(AdjustSuggestion(
                text: "\(name) has missed two days in a row. Another reminder probably will not help.",
                options: ["Make the goal smaller for a week", "Pick a new time that works"],
                script: ParentScripts.adjust))
        }
        return .missed(MissCard(text: "\(name) hasn't done today's session yet.", actions: MissAction.allCases, script: ParentScripts.miss))
    }

    /// The grown-up acts on today's miss card. A nudge returns the reminder for the device to schedule.
    @discardableResult
    mutating func applyMissAction(_ action: MissAction, now: Date) -> ReminderRequest? {
        let today = key(now)
        switch action {
        case .nudge:
            loop.resolutions[today] = .nudge
            return ReminderRequest(fireAt: loop.plan.outOfQuiet(now.addingTimeInterval(10)), text: kidReminderText)
        case .restDay:
            rewards.grantRestDay(now); loop.resolutions[today] = .restDay
        case .moveToTomorrow:
            loop.resolutions[today] = .moveToTomorrow
        case .shorterToday:
            loop.resolutions[today] = .shorterToday
        }
        return nil
    }

    /// After two misses: a smaller goal for a week (shorter sessions) or a new deadline.
    mutating func makeGoalSmallerForAWeek(now: Date) { loop.smallerGoalThrough = key(addDays(7, now)) }
    mutating func pickNewDeadline(_ time: TimeOfDay) { loop.plan.deadline = time }

    /// At most one alert a day, and only when action is needed. True once per day while the loop needs the parent.
    mutating func consumeParentAlert(now: Date) -> Bool {
        switch loopStatus(now: now) {
        case .missed, .adjust:
            let today = key(now)
            if loop.alertedDay == today { return false }
            loop.alertedDay = today
            return true
        default: return false
        }
    }

    /// Misses in a row before the deadline `daysAhead` days from now, if nobody opens the app until then: every day from
    /// today on is a miss unless today is already handled, and a handled today ends the run.
    fileprivate func missesBeforeAlert(now: Date, daysAhead: Int) -> Int {
        guard daysAhead > 0 else { return missesEndingYesterday(now: now) }
        let today = key(now)
        let todayHandled = rewards.finishedDays.contains(today) || rewards.restDays.contains(today)
            || loop.resolutions[today] == .moveToTomorrow || loop.resolutions[today] == .restDay
        return todayHandled ? daysAhead - 1 : daysAhead + missesEndingYesterday(now: now)
    }

    /// The words of the one alert for the grown-up. After a second miss in a row it is the gentler adjustment
    /// wording, never a third "not done" that reads like the first two.
    func parentAlertText(now: Date, daysAhead: Int = 0) -> String {
        if missesBeforeAlert(now: now, daysAhead: daysAhead) >= 1 { return "\(nickname) has missed two days in a row. Open Grown-ups for a gentler plan." }
        return "\(nickname) hasn't done today's session yet. Open Grown-ups for what you can do."
    }

    /// The quiet "finished" note, once per day, when the plan is set up and today is done. Nil otherwise.
    mutating func takeDoneNote(now: Date) -> String? {
        let today = key(now)
        guard loop.setUp, loop.lastDoneDay == today, loop.doneNotedDay != today else { return nil }
        loop.doneNotedDay = today
        return doneNoteText
    }

    /// The quiet note for the grown-up when the day is done, from the session's one-sentence close.
    var doneNoteText: String { "\(nickname) finished today. \(loop.lastDoneSentence ?? "")".trimmingCharacters(in: .whitespaces) }

    var kidReminderText: String { "\(nickname), your meadow is ready. A short session, then you're done." }

    /// The next time the kid's friendly reminder should fire: today if it is still ahead and the day is open,
    /// otherwise tomorrow, never inside quiet hours. Nil when the loop is not set up.
    func nextKidReminder(now: Date) -> Date? {
        guard loop.setUp else { return nil }
        let todayOpen = !rewards.finishedDays.contains(key(now)) && !rewards.restDays.contains(key(now))
            && loop.resolutions[key(now)] != .moveToTomorrow && loop.resolutions[key(now)] != .restDay
        var day = now
        if !(todayOpen && loop.plan.reminder.on(now) > now) { day = addDays(1, now) }
        return loop.plan.outOfQuiet(loop.plan.reminder.on(day))
    }

    /// True through the seventh day after "Make the goal smaller for a week".
    func smallerGoalActive(now: Date) -> Bool {
        guard let through = loop.smallerGoalThrough.flatMap({ Rewards.date(fromDayKey: $0) }) else { return false }
        return Calendar.current.startOfDay(for: through) >= Calendar.current.startOfDay(for: now)
    }

    /// The session size for today: shorter after "Shorter today" or during a smaller-goal week.
    func sessionConfig(now: Date) -> SessionConfig {
        var config = SessionConfig()
        let today = key(now)
        let shrunk = loop.resolutions[today] == .shorterToday || smallerGoalActive(now: now)
        if shrunk { config.practiceItems = config.shrunkPracticeItems }
        return config
    }

    /// Called when a session finishes: the quiet done summary comes from the one-sentence close.
    mutating func recordDoneForParent(sentence: String, now: Date) {
        loop.lastDoneDay = key(now); loop.lastDoneSentence = sentence
    }
}
