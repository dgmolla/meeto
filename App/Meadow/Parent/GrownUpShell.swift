import SwiftUI
import MeadowEngine

/// A page a grown-up tab can push. Each carries a kid's id, so a page always reads the kid's current state from the book.
enum GrownUpRoute: Hashable {
    case kid(String), weekly(String), monthly(String), summary(String)

    var kidID: String {
        switch self { case .kid(let id), .weekly(let id), .monthly(let id), .summary(let id): return id }
    }
}

/// The daily plan editor opens as a sheet, so an edit in progress survives a tab change underneath it.
private struct PlanSheet: Identifiable { let id: String }

enum GrownUpTab: Hashable, CaseIterable {
    case today, progress, plan, family
}

/// The grown-up side after the parental gate: four tabs, each its own stack. Detail pages push onto the stack instead of
/// covering it with a sheet, so Back always returns to where a grown-up came from. Everything is on this device, and in the family's iCloud when a grown-up turns sync on.
struct GrownUpShell: View {
    @Binding var book: ProfileBook
    var notifier: LocalNotifier
    var onRecheck: (ChildProfile) -> Void = { _ in }
    var onSave: () -> Void
    var onClose: () -> Void

    @State private var tab: GrownUpTab = .today
    @State private var paths: [GrownUpTab: [GrownUpRoute]] = [:]
    @State private var planSheet: PlanSheet?
    /// The kid the Progress and Plan tabs show; one choice for both.
    @State private var shownKid: String?

    var body: some View {
        TabView(selection: $tab) {
            ForEach(GrownUpTab.allCases, id: \.self) { t in
                stack(t)
                    .tabItem { Label(title(t), systemImage: symbol(t)) }
                    .tag(t)
            }
        }
        .tint(Theme.greenEdge)
        .sheet(item: $planSheet) { target in
            if let kid = kid(target.id) {
                PlanEditorView(profile: kid) { plan in
                    var p = kid
                    p.saveParentPlan(plan, now: AppClock.now)
                    change(p)
                    notifier.requestPermission()
                    planSheet = nil
                } onCancel: { planSheet = nil }
            }
        }
    }

    private func title(_ t: GrownUpTab) -> String {
        switch t { case .today: return "Today"; case .progress: return "Progress"; case .plan: return "Plan"; case .family: return "Family" }
    }

    private func symbol(_ t: GrownUpTab) -> String {
        switch t { case .today: return "sun.max"; case .progress: return "chart.bar"; case .plan: return "calendar"; case .family: return "person.2" }
    }

    private func path(_ t: GrownUpTab) -> Binding<[GrownUpRoute]> {
        Binding(get: { paths[t] ?? [] }, set: { paths[t] = $0 })
    }

    private func push(_ t: GrownUpTab) -> (GrownUpRoute) -> Void { { paths[t, default: []].append($0) } }
    private func pop(_ t: GrownUpTab) -> () -> Void { { _ = paths[t, default: []].popLast() } }

    private func stack(_ t: GrownUpTab) -> some View {
        NavigationStack(path: path(t)) {
            root(t)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: GrownUpRoute.self) { route in destination(route, in: t).toolbar(.hidden, for: .navigationBar) }
        }
    }

    @ViewBuilder private func root(_ t: GrownUpTab) -> some View {
        let done = BarItem(label: "Done", id: "manageDone", emphasis: true, action: onClose)
        switch t {
        case .today:
            TodayTab(book: book, current: kid, notifier: notifier, done: done, open: { push(.today)(.kid($0)) }, onChange: change, editPlan: { planSheet = PlanSheet(id: $0) })
        case .progress:
            ProgressTab(book: book, shown: $shownKid, done: done, open: push(.progress))
        case .plan:
            PlanTab(book: book, shown: $shownKid, done: done, onChange: change, editPlan: { planSheet = PlanSheet(id: $0) })
        case .family:
            FamilyTab(book: $book, done: done, onSave: onSave, onRemove: remove, open: push(.family))
        }
    }

    @ViewBuilder private func destination(_ route: GrownUpRoute, in t: GrownUpTab) -> some View {
        switch route {
        case .kid(let id):
            if let kid = kid(id) {
                ParentKidView(profile: kid, notifier: notifier, onChange: { change($0) }, onRemove: remove, push: push(t), editPlan: { planSheet = PlanSheet(id: $0) }, onClose: pop(t))
            }
        case .weekly(let id):
            if let kid = kid(id) { WeeklyReportView(profile: kid, onClose: pop(t)) }
        case .monthly(let id):
            if let kid = kid(id) {
                MonthlyReportView(profile: kid, onRecheck: { onRecheck(kid) }, onClose: pop(t))
            }
        case .summary(let id):
            if let kid = kid(id) { PlacementSummaryView(profile: kid, onClose: pop(t)) }
        }
    }

    /// One removal for the kid's page and Family. A page for this kid may be open in any tab; none may be left showing nothing.
    private func remove(_ removed: ChildProfile) {
        paths = paths.mapValues { $0.filter { $0.kidID != removed.id } }
        try? Reminders.removeKid(removed.id, from: &book, notifier: notifier); onSave()
    }

    private func kid(_ id: String) -> ChildProfile? { book.profiles.first { $0.id == id } }

    private func change(_ changed: ChildProfile) {
        try? book.update(changed)
        Reminders.sync(changed, notifier: notifier, now: AppClock.now)   // before the save, which may merge and plan kids again
        onSave()
    }
}

/// Each kid's day: how it stands, what is open, what to say and how to help. The first row opens that kid's page.
struct TodayTab: View {
    var book: ProfileBook
    /// A kid as the book holds them now: a save inside the loop below can change the others.
    var current: (String) -> ChildProfile?
    var notifier: LocalNotifier
    var done: BarItem
    var open: (String) -> Void
    var onChange: (ChildProfile) -> Void
    var editPlan: (String) -> Void
    private var graph: SkillGraph? { try? SkillGraph.loadBundled() }
    @AppStorage(FamilySyncController.switchKey) private var cloudOn = false

    var body: some View {
        GrownUpPage(title: "Today", titleID: "todayTitle", leading: nil, trailing: done) {
            if book.profiles.isEmpty {
                SettingsGroup(header: cloudOn ? "Kids in your family" : "Kids on this device") {
                    SettingsText(text: "Add a kid in Family to see their day here.", id: "todayEmpty", weight: .medium).foregroundColor(Theme.muted)
                }
            }
            ForEach(Array(book.profiles.enumerated()), id: \.element.id) { index, p in
                kidCard(p, index: index)
            }
        }
        // Misses are recorded when a grown-up opens the app, as on the kid's page, so a second miss shows its gentler choices here.
        .onAppear {
            for id in book.profiles.map(\.id) {
                guard let p = current(id) else { continue }
                var q = p
                q.reconcileLoop(now: AppClock.now)
                if q != p { onChange(q) }
            }
        }
    }

    private func kidCard(_ p: ChildProfile, index: Int) -> some View {
        let guide = p.todayGuide(graph: graph, now: AppClock.now)
        return SettingsGroup(tint: guide.isOpen ? Theme.honey.opacity(0.75) : Theme.paper) {
            SettingsRow(title: p.nickname, subtitle: p.grownUpStatus(now: AppClock.now), chevron: true, id: "open-\(p.nickname)",
                        action: { open(p.id) }) { KidAvatar(nickname: p.nickname, index: index, chosen: false, flat: true).accessibilityHidden(true) }
            if let sentence = guide.doneSentence {
                RowDivider()
                VStack(alignment: .leading, spacing: 3) {
                    Text(sentence).roundedFont(16, .semibold).fixedSize(horizontal: false, vertical: true)
                    if let minutes = guide.minutes {
                        Text(minutes == 1 ? "1 minute" : "\(minutes) minutes").roundedFont(14, .medium).foregroundColor(Theme.muted)
                    }
                }
                .accessibilityElement(children: .combine).accessibilityIdentifier("todaySentence-\(p.nickname)")
                .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let action = guide.action {
                RowDivider()
                Text(action).roundedFont(16, .semibold).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("todayAction-\(p.nickname)")
                    .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
            }
            if guide.isOpen {
                VStack(alignment: .leading, spacing: 12) {
                    OpenDayControls(profile: p, notifier: notifier, scope: p.nickname, onChange: onChange, editPlan: editPlan)
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
            } else if let say = guide.say {
                WarmNote(header: guide.sayIsWarm ? "Say something warm" : "You could say", text: "\"\(say)\"", id: "todaySay-\(p.nickname)")
                    .padding(.horizontal, 12).padding(.bottom, 12)
            }
            if let tip = guide.tip {
                RowDivider()
                DisclosureRow(title: "How to help with \(tip.skill)", text: tip.text, rowID: "todayTipRow-\(p.nickname)", textID: "todayTip-\(p.nickname)")
            }
        }
    }
}

/// A row that opens and closes a few lines of reviewed text, closed by default so a card stays short. VoiceOver hears its state.
struct DisclosureRow: View {
    var title: String
    var text: String
    var rowID: String
    var textID: String
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { open.toggle() } label: {
                HStack(spacing: 8) {
                    Text(title).roundedFont(16, .heavy).foregroundColor(Theme.greenEdge).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 14, weight: .bold)).foregroundColor(Theme.greenEdge).accessibilityHidden(true)
                }
                .padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(open ? "expanded" : "collapsed")
            .accessibilityIdentifier(rowID)
            if open {
                Text(text).roundedFont(16, .medium).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(textID).padding(.bottom, 10)
            }
        }
        .padding(.horizontal, 16)
    }
}

/// Chips to pick whose pages a tab shows. Only with more than one kid; it scrolls sideways where the names do not fit.
struct KidSwitcher: View {
    var kids: [ChildProfile]
    @Binding var shown: String?

    var body: some View {
        if kids.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(kids.enumerated()), id: \.element.id) { index, kid in
                        let chosen = kid.id == selected
                        Button { shown = kid.id } label: {
                            Text(kid.nickname).roundedFont(16, .heavy).fixedSize()
                                .padding(.horizontal, 16).frame(minWidth: 44, minHeight: 44)
                                .foregroundColor(chosen ? .white : Theme.ink)
                                .background(Capsule().fill(chosen ? Theme.green : Theme.paper))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(kid.nickname)
                        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("switch-\(kid.nickname)")
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    var selected: String? { kids.chosen(shown)?.id }
}

extension Array where Element == ChildProfile {
    func chosen(_ shown: String?) -> ChildProfile? { first { $0.id == shown } ?? first }
}

/// One kid's daily plan and rest day, one tap from the tab bar.
struct PlanTab: View {
    var book: ProfileBook
    @Binding var shown: String?
    var done: BarItem
    var onChange: (ChildProfile) -> Void
    var editPlan: (String) -> Void

    var body: some View {
        GrownUpPage(title: "Plan", titleID: "planTabTitle", leading: nil, trailing: done) {
            KidSwitcher(kids: book.profiles, shown: $shown)
            if let kid = book.profiles.chosen(shown) { KidPlanGroup(profile: kid, onChange: onChange, editPlan: { editPlan(kid.id) }) }
        }
    }
}
