import SwiftUI
import MeadowEngine

/// One kid's grown-up page: today's state with the miss card and its four actions, the daily plan,
/// the placement summary and a rest day. Reached only through the parental gate. Everything is on this device, and in the family's iCloud when a grown-up turns sync on.
/// It sits in a tab's navigation stack and pushes the reports and the summary onto it; the plan editor is a sheet.
struct ParentKidView: View {
    /// Read fresh from the book on every change, so what the plan sheet or another tab changes shows here.
    var profile: ChildProfile
    var notifier: LocalNotifier
    var onChange: (ChildProfile) -> Void
    var onRemove: (ChildProfile) -> Void = { _ in }
    var push: (GrownUpRoute) -> Void
    var editPlan: (String) -> Void
    var onClose: () -> Void

    @State private var confirmRemove = false
    private var now: Date { AppClock.now }

    @AppStorage(FamilySyncController.switchKey) private var cloudOn = false

    var body: some View {
        GrownUpPage(title: profile.nickname, titleID: "kidPageTitle",
                    leading: BarItem(label: "Grown-ups", id: "kidPageBack", systemImage: "chevron.left", action: onClose), trailing: nil) {
            todayCard
            lastSessionGroup
            KidPlanGroup(profile: profile, onChange: onChange, editPlan: { editPlan(profile.id) })
            KidReportsGroup(profile: profile, push: push)
            // A grown-up's destructive choice, in the system's red, with a confirmation; a kid never reaches this page.
            SettingsGroup {
                SettingsRow(title: "Remove \(profile.nickname)…", titleColor: .red, id: "remove-\(profile.nickname)") { confirmRemove = true }
            }
        }
        .onAppear { apply { $0.reconcileLoop(now: now) } }
        // alerts.md > Use the destructive style for an action people didn't deliberately choose; always a Cancel button.
        .alert("Remove \(profile.nickname)?", isPresented: $confirmRemove) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { onRemove(profile) }
        } message: {
            Text(cloudOn ? "Their progress and streak will be deleted on this device, your other devices and your iCloud. This cannot be undone."
                         : "Their progress and streak on this device will be deleted. This cannot be undone.")
        }
    }

    private func apply(_ change: (inout ChildProfile) -> Void) {
        var p = profile
        change(&p)
        onChange(p)
    }

    /// The one-sentence close of the last session, for the grown-up; the kid's close screen carries no copy addressed to a grown-up.
    /// With a daily plan the Today card already says it when the day is done, so it shows only when that card does not.
    @ViewBuilder private var lastSessionGroup: some View {
        if let sentence = profile.loop.lastDoneSentence, !sentence.isEmpty {
            if case .done = profile.loopStatus(now: now) { EmptyView() } else {
                SettingsGroup(header: "Last session") { SettingsText(text: sentence, id: "lastSessionSentence") }
            }
        }
    }

    /// The summary on top: how today stands, and what a grown-up can do about it. Honey when something is open, never red.
    @ViewBuilder private var todayCard: some View {
        let status = profile.loopStatus(now: now)
        let open: Bool = { switch status { case .missed, .adjust: return true; default: return false } }()
        VStack(alignment: .leading, spacing: 12) {
            switch status {
            case .notSetUp:
                header("sparkles", Theme.butter, "Today", subtitle: "Set up a daily goal to hear when \(profile.nickname) finishes, and once if not.", subtitleID: "loopNotSetUp")
            case .waiting(let deadline):
                header("sun.max.fill", Theme.butter, "\(profile.nickname) has until \(deadline.formatted(date: .omitted, time: .shortened)).", titleID: "loopWaiting")
            case .done(let sentence):
                header("checkmark", Theme.green, "\(profile.nickname) is done for today", titleID: "loopDone", subtitle: sentence, subtitleID: "loopSentence", whiteMark: true)
                WeekStrip(days: profile.rewards.week(today: now))
                WarmNote(header: "Say something warm", text: "\"\(ParentScripts.warm[0])\"", id: "loopScript")
            case .restDay:
                header("moon.zzz.fill", Theme.butter, "Rest day today. The streak is safe.", titleID: "loopRest")
            case .movedToTomorrow:
                header("arrow.right.circle.fill", Theme.butter, "Today's plan moves to tomorrow.", titleID: "loopMoved")
            case .missed(let card):
                header("sun.max.fill", Theme.butter, card.text, titleID: "missCardText")
                OpenDayControls(profile: profile, notifier: notifier, scope: nil, onChange: onChange, editPlan: editPlan)
            case .adjust(let suggestion):
                header("sun.max.fill", Theme.butter, suggestion.text, titleID: "adjustText")
                OpenDayControls(profile: profile, notifier: notifier, scope: nil, onChange: onChange, editPlan: editPlan)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(open ? Theme.honey.opacity(0.75) : Theme.paper))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(open ? Theme.honeyEdge.opacity(0.35) : Color.clear, lineWidth: 1))
    }

    private func header(_ symbol: String, _ tint: Color, _ title: String, titleID: String? = nil, subtitle: String? = nil,
                        subtitleID: String? = nil, whiteMark: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 20, weight: .heavy))
                .foregroundColor(whiteMark ? .white : Theme.ink.opacity(0.75))
                .frame(width: 44, height: 44).background(Circle().fill(tint)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).roundedFont(18, .heavy).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(titleID ?? "")
                if let subtitle {
                    Text(subtitle).roundedFont(16, .semibold).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(subtitleID ?? "")
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// The choices for a day that is not done, shared by the kid's page and the Today tab: four on a missed day, two gentler ones
/// after two misses, with a "Done: ..." line once one is taken, and the words to say. `scope` (a kid's name) makes the
/// identifiers unique on the Today tab; the kid's page passes nil and keeps its original ones.
struct OpenDayControls: View {
    var profile: ChildProfile
    var notifier: LocalNotifier
    var scope: String?
    var onChange: (ChildProfile) -> Void
    var editPlan: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    private var now: Date { AppClock.now }

    private func id(_ base: String) -> String { scope.map { "today-\(base)-\($0)" } ?? base }

    private func apply(_ change: (inout ChildProfile) -> Void) {
        var p = profile
        change(&p)
        onChange(p)
    }

    var body: some View {
        switch profile.loopStatus(now: now) {
        case .missed(let card):
            missButtons
            if let taken = profile.loop.resolutions[Rewards.dayKey(now)] {
                Text("Done: \(label(taken)).").roundedFont(15, .heavy).foregroundColor(Theme.greenEdge).accessibilityIdentifier(id("actionTaken"))
            }
            Text("Rest day: today does not break the streak. Shorter today: fewer problems so it can still be finished.")
                .roundedFont(13, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
            WarmNote(header: "You could say", text: "\"\(card.script)\"", id: id("missScript"))
        case .adjust(let suggestion):
            Text("Try one of these").textCase(.uppercase).roundedFont(12, .bold).foregroundColor(Theme.muted)
            Button(suggestion.options[0]) { apply { $0.makeGoalSmallerForAWeek(now: now) } }
                .buttonStyle(FlatActionStyle(primary: true)).roundedFont(17, .heavy).accessibilityIdentifier(id("adjustSmaller"))
            Button(suggestion.options[1]) { editPlan(profile.id) }
                .buttonStyle(FlatActionStyle()).roundedFont(17, .heavy).accessibilityIdentifier(id("adjustTime"))
            if profile.smallerGoalActive(now: now) {
                Text("Done: shorter sessions for a week.").roundedFont(15, .heavy).foregroundColor(Theme.greenEdge).accessibilityIdentifier(id("adjustTaken"))
            }
            WarmNote(header: "You could say", text: "\"\(suggestion.script)\"", id: id("adjustScript"))
        default:
            EmptyView()
        }
    }

    /// The four choices as a 2 by 2 grid at the standard text sizes and a stack at the accessibility sizes. Two columns
    /// would break words such as "tomorrow" at the accessibility sizes.
    @ViewBuilder private var missButtons: some View {
        let actions = MissAction.allCases
        if typeSize.isAccessibilitySize {
            VStack(spacing: 8) { ForEach(actions, id: \.self) { missButton($0) } }
        } else {
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach([0, 2], id: \.self) { first in
                    GridRow { ForEach(actions[first..<min(first + 2, actions.count)], id: \.self) { missButton($0) } }
                }
            }
        }
    }

    private func missButton(_ action: MissAction) -> some View {
        Button(label(action)) {
            apply { Reminders.applyMissAction(action, to: &$0, notifier: notifier, now: now) }
        }
        .buttonStyle(FlatActionStyle(primary: action == .nudge))
        .roundedFont(17, .heavy).accessibilityIdentifier(id("miss-\(action.rawValue)"))
    }

    private func label(_ a: MissAction) -> String {
        switch a { case .nudge: return "Nudge"; case .restDay: return "Rest day"; case .moveToTomorrow: return "Move to tomorrow"; case .shorterToday: return "Shorter today" }
    }
}

/// The plan drawn as the day: each step on a line with its time, then the reward. A step is one row so VoiceOver reads
/// "3:30 PM, Reminder for Maya" together.
struct DayTimeline: View {
    var plan: ParentPlan
    var nickname: String
    var now: Date
    // The time's column cannot grow with its text: at the accessibility sizes a fixed column broke "7:00 AM" mid-number, so
    // the time goes above its step there.
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let steps = plan.dayTimeline
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                row(time: step.time.on(now).formatted(date: .omitted, time: .shortened), title: title(step.event), detail: detail(step.event),
                    quiet: step.event == .quietEnds || step.event == .quietStarts, last: index == steps.count - 1 && plan.reward.isEmpty,
                    id: "planStep-\(index)")
            }
            if !plan.reward.isEmpty {
                row(time: nil, title: "Reward when done", detail: plan.reward, quiet: false, last: true, id: "planReward-line")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func title(_ e: DayStep.Event) -> String {
        switch e {
        case .quietEnds: return "Quiet hours end"
        case .reminder: return "Reminder for \(nickname)"
        case .deadline: return "Finish by"
        case .quietStarts: return "Quiet hours start"
        }
    }

    private func detail(_ e: DayStep.Event) -> String? {
        switch e {
        case .reminder: return "Only \(nickname) hears it"
        case .deadline: return "You hear once if it is not done"
        case .quietEnds: return "Reminders and alerts can fire again"
        case .quietStarts: return "No reminders or alerts until they end"
        }
    }

    private func row(time: String?, title: String, detail: String?, quiet: Bool, last: Bool, id: String) -> some View {
        let stacked = typeSize.isAccessibilitySize
        return HStack(alignment: .top, spacing: 12) {
            if !stacked {
                Text(time ?? "").roundedFont(15, .heavy).foregroundColor(Theme.muted).frame(width: 74, alignment: .trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                Circle().fill(time == nil ? Theme.honey : quiet ? Theme.tileEdge : Theme.green).frame(width: 12, height: 12).padding(.top, 5)
                Rectangle().fill(Theme.tileEdge.opacity(last ? 0 : 0.6)).frame(width: 2).frame(maxHeight: .infinity)
            }
            VStack(alignment: .leading, spacing: 2) {
                if stacked, let time { Text(time).roundedFont(15, .heavy).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                Text(title).roundedFont(16, .semibold).fixedSize(horizontal: false, vertical: true)
                if let detail { Text(detail).roundedFont(14, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.bottom, last ? 0 : 14)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([time, title, detail].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier(id)
    }
}

/// The daily plan row and a rest day, for one kid. The kid page and the Plan tab both show it.
struct KidPlanGroup: View {
    var profile: ChildProfile
    var onChange: (ChildProfile) -> Void
    var editPlan: () -> Void
    private var now: Date { AppClock.now }

    var body: some View {
        SettingsGroup(header: "Plan") {
            if profile.loop.setUp {
                DayTimeline(plan: profile.loop.plan, nickname: profile.nickname, now: now)
                RowDivider()
                SettingsRow(title: "Edit the plan", chevron: true, titleColor: Theme.greenEdge, id: "openPlan", action: editPlan)
            } else {
                SettingsRow(title: "Daily plan", value: "Not set up", chevron: true, id: "openPlan", action: editPlan)
            }
            RowDivider()
            // A rest day (sick day, birthday): today does not break the streak. Finishing a session anyway still earns its rewards.
            if profile.rewards.hasRestDay(now) {
                SettingsText(text: "Rest day today. The streak stays safe, and a session still earns its rewards.", id: "restGranted-\(profile.nickname)", weight: .medium)
                    .foregroundColor(Theme.muted)
            } else {
                SettingsRow(title: "Give \(profile.nickname) a rest day today", titleColor: Theme.greenEdge, id: "rest-\(profile.nickname)") {
                    var p = profile
                    p.rewards.grantRestDay(now)
                    onChange(p)
                }
            }
        }
    }
}

/// The week, the month and the starting page, for one kid. The kid page and the Progress tab both show it.
struct KidReportsGroup: View {
    var profile: ChildProfile
    var push: (GrownUpRoute) -> Void
    private var now: Date { AppClock.now }

    @AppStorage(FamilySyncController.switchKey) private var cloudOn = false

    var body: some View {
        SettingsGroup(header: "Reports", footer: cloudOn ? "No Meadow account. Your kids' records are also kept in your own iCloud. Only what a grown-up chooses to share goes anywhere else."
                                                         : "No account. Meadow itself sends nothing. Only what a grown-up chooses to share leaves this device.", footerID: "onDeviceOnly") {
            if WeeklyReport.isReportDay(now) {
                SettingsText(text: "It's Sunday: \(profile.nickname)'s week is ready.", id: "sundayReady").foregroundColor(Theme.greenEdge)
                RowDivider()
            }
            SettingsRow(title: "This week", chevron: true, id: "openWeekly") { push(.weekly(profile.id)) }
            RowDivider()
            SettingsRow(title: "This month", chevron: true, id: "openMonthly") { push(.monthly(profile.id)) }
            RowDivider()
            StartingCheckRow(profile: profile, id: "summary-\(profile.nickname)") { push(.summary(profile.id)) }
        }
    }
}

/// The starting check: a row that opens it once it is done, and says it is not done otherwise. The kid page and Family share it.
struct StartingCheckRow: View {
    var profile: ChildProfile
    var id: String
    var open: () -> Void

    var body: some View {
        if profile.placement != nil {
            SettingsRow(title: "Where \(profile.nickname) starts", chevron: true, id: id, action: open)
        } else {
            SettingsRow(title: "Placement not done yet")
        }
    }
}

/// The setup: goal (one session a day), deadline, quiet hours, reward. Per mockup 08.
struct PlanEditorView: View {
    @AppStorage(FamilySyncController.switchKey) private var cloudOn = false
    @State var profile: ChildProfile
    var onSave: (ParentPlan) -> Void
    var onCancel: () -> Void
    @State private var plan = ParentPlan()
    // A sheet does not inherit the grown-up screens' text size cap, so this sheet meets every size up to the system's largest.
    @Environment(\.dynamicTypeSize) private var typeSize

    private func binding(_ keyPath: WritableKeyPath<ParentPlan, TimeOfDay>) -> Binding<Date> {
        Binding(get: { plan[keyPath: keyPath].on(Date()) },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); plan[keyPath: keyPath] = TimeOfDay(c.hour ?? 0, c.minute ?? 0) })
    }

    var body: some View {
        GrownUpPage(title: "\(profile.nickname)'s daily plan", titleID: "planTitle",
                    leading: BarItem(label: "Cancel", id: "planCancel", action: onCancel),
                    trailing: BarItem(label: "Save", id: "planSave", emphasis: true) { onSave(plan) }) {
            SettingsGroup {
                row("Goal") { Text("1 session a day").roundedFont(17, .medium).foregroundColor(Theme.muted) }
                RowDivider()
                row("Finish by") { DatePicker("Finish by", selection: binding(\.deadline), displayedComponents: .hourAndMinute).labelsHidden().accessibilityIdentifier("planDeadline") }
                RowDivider()
                row("Remind \(profile.nickname) at") { DatePicker("Reminder time", selection: binding(\.reminder), displayedComponents: .hourAndMinute).labelsHidden().accessibilityIdentifier("planReminder") }
            }
            SettingsGroup(footer: "No reminders in quiet hours.") { quietHoursRow }
            SettingsGroup(header: "Reward when done") {
                TextField("A story, a walk, a game night", text: $plan.reward).roundedFont(17)
                    .onChange(of: plan.reward) { new in if new.count > ParentPlan.maxRewardLength { plan.reward = String(new.prefix(ParentPlan.maxRewardLength)) } }
                    .padding(.horizontal, 16).frame(minHeight: 48)
                    .accessibilityIdentifier("planReward")
            }
            SettingsGroup(header: "What you will hear", footer: cloudOn ? "Both are planned on this device. The plan itself syncs through your iCloud." : "Both stay on this device.", footerID: "planStaysOnDevice") {
                SettingsRow(title: "A quiet note when \(profile.nickname) finishes") {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.green).accessibilityHidden(true)
                }
                RowDivider()
                SettingsRow(title: "One alert if not done by \(plan.deadline.on(Date()).formatted(date: .omitted, time: .shortened))") {
                    Image(systemName: "sun.max.fill").foregroundColor(Theme.honeyEdge).accessibilityHidden(true)
                }
            }
        }
        .onAppear { plan = profile.loop.plan }
    }

    /// Time pickers never shrink. At the accessibility sizes a title and its pickers no longer fit one line of an iPhone, and
    /// a row that cannot shrink pushes the whole page past both edges of the screen, so there each control goes under its
    /// title (typography.md > Consider adjusting your layout at large font sizes). The standard sizes keep side-by-side rows
    /// unless `under` puts the control under its title.
    private func row<C: View>(_ title: String, under: Bool = false, @ViewBuilder _ content: () -> C) -> some View {
        Group {
            if under || typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).roundedFont(16, .bold)
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack {
                    Text(title).roundedFont(16, .bold)
                    Spacer()
                    content()
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 44)
    }

    /// Beside a title and a Spacer, a stack offers the two times less than they need, and the one part of them that can
    /// shrink, the "to" between two pickers that cannot, drops to 0 pt and is never drawn. So at the standard sizes the
    /// times keep their whole width, and where the title and the times do not fit one line (an iPhone SE from the extra
    /// large text size up) the times go under the title.
    @ViewBuilder private var quietHoursRow: some View {
        if typeSize.isAccessibilitySize {
            row("Quiet hours") { quietHours }
        } else {
            ViewThatFits(in: .horizontal) {
                row("Quiet hours") { quietHours.fixedSize() }
                row("Quiet hours", under: true) { quietHours }
            }
        }
    }

    /// At the accessibility sizes the two times stay on one line where they fit (an iPad) and stack where they do not (an
    /// iPhone). At the standard sizes they always stay on one line, beside or under the title.
    @ViewBuilder private var quietHours: some View {
        let start = DatePicker("Quiet hours start", selection: binding(\.quietStart), displayedComponents: .hourAndMinute).labelsHidden().accessibilityIdentifier("planQuietStart")
        let end = DatePicker("Quiet hours end", selection: binding(\.quietEnd), displayedComponents: .hourAndMinute).labelsHidden().accessibilityIdentifier("planQuietEnd")
        if typeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                HStack { start; Text("to"); end }
                VStack(alignment: .leading, spacing: 8) { start; Text("to"); end }
            }
        } else {
            HStack { start; Text("to"); end }
        }
    }
}
