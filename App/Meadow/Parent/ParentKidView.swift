import SwiftUI
import MeadowEngine

/// One kid's grown-up page: today's state with the miss card and its four actions, the daily plan,
/// the placement summary and a rest day. Reached only through the parental gate. Everything is on this device.
struct ParentKidView: View {
    @State var profile: ChildProfile
    var notifier: LocalNotifier
    var onChange: (ChildProfile) -> Void
    var onRecheck: (ChildProfile) -> Void = { _ in }
    var onClose: () -> Void

    @State private var editingPlan = false
    @State private var showSummary = false
    @State private var showWeekly = false
    @State private var showMonthly = false
    private var now: Date { AppClock.now }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(profile.nickname).roundedFont(28, .heavy).accessibilityIdentifier("kidPageTitle")
                Text("On this device only. No account, and nothing leaves this device.").roundedFont(14, .semibold).foregroundColor(Theme.muted)
                    .accessibilityIdentifier("onDeviceOnly")
                todayCard
                lastSessionCard
                Button(profile.loop.setUp ? "Change \(profile.nickname)'s daily plan" : "Set up \(profile.nickname)'s daily plan") { editingPlan = true }
                    .buttonStyle(PressableStyle()).roundedFont(18, .heavy).accessibilityIdentifier("openPlan")
                if WeeklyReport.isReportDay(now) {
                    Text("It's Sunday: \(profile.nickname)'s week is ready.").roundedFont(15, .heavy).foregroundColor(Theme.greenEdge)
                        .accessibilityIdentifier("sundayReady")
                }
                Button("\(profile.nickname)'s week") { showWeekly = true }
                    .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink)).roundedFont(17, .heavy).accessibilityIdentifier("openWeekly")
                Button("\(profile.nickname)'s month") { showMonthly = true }
                    .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink)).roundedFont(17, .heavy).accessibilityIdentifier("openMonthly")
                if profile.placement != nil {
                    Button { showSummary = true } label: { Text("Where \(profile.nickname) starts").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                        .roundedFont(16, .heavy).foregroundColor(Theme.greenEdge)
                        .accessibilityIdentifier("summary-\(profile.nickname)")
                } else {
                    Text("Placement not done yet").roundedFont(14).foregroundColor(Theme.muted)
                }
                // A rest day (sick day, birthday): today does not break the streak. Finishing a session anyway still earns its rewards.
                if profile.rewards.hasRestDay(now) {
                    Text("Rest day today. The streak stays safe, and a session still earns its rewards.").roundedFont(14, .semibold).foregroundColor(Theme.muted)
                        .accessibilityIdentifier("restGranted-\(profile.nickname)")
                } else {
                    Button { apply { $0.rewards.grantRestDay(now) } } label: {
                        Text("Give \(profile.nickname) a rest day today").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                        .roundedFont(16, .heavy).foregroundColor(Theme.greenEdge)
                        .accessibilityIdentifier("rest-\(profile.nickname)")
                }
                Button { onClose() } label: { Text("Back").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .roundedFont(20, .heavy).foregroundColor(Theme.greenEdge)
                    .accessibilityIdentifier("kidPageBack")
            }
            .padding(20)
        }
        .foregroundColor(Theme.ink)
        .readableWidth()
        .background(Theme.cream.ignoresSafeArea())
        .onAppear { apply { $0.reconcileLoop(now: now) } }
        .sheet(isPresented: $editingPlan) {
            PlanEditorView(profile: profile) { plan in
                apply { $0.saveParentPlan(plan, now: now) }
                notifier.requestPermission()
                editingPlan = false
            } onCancel: { editingPlan = false }
        }
        .sheet(isPresented: $showWeekly) { WeeklyReportView(profile: profile) { showWeekly = false } }
        .sheet(isPresented: $showMonthly) {
            MonthlyReportView(profile: profile, onRecheck: { showMonthly = false; onRecheck(profile) }) { showMonthly = false }
        }
        .sheet(isPresented: $showSummary) { PlacementSummaryView(profile: profile) { showSummary = false } }
    }

    private func apply(_ change: (inout ChildProfile) -> Void) {
        var p = profile
        change(&p)
        profile = p
        onChange(p)
    }

    /// The one-sentence close of the last session, for the grown-up; the kid's close screen carries no copy addressed to a grown-up.
    /// With a daily plan the Today card already says it when the day is done, so it shows only when that card does not.
    @ViewBuilder private var lastSessionCard: some View {
        if let sentence = profile.loop.lastDoneSentence, !sentence.isEmpty {
            if case .done = profile.loopStatus(now: now) { EmptyView() } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Last session").roundedFont(14, .bold).foregroundColor(Theme.muted)
                    Text(sentence).roundedFont(16, .semibold).accessibilityIdentifier("lastSessionSentence")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
            }
        }
    }

    @ViewBuilder private var todayCard: some View {
        let status = profile.loopStatus(now: now)
        VStack(alignment: .leading, spacing: 10) {
            Text("Today").roundedFont(14, .bold).foregroundColor(Theme.muted)
            switch status {
            case .notSetUp:
                Text("Set up a daily goal to hear when \(profile.nickname) finishes, and once if not.").roundedFont(16, .semibold)
                    .accessibilityIdentifier("loopNotSetUp")
            case .waiting(let deadline):
                Text("\(profile.nickname) has until \(deadline.formatted(date: .omitted, time: .shortened)).").roundedFont(18, .heavy)
                    .accessibilityIdentifier("loopWaiting")
            case .done(let sentence):
                Text("\(profile.nickname) is done for today").roundedFont(18, .heavy).accessibilityIdentifier("loopDone")
                Text(sentence).roundedFont(16, .semibold).accessibilityIdentifier("loopSentence")
                WeekStrip(days: profile.rewards.week(today: now))
                Text("Say something warm").roundedFont(13, .bold).foregroundColor(Theme.muted)
                Text("\"\(ParentScripts.warm[0])\"").roundedFont(16, .semibold).accessibilityIdentifier("loopScript")
            case .restDay:
                Text("Rest day today. The streak is safe.").roundedFont(18, .heavy).accessibilityIdentifier("loopRest")
            case .movedToTomorrow:
                Text("Today's plan moves to tomorrow.").roundedFont(18, .heavy).accessibilityIdentifier("loopMoved")
            case .missed(let card):
                Text(card.text).roundedFont(18, .heavy).accessibilityIdentifier("missCardText")
                missButtons
                if let taken = profile.loop.resolutions[Rewards.dayKey(now)] {
                    Text("Done: \(label(taken)).").roundedFont(15, .heavy).foregroundColor(Theme.greenEdge).accessibilityIdentifier("actionTaken")
                }
                Text("Rest day: today does not break the streak. Shorter today: fewer problems so it can still be finished.")
                    .roundedFont(13).foregroundColor(Theme.muted)
                Text("You could say").roundedFont(13, .bold).foregroundColor(Theme.muted)
                Text("\"\(card.script)\"").roundedFont(16, .semibold).accessibilityIdentifier("missScript")
            case .adjust(let suggestion):
                Text(suggestion.text).roundedFont(18, .heavy).accessibilityIdentifier("adjustText")
                Text("Try one of these").roundedFont(13, .bold).foregroundColor(Theme.muted)
                Button(suggestion.options[0]) { apply { $0.makeGoalSmallerForAWeek(now: now) } }
                    .buttonStyle(PressableStyle()).roundedFont(17, .heavy).accessibilityIdentifier("adjustSmaller")
                Button(suggestion.options[1]) { editingPlan = true }
                    .buttonStyle(PressableStyle(fill: .white, edge: Theme.tileEdge, foreground: Theme.ink)).roundedFont(17, .heavy)
                    .accessibilityIdentifier("adjustTime")
                if profile.smallerGoalActive(now: now) {
                    Text("Done: shorter sessions for a week.").roundedFont(15, .heavy).foregroundColor(Theme.greenEdge).accessibilityIdentifier("adjustTaken")
                }
                Text("You could say").roundedFont(13, .bold).foregroundColor(Theme.muted)
                Text("\"\(suggestion.script)\"").roundedFont(16, .semibold).accessibilityIdentifier("adjustScript")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
    }

    private var missButtons: some View {
        VStack(spacing: 8) {
            ForEach(MissAction.allCases, id: \.self) { action in
                Button(label(action)) {
                    apply { p in
                        if let reminder = p.applyMissAction(action, now: now) {
                            notifier.schedule(id: "nudge-\(p.id)", at: reminder.fireAt, title: "meadow", body: reminder.text)
                        }
                    }
                }
                .buttonStyle(PressableStyle(fill: action == .nudge ? Theme.green : .white, edge: action == .nudge ? Theme.greenEdge : Theme.tileEdge,
                                            foreground: action == .nudge ? .white : Theme.ink))
                .roundedFont(17, .heavy).accessibilityIdentifier("miss-\(action.rawValue)")
            }
        }
    }

    private func label(_ a: MissAction) -> String {
        switch a { case .nudge: return "Nudge"; case .restDay: return "Rest day"; case .moveToTomorrow: return "Move to tomorrow"; case .shorterToday: return "Shorter today" }
    }
}

/// The setup: goal (one session a day), deadline, quiet hours, reward. Per mockup 08.
struct PlanEditorView: View {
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
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(profile.nickname)'s daily goal").roundedFont(26, .heavy).accessibilityIdentifier("planTitle")
                Text("On this device only.").roundedFont(14, .semibold).foregroundColor(Theme.muted)
                row("Goal") { Text("1 session a day").roundedFont(17, .semibold) }
                row("Deadline") { DatePicker("Deadline", selection: binding(\.deadline), displayedComponents: .hourAndMinute).labelsHidden().accessibilityIdentifier("planDeadline") }
                row("Reminder for \(profile.nickname)") { DatePicker("Reminder time", selection: binding(\.reminder), displayedComponents: .hourAndMinute).labelsHidden().accessibilityIdentifier("planReminder") }
                quietHoursRow
                row("Reward when done") {
                    TextField("A story, a walk, a game night", text: $plan.reward).textFieldStyle(.roundedBorder).roundedFont(17)
                        .onChange(of: plan.reward) { new in if new.count > ParentPlan.maxRewardLength { plan.reward = String(new.prefix(ParentPlan.maxRewardLength)) } }
                        .accessibilityIdentifier("planReward")
                }
                Text("\(profile.nickname) gets a friendly reminder after school, never in quiet hours. You will hear from us two ways: a quiet note on this device when \(profile.nickname) finishes, and one alert if not by the deadline. Both stay on this device.")
                    .roundedFont(15).foregroundColor(Theme.muted)
                Button("Save") { onSave(plan) }.buttonStyle(PressableStyle()).roundedFont(20, .heavy).accessibilityIdentifier("planSave")
                Button { onCancel() } label: { Text("Cancel").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .roundedFont(18, .heavy).foregroundColor(Theme.greenEdge).accessibilityIdentifier("planCancel")
            }
            .padding(20)
        }
        .foregroundColor(Theme.ink).readableWidth().background(Theme.cream.ignoresSafeArea())
        .onAppear { plan = profile.loop.plan }
    }

    /// Time pickers never shrink. At the accessibility sizes a title and its pickers no longer fit one line of an iPhone, and
    /// a row that cannot shrink pushes the whole sheet past both edges of the screen, so there each control goes under its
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
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.paper))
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
