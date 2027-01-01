import Foundation
import MeadowEngine

/// Launch arguments used by the UI tests. Nothing here changes behavior in a normal launch.
struct LaunchOptions {
    var resetProfile = false
    var silent = false
    /// `-uitest-familysync`: the iCloud switch drives a stand-in that talks to nothing, since a simulator has no iCloud account (UI tests only).
    var standInSync = false
    /// `-uitest-familyinvite`: a stand-in invite opens once the app is up, since a simulator cannot open a real iCloud share link (UI tests only).
    var standInInvite = false
    /// `-uitest-joinfails`: joining the stand-in invite fails, as it does with no connection (UI tests only).
    var standInJoinFails = false
    /// `-uitest-noinvites`: family invites are off, as in a release build (`FamilyInvites.available`), so a UI test can open an
    /// invite in a build that has them off (UI tests only).
    var noInvites = false
    /// `-uitest-accountlost`: with the stand-in on, the stand-in reports the Apple Account gone a moment after it connects, as CloudKit does on sign-out.
    var standInAccountLost = false
    var seed: UInt64?
    /// `-uitest-noprofiles`: a reset that leaves no profiles, to test adding the first kid.
    var noProfiles = false
    /// `-uitest-skill <id>`: start today's session on this skill, with its prerequisites passed (UI tests only).
    var skillId: String?
    /// `-uitest-profile unchecked`: a profile with no checked skills, to test the meadow's honesty.
    var uncheckedProfile = false
    /// `-uitest-clock-hour <h>`: pretend it is this hour today, for the parent loop (UI tests only).
    var clockHour: Int?
    /// `-uitest-clock-day <yyyy-mm-dd>`: pretend today is this day, at the real time or the pinned hour (UI tests and the App Store capture only).
    var clockDay: PinnedDay?
    /// `-uitest-misses`: Maya has a daily plan and missed the two days before today (UI tests only).
    var twoMisses = false
    /// `-uitest-teach`: the target skill is new, so its session opens with the teach step (UI tests and screenshots only).
    var teach = false
    /// `-uitest-autostart`: begin today's session as soon as the app opens (screenshots only).
    var autostart = false
    /// `-uitest-kids`: Maya plus two more kids, one with a long nickname, so the home kid row has work to do (UI tests and screenshots only).
    var moreKids = false
    /// `-uitest-scroll top|bottom`: open the meadow scrolled to its top or bottom instead of today's flower (UI tests and screenshots only).
    var meadowScroll: String?
    /// `-uitest-grown`: Maya has passed most skills, so the meadow is full of blooms (screenshots and the scroll measurement only).
    var grown = false
    /// `-uitest-passed <n>`: Maya has passed the first n skills, and the next one is today's flower (UI tests and screenshots only).
    var passedCount: Int?
    /// `-uitest-placement`: open "let's see where you are" as soon as the app opens (screenshots only).
    var autoPlacement = false
    /// `-uitest-bees`: show only the guide bee at 26, 52 and 110 pt (screenshots and the bee test only).
    var bees = false
    /// `-uitest-parts`: show only the shared parts (buds bar, bee Help button, kid faces) on the meadow sky (UI tests and screenshots only).
    var parts = false
    /// `-uitest-report`: Maya has a week of finished days, a session log and a placement from a month ago (UI tests only).
    var report = false
    /// `-uitest-streak`: Maya finished the three days before today and not today, so today's session raises the streak (UI tests and screenshots only).
    var streak = false
    /// `-uitest-art`: show only the six flower stages and the twelve stickers (UI tests and screenshots only).
    var art = false
    /// `-uitest-nosteps`: practice never starts a problem as steps, so a flow test that is not about steps answers one tap; a wrong tap that names a place still opens the steps (UI tests only).
    var noSteps = false
    /// `-uitest-fade`: the teach step runs its full faded run of examples; every other UI-test launch (one with `-uitest-reset`) shows the one example to watch, so a flow test that is not about fading taps one button (UI tests only).
    var fade = false
    /// `-uitest-fadelevel <n>`: Maya's record for today's skill already has this fade level (UI tests only).
    var fadeLevel: Int?
    /// `-uitest-walkrate <n>`: a walkthrough's clock runs n times faster (UI tests only). Without it a silent launch runs 40 times faster, so a flow test that only needs the walkthrough to end does not wait out its clips.
    var walkRate: Double?
    /// `-uitest-voiceover`: stand in for VoiceOver running, so no card reads itself (UI tests only).
    var voiceOver = false
    /// `-uitest-cueaudio`: the success cue really plays through the audio session although speech is silenced, so a UI test can see that the file loads and starts (UI tests only).
    var cueAudio = false
    /// `-uitest-hold <seconds>`: how long a right answer is held, so a test can look at the held card before it gives way; a test's tap returns after the real 0.7 s (UI tests only).
    var holdSeconds: Double?
    /// `-uitest-settle <seconds>`: how long a card waits before it reads itself, so a test can tap a right answer before the read starts (UI tests only).
    var settleSeconds: Double?
    /// `-uitest-gatepause <seconds>`: how long three wrong answers pause the grown-ups gate, so a test that reads the paused gate at the largest text
    /// size finishes before the pause ends; on GitHub's runners that read took longer than the real 15 s (UI tests only).
    var gatePauseSeconds: Double?
    /// `-uitest-nolessons`: act as if the bundled lessons did not load, to reach the calm fallback screen (UI tests only).
    var noLessons = false

    /// Test hooks exist only in debug builds: a release build ignores every `-uitest-*` argument.
    static var current: LaunchOptions {
        #if DEBUG
        return parsed
        #else
        return LaunchOptions()
        #endif
    }

    private static var parsed: LaunchOptions {
        let args = ProcessInfo.processInfo.arguments
        var o = LaunchOptions()
        o.resetProfile = args.contains("-uitest-reset")
        o.silent = args.contains("-uitest-silent")
        o.standInSync = args.contains("-uitest-familysync")
        o.standInInvite = args.contains("-uitest-familyinvite")
        o.standInJoinFails = args.contains("-uitest-joinfails")
        o.noInvites = args.contains("-uitest-noinvites")
        o.standInAccountLost = args.contains("-uitest-accountlost")
        if let i = args.firstIndex(of: "-uitest-walkrate"), args.indices.contains(i + 1), let rate = Double(args[i + 1]), rate > 0 { o.walkRate = rate }
        else if o.silent { o.walkRate = 40 }
        o.noProfiles = args.contains("-uitest-noprofiles")
        o.uncheckedProfile = args.contains("unchecked") && args.contains("-uitest-profile")
        o.twoMisses = args.contains("-uitest-misses")
        o.teach = args.contains("-uitest-teach")
        o.autostart = args.contains("-uitest-autostart")
        o.report = args.contains("-uitest-report")
        o.streak = args.contains("-uitest-streak")
        o.voiceOver = args.contains("-uitest-voiceover")
        o.noLessons = args.contains("-uitest-nolessons")
        o.cueAudio = args.contains("-uitest-cueaudio")
        o.fade = args.contains("-uitest-fade")
        o.noSteps = args.contains("-uitest-nosteps")
        o.art = args.contains("-uitest-art")
        o.grown = args.contains("-uitest-grown")
        o.autoPlacement = args.contains("-uitest-placement")
        o.bees = args.contains("-uitest-bees")
        o.parts = args.contains("-uitest-parts")
        o.moreKids = args.contains("-uitest-kids")
        if let i = args.firstIndex(of: "-uitest-hold"), i + 1 < args.count { o.holdSeconds = Double(args[i + 1]) }
        if let i = args.firstIndex(of: "-uitest-settle"), i + 1 < args.count { o.settleSeconds = Double(args[i + 1]) }
        if let i = args.firstIndex(of: "-uitest-gatepause"), i + 1 < args.count { o.gatePauseSeconds = Double(args[i + 1]) }
        if let i = args.firstIndex(of: "-uitest-fadelevel"), i + 1 < args.count { o.fadeLevel = Int(args[i + 1]) }
        if let i = args.firstIndex(of: "-uitest-passed"), i + 1 < args.count { o.passedCount = Int(args[i + 1]) }
        if let i = args.firstIndex(of: "-uitest-scroll"), i + 1 < args.count { o.meadowScroll = args[i + 1] }
        if let i = args.firstIndex(of: "-uitest-clock-hour"), i + 1 < args.count { o.clockHour = Int(args[i + 1]) }
        if let i = args.firstIndex(of: "-uitest-clock-day"), i + 1 < args.count { o.clockDay = PinnedDay(args[i + 1]) }
        if let i = args.firstIndex(of: "-uitest-skill"), i + 1 < args.count { o.skillId = args[i + 1] }
        if let i = args.firstIndex(of: "-uitest-seed"), i + 1 < args.count { o.seed = UInt64(args[i + 1]) }
        return o
    }
}
