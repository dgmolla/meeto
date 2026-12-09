import SwiftUI
import MeadowEngine

/// A page a grown-up tab can push. Each carries a kid's id, so a page always reads the kid's current state from the book.
enum GrownUpRoute: Hashable {
    case kid(String), plan(String), weekly(String), monthly(String), summary(String)
}

enum GrownUpTab: Hashable, CaseIterable {
    case today, progress, plan, family
}

/// The grown-up side after the parental gate: four tabs, each its own stack. Detail pages push onto the stack instead of
/// covering it with a sheet, so Back always returns to where a grown-up came from. Everything is on this device.
struct GrownUpShell: View {
    @Binding var book: ProfileBook
    var notifier: LocalNotifier
    var onRecheck: (ChildProfile) -> Void = { _ in }
    var onSave: () -> Void
    var onClose: () -> Void

    @State private var tab: GrownUpTab = .today
    @State private var paths: [GrownUpTab: [GrownUpRoute]] = [:]

    var body: some View {
        TabView(selection: $tab) {
            ForEach(GrownUpTab.allCases, id: \.self) { t in
                stack(t)
                    .tabItem { Label(title(t), systemImage: symbol(t)) }
                    .tag(t)
            }
        }
        .tint(Theme.greenEdge)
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
            TodayTab(book: book, done: done, open: { push(.today)(.kid($0)) })
        case .progress:
            ProgressTab(book: book, done: done, open: push(.progress))
        case .plan:
            PlanTab(book: book, done: done, open: push(.plan))
        case .family:
            FamilyTab(book: $book, done: done, onSave: onSave, open: { push(.family)(.kid($0)) })
        }
    }

    @ViewBuilder private func destination(_ route: GrownUpRoute, in t: GrownUpTab) -> some View {
        switch route {
        case .kid(let id):
            if let kid = kid(id) {
                ParentKidView(profile: kid, notifier: notifier, onChange: { change($0) }, onRemove: { removed in
                    try? book.remove(id: removed.id); onSave(); paths[t] = []
                }, push: push(t), onClose: pop(t))
            }
        case .plan(let id):
            if let kid = kid(id) {
                PlanEditorView(profile: kid) { plan in
                    var p = kid
                    p.saveParentPlan(plan, now: AppClock.now)
                    change(p)
                    notifier.requestPermission()
                    pop(t)()
                } onCancel: { pop(t)() }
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

    private func kid(_ id: String) -> ChildProfile? { book.profiles.first { $0.id == id } }

    private func change(_ changed: ChildProfile) {
        try? book.update(changed); onSave()
        Reminders.sync(changed, notifier: notifier, now: AppClock.now)
    }
}

/// The kids with one plain line each about today; a row opens that kid's page.
struct TodayTab: View {
    var book: ProfileBook
    var done: BarItem
    var open: (String) -> Void

    var body: some View {
        GrownUpPage(title: "Today", titleID: "todayTitle", leading: nil, trailing: done) {
            SettingsGroup(header: "Kids on this device") {
                if book.profiles.isEmpty {
                    SettingsText(text: "Add a kid in Family to see their day here.", id: "todayEmpty", weight: .medium).foregroundColor(Theme.muted)
                }
                ForEach(Array(book.profiles.enumerated()), id: \.element.id) { index, p in
                    if index > 0 { RowDivider() }
                    SettingsRow(title: p.nickname, subtitle: p.grownUpStatus(now: AppClock.now), chevron: true, id: "open-\(p.nickname)",
                                action: { open(p.id) }) { KidAvatar(nickname: p.nickname, index: index, chosen: false, flat: true).accessibilityHidden(true) }
                }
            }
        }
    }
}

/// Each kid's reports, one tap from the tab bar.
struct ProgressTab: View {
    var book: ProfileBook
    var done: BarItem
    var open: (GrownUpRoute) -> Void

    var body: some View {
        GrownUpPage(title: "Progress", titleID: "progressTitle", leading: nil, trailing: done) {
            ForEach(book.profiles) { p in
                SettingsGroup(header: p.nickname, footer: p.id == book.profiles.last?.id ? "On this device only. No account, and nothing leaves this device." : nil) {
                    SettingsRow(title: "This week", chevron: true, id: "progress-weekly-\(p.nickname)") { open(.weekly(p.id)) }
                    RowDivider()
                    SettingsRow(title: "This month", chevron: true, id: "progress-monthly-\(p.nickname)") { open(.monthly(p.id)) }
                    RowDivider()
                    if p.placement != nil {
                        SettingsRow(title: "Where \(p.nickname) starts", chevron: true, id: "progress-summary-\(p.nickname)") { open(.summary(p.id)) }
                    } else {
                        SettingsRow(title: "Placement not done yet")
                    }
                }
            }
        }
    }
}

/// Each kid's daily plan, one tap from the tab bar.
struct PlanTab: View {
    var book: ProfileBook
    var done: BarItem
    var open: (GrownUpRoute) -> Void

    var body: some View {
        GrownUpPage(title: "Plan", titleID: "planTabTitle", leading: nil, trailing: done) {
            ForEach(book.profiles) { p in
                SettingsGroup(header: p.nickname) {
                    SettingsRow(title: "Daily plan",
                                value: p.loop.setUp ? "By \(p.loop.plan.deadline.on(AppClock.now).formatted(date: .omitted, time: .shortened))" : "Not set up",
                                chevron: true, id: "plan-open-\(p.nickname)") { open(.plan(p.id)) }
                }
            }
        }
    }
}
