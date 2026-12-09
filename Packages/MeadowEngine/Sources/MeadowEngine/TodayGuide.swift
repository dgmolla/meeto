import Foundation

/// What a grown-up sees for one kid on the Today tab: how the day stands, what is open, what to say and how to help.
/// Plain words only: never a score, never a comparison, never about a mistake.
public struct TodayGuide: Equatable {
    /// How to help with the skill the kid practices today, from the skill map, in the grown-up's words for that skill.
    public struct Tip: Equatable { public let skill: String; public let text: String }

    /// The one thing for the grown-up to do. Nil when there is nothing to do, so the card does not invent a chore.
    public var action: String?
    /// A sentence the grown-up could say to the kid, fixed text from `ParentScripts`.
    public var say: String?
    /// True when `say` follows a finished day ("Say something warm") and not a day with something open ("You could say").
    public var sayIsWarm = false
    public var tip: Tip?
    /// Something is open: the card is honey and carries the choices.
    public var isOpen = false
    /// What the grown-up already chose today, so the card shows "Done: ..." and not the same ask again.
    public var taken: MissAction?
    /// The grown-up chose a smaller goal for a week after two misses.
    public var smallerGoal = false
    /// A finished day's one-sentence close and the minutes the sessions took, shown once.
    public var doneSentence: String?
    public var minutes: Int?
}

public extension ChildProfile {
    func todayGuide(graph: SkillGraph?, now: Date) -> TodayGuide {
        let skill = graph?.todaySkill(for: self, now: now)
        let tip = skill?.parentTip.map { TodayGuide.Tip(skill: skill?.parentName ?? "", text: $0) }
        let today = Rewards.dayKey(now)
        var g = TodayGuide()
        switch loopStatus(now: now) {
        case .notSetUp:
            g.action = placement == nil ? "Hand \(nickname) the device and pick \(nickname) on the meadow for \u{201C}let\u{2019}s see where you are\u{201D}."
                                        : "Set up a daily plan in Plan, so you hear when \(nickname) finishes."
        case .waiting:
            g.action = "Nothing to do yet. Sit nearby when \(nickname) starts, and let them do the work."
            g.say = ParentScripts.start; g.tip = tip
        case .done(let sentence):
            g.say = ParentScripts.warm[0]; g.sayIsWarm = true; g.tip = tip
            // Without a sentence kept for today the status falls back to "Done for today.", which only repeats the row's title.
            if loop.lastDoneDay == today { g.doneSentence = sentence }
            let minutes = sessionLog.filter { $0.day == today }.reduce(0) { $0 + $1.minutes }
            g.minutes = minutes > 0 ? minutes : nil
        case .restDay, .movedToTomorrow:
            break
        case .missed(let card):
            g.isOpen = true; g.say = card.script; g.tip = tip
            g.taken = loop.resolutions[today]
            g.action = g.taken == nil ? "Choose one." : nil
        case .adjust(let suggestion):
            g.isOpen = true; g.say = suggestion.script; g.tip = tip
            g.smallerGoal = smallerGoalActive(now: now)
            g.action = g.smallerGoal ? nil : suggestion.text
        }
        return g
    }
}
