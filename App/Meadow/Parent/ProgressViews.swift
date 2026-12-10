import SwiftUI
import MeadowEngine

/// The week as one figure: minutes as bars, and under each bar the day's mark (a flower for a finished day, a moon for a rest day,
/// a plain ring otherwise). For the grown-up only: a day without a session has no bar, never a sign of a miss. At the
/// accessibility text sizes seven columns cannot hold their words, so the days are a list.
struct WeekFigure: View {
    var days: [DayMinutes]
    var scope: String
    @Environment(\.dynamicTypeSize) private var typeSize
    private let tallest: CGFloat = 80
    private var most: Int { max(days.map(\.minutes).max() ?? 0, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group { if typeSize.isAccessibilitySize { list } else { columns } }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Minutes each day this week")
                .accessibilityIdentifier("minutesBars-\(scope)")
            Text("Minutes show the routine, not how much was learned.").roundedFont(13, .medium).foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("weekFigureNote-\(scope)")
        }
    }

    private func value(_ d: DayMinutes) -> String {
        if d.minutes > 0 { return "\(d.minutes) \(d.minutes == 1 ? "minute" : "minutes")" }
        switch d.mark { case .finished: return "finished"; case .rest: return "rest day"; case .none: return "no session" }
    }

    @ViewBuilder private func mark(_ d: DayMinutes) -> some View {
        switch d.mark {
        case .finished: Image(systemName: "camera.macro").font(.system(size: 18, weight: .semibold)).foregroundColor(Theme.green)
        case .rest: Image(systemName: "moon.fill").font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.muted)
        case .none: Circle().stroke(Theme.muted.opacity(0.6), lineWidth: 1.5).frame(width: 14, height: 14)
        }
    }

    private var columns: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, d in
                VStack(spacing: 4) {
                    Text(d.minutes > 0 ? "\(d.minutes)" : " ").roundedFont(13, .bold).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                    ZStack(alignment: .bottom) {
                        Color.clear.frame(height: tallest)
                        if d.minutes > 0 {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.green)
                                .frame(height: max(8, tallest * CGFloat(d.minutes) / CGFloat(most)))
                        }
                    }
                    mark(d).frame(width: 22, height: 22)
                    Text(d.initial).roundedFont(12, .heavy).foregroundColor(d.isToday ? Theme.ink : Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(d.name)
                .accessibilityValue(value(d))
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, d in
                HStack(spacing: 10) {
                    mark(d).frame(width: 24).accessibilityHidden(true)
                    // Stacked: side by side, a long weekday broke mid-word at the largest size on a small phone.
                    VStack(alignment: .leading, spacing: 0) {
                        Text(d.name).roundedFont(16, .semibold).fixedSize(horizontal: false, vertical: true)
                        Text(value(d)).roundedFont(16, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(d.name)
                .accessibilityValue(value(d))
            }
        }
    }
}

/// One kid's progress in four parts: the week as minutes, the learning path, since the start and the sessions. Each says what
/// happened and none reads as a score; the path marks a skill done only after the kid did it on their own.
struct ProgressDetail: View {
    var profile: ChildProfile
    var push: (GrownUpRoute) -> Void
    private var now: Date { AppClock.now }
    private var graph: SkillGraph? { try? SkillGraph.loadBundled() }

    var body: some View {
        if let graph {
            let week = DayMinutes.week(profile: profile, now: now)
            SettingsGroup(header: "This week") {
                WeekFigure(days: week, scope: "progress").padding(16)
            }
            path(graph)
            sinceStart(graph)
            sessions(graph)
        }
        KidReportsGroup(profile: profile, push: push)
    }

    private func path(_ graph: SkillGraph) -> some View {
        let steps = LearningPath.steps(profile: profile, graph: graph, now: now)
        return SettingsGroup(header: "Learning path", footer: "A skill counts as done only after \(profile.nickname) did it on their own. Skills nobody has checked say so.") {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index > 0 { RowDivider() }
                SettingsRow(title: step.name, subtitle: step.mark.words, id: "pathRow-\(step.id)") {
                    Image(systemName: symbol(step.mark)).font(.system(size: 20, weight: .semibold))
                        .foregroundColor(step.mark == .doneAlone || step.mark == .review ? Theme.green : Theme.muted)
                        .frame(width: 28).accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func symbol(_ mark: PathMark) -> String {
        switch mark {
        case .doneAlone: return "checkmark.circle.fill"
        case .review: return "arrow.triangle.2.circlepath"
        case .working: return "leaf"
        case .notChecked: return "questionmark.circle"
        case .later: return "circle.dotted"
        }
    }

    private func sinceStart(_ graph: SkillGraph) -> some View {
        let name = profile.nickname
        let since = SinceStart(profile: profile, graph: graph, now: now)
        let (title, detail): (String, String) = {
            switch since {
            case .tooEarly: return ("Too early to compare", "After a couple of weeks of practice, this shows how many skills \(name) does on their own now and at the start.")
            case .same: return ("About the same as at the start", "Daily practice is still adding up.")
            case .grew(let from, let to): return ("More skills on their own", "From \(from) at the start to \(to) now, done on their own.")
            }
        }()
        return SettingsGroup(header: "Since the start") {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).roundedFont(17, .heavy).fixedSize(horizontal: false, vertical: true)
                Text(detail).roundedFont(15, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine).accessibilityIdentifier("sinceStart")
        }
    }

    private func sessions(_ graph: SkillGraph) -> some View {
        let rows = SessionRow.recent(profile: profile, graph: graph, now: now)
        return SettingsGroup(header: "Sessions") {
            if rows.isEmpty {
                SettingsText(text: "No sessions yet.", id: "sessionsEmpty", weight: .medium).foregroundColor(Theme.muted)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { RowDivider() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.skill).roundedFont(16, .semibold).fixedSize(horizontal: false, vertical: true)
                    Text(detail(row)).roundedFont(14, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine).accessibilityIdentifier("sessionRow-\(index)")
            }
        }
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEEMMMd"); return f
    }()

    private func detail(_ row: SessionRow) -> String {
        let day = row.isToday ? "Today" : Self.dayFormat.string(from: row.day)
        return "\(day) · \(row.minutes) \(row.minutes == 1 ? "minute" : "minutes")" + (row.passedAlone ? " · Did it on their own" : "")
    }
}

/// One kid's progress, one tap from the tab bar.
struct ProgressTab: View {
    var book: ProfileBook
    @Binding var shown: String?
    var done: BarItem
    var open: (GrownUpRoute) -> Void

    var body: some View {
        GrownUpPage(title: "Progress", titleID: "progressTitle", leading: nil, trailing: done) {
            KidSwitcher(kids: book.profiles, shown: $shown)
            if let kid = book.profiles.chosen(shown) { ProgressDetail(profile: kid, push: open) }
        }
    }
}
