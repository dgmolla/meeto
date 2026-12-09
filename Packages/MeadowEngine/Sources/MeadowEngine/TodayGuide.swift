import Foundation

/// What a grown-up sees for one kid on the Today tab: how the day stands, the one thing worth doing, and what to say.
/// Plain words only: never a score, never a comparison, never about a mistake.
public struct TodayGuide: Equatable {
    /// The one thing for the grown-up to do. Nil when there is nothing to do, so the card does not invent a chore.
    public let action: String?
    /// A sentence the grown-up could say to the kid, fixed text from `ParentScripts`.
    public let say: String?
    /// How to help with the skill the kid practices today, from the skill map. Nil once the day is done or resting.
    public let tip: String?
    /// The skill the tip is about, in the grown-up's words.
    public let tipSkill: String?
}

public extension ChildProfile {
    func todayGuide(graph: SkillGraph?, now: Date) -> TodayGuide {
        let skill = graph?.todaySkill(for: self, now: now)
        let tip = skill?.parentTip
        switch loopStatus(now: now) {
        case .notSetUp:
            return TodayGuide(action: placement == nil ? "Let \(nickname) try \u{201C}let\u{2019}s see where you are\u{201D} on their own screen." : "Set up a daily plan in Plan, so you hear when \(nickname) finishes.",
                              say: nil, tip: nil, tipSkill: nil)
        case .waiting:
            return TodayGuide(action: "Nothing to do yet. Sit nearby when \(nickname) starts, and let them do the work.",
                              say: ParentScripts.start, tip: tip, tipSkill: tip == nil ? nil : skill?.parentName)
        case .done:
            return TodayGuide(action: "Nothing to do. Notice that \(nickname) finished.", say: ParentScripts.warm[0], tip: nil, tipSkill: nil)
        case .restDay, .movedToTomorrow:
            return TodayGuide(action: nil, say: nil, tip: nil, tipSkill: nil)
        case .missed(let card):
            return TodayGuide(action: "Choose Nudge, Rest day, Move to tomorrow or Shorter today on \(nickname)\u{2019}s page.",
                              say: card.script, tip: tip, tipSkill: tip == nil ? nil : skill?.parentName)
        case .adjust(let suggestion):
            return TodayGuide(action: "Make the goal smaller for a week, or pick a new time, on \(nickname)\u{2019}s page.",
                              say: suggestion.script, tip: tip, tipSkill: tip == nil ? nil : skill?.parentName)
        }
    }
}
