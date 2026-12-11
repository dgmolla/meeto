import SwiftUI
import MeadowEngine

/// The Sunday report, in plain words, for the grown-up. Mockup 09. Computed on this device.
struct WeeklyReportView: View {
    var profile: ChildProfile
    var onClose: () -> Void
    private var graph: SkillGraph? { try? SkillGraph.loadBundled() }

    var body: some View {
        if let graph {
            let r = WeeklyReport(profile: profile, graph: graph, now: AppClock.now)
            GrownUpPage(title: "\(r.name)'s week", titleID: "weeklyTitle", leading: BarItem(label: "Back", id: "weeklyDone", systemImage: "chevron.left", action: onClose), trailing: nil) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Done on \(r.daysDone) \(r.daysDone == 1 ? "day" : "days")\(r.restDays > 0 ? ". \(r.restDays) rest \(r.restDays == 1 ? "day" : "days")." : ".")")
                        .roundedFont(18, .heavy).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("weeklyDays")
                    WeekFigure(days: r.dayMinutes, scope: "weekly")
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(16).flatPaperCard(radius: 20)
                section("Practiced", r.practiced.isEmpty ? "No sessions this week." : r.practiced.joined(separator: ", "), id: "weeklyPracticed")
                section("Time and skills", timeAndSkills(r), id: "weeklyTime")
                section("Needs more practice", r.shaky.isEmpty ? "Nothing needs more practice right now." : r.shaky.joined(separator: ", "), id: "weeklyShaky")
                section("This week / next", "\(r.thisWeek) \(r.next)", id: "weeklyNext")
                WarmNote(header: "Something to praise", text: "\"\(r.praise)\"", id: "weeklyPraise")
                ShareLink(item: r.shareText, subject: Text("My child's week with Meadow")) {
                    Label("Share the week", systemImage: "square.and.arrow.up").roundedFont(18, .heavy).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(FlatActionStyle(primary: true)).accessibilityIdentifier("shareWeek")
                Text("On this device unless you share it. What you share is plain words, with no nickname.").roundedFont(13, .medium).foregroundColor(Theme.muted).accessibilityIdentifier("weeklyFooter")
            }
        } else {
            GrownUpPage(title: "This week", titleID: "weeklyTitle", leading: BarItem(label: "Back", id: "weeklyDone", systemImage: "chevron.left", action: onClose), trailing: nil) { EmptyView() }
        }
    }

    private func timeAndSkills(_ r: WeeklyReport) -> String {
        var parts: [String] = []
        if let m = r.minutesPerDay { parts.append("About \(m) \(m == 1 ? "minute" : "minutes") a day.") }
        if !r.passedAlone.isEmpty { parts.append("Passed on their own: \(r.passedAlone.joined(separator: ", ")).") }
        return parts.isEmpty ? "No time to report yet." : parts.joined(separator: " ")
    }

    private func section(_ title: String, _ body: String, id: String) -> some View {
        SettingsGroup(header: title) { SettingsText(text: body, id: id) }
    }
}

/// The monthly conference view. For the grown-up only: the kid never sees how they compare with a school year.
struct MonthlyReportView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var profile: ChildProfile
    var onRecheck: () -> Void
    var onClose: () -> Void
    private var graph: SkillGraph? { try? SkillGraph.loadBundled() }

    var body: some View {
        if let graph {
            let m = MonthlyReport(profile: profile, graph: graph, now: AppClock.now)
            GrownUpPage(title: "\(m.name)'s month", titleID: "monthlyTitle", leading: BarItem(label: "Back", id: "monthlyDone", systemImage: "chevron.left", action: onClose), trailing: nil) {
                sinceFigure(m)
                section("Compared with their school year (for you only)", levelText(m), id: "monthlyLevel")
                section("Where \(m.name) started", m.startedOn.map { s in m.startedWith.isEmpty ? s : "\(s). Done alone at the start: \(m.startedWith.joined(separator: ", "))." } ?? "Placement has not been done yet.", id: "monthlyStart")
                section("Now", nowText(m), id: "monthlyNow")
                if m.recheckAvailable || m.recheckGain != nil { recheckCard(m) }
                section("Plan for next month", m.planNextMonth.isEmpty ? "Reviewing what is solid." : m.planNextMonth.joined(separator: ", then "), id: "monthlyPlan")
                section("Something to talk about", m.talkAbout, id: "monthlyTalk")
                Text("On this device only. Nothing here is shared.").roundedFont(13, .medium).foregroundColor(Theme.muted).accessibilityIdentifier("monthlyFooter")
            }
        } else {
            GrownUpPage(title: "This month", titleID: "monthlyTitle", leading: BarItem(label: "Back", id: "monthlyDone", systemImage: "chevron.left", action: onClose), trailing: nil) { EmptyView() }
        }
    }

    @ViewBuilder private func sinceFigure(_ m: MonthlyReport) -> some View {
        switch m.since {
        case .grew: skillsFigure(m)
        case .tooEarly, .same:
            let tooEarly = m.since == .tooEarly
            VStack(alignment: .leading, spacing: 4) {
                Text(tooEarly ? "Too early to compare" : "About the same as at the start").roundedFont(18, .heavy).fixedSize(horizontal: false, vertical: true)
                Text(tooEarly ? "After a couple of weeks of practice, this shows skills done on their own at the start and now." : "Daily practice is still adding up.")
                    .roundedFont(15, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).flatPaperCard(radius: 20)
            .accessibilityElement(children: .combine).accessibilityIdentifier("monthlySince")
        }
    }

    /// Skills done alone, at the start and now: side by side at the standard text sizes, stacked at the accessibility sizes,
    /// where one row would wrap its numbers and words mid-word.
    @ViewBuilder private func skillsFigure(_ m: MonthlyReport) -> some View {
        let start = figureNumber("\(m.passedAtStart)", "at the start", Theme.muted)
        let now = figureNumber("\(m.passedNow)", "now", Theme.green)
        let arrow = Image(systemName: typeSize.isAccessibilitySize ? "arrow.down" : "arrow.right")
            .font(.system(size: 22, weight: .bold)).foregroundColor(Theme.green).accessibilityHidden(true)
        let words = Text("skills done on their own").roundedFont(15, .semibold).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { start; arrow; now; words }
            } else {
                HStack(spacing: 16) { start; arrow; now; words; Spacer(minLength: 0) }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).flatPaperCard(radius: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Skills done on their own: \(m.passedAtStart) at the start, \(m.passedNow) now")
        .accessibilityIdentifier("monthlyProgress")
    }

    private func figureNumber(_ number: String, _ caption: String, _ color: Color) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 2))
        return layout {
            Text(number).roundedFont(typeSize.isAccessibilitySize ? 28 : 40, .heavy).foregroundColor(color)
            Text(caption).roundedFont(13, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func levelText(_ m: MonthlyReport) -> String {
        switch m.level {
        case .below: return "\(m.name) is working a bit below their school year, which is the plan. Starting where \(m.name) showed their skills is meant to make the first weeks mostly wins."
        case .near: return "\(m.name) is working close to their school year."
        case .ahead: return "\(m.name) is working ahead of their school year."
        case .unknown: return "Not enough yet to compare. This view needs an age guess and some practice."
        }
    }

    private func nowText(_ m: MonthlyReport) -> String {
        let from: String
        if case .grew = m.since { from = ", from \(m.passedAtStart) at the start" } else { from = "" }
        let passed = "\(m.passedNow) \(m.passedNow == 1 ? "skill" : "skills") done on their own so far\(from)."
        return (m.nowOn.map { "Working on \($0). " } ?? "") + passed
    }

    @ViewBuilder private func recheckCard(_ m: MonthlyReport) -> some View {
        SettingsGroup(header: "Same check, run again after 4 weeks",
                      footer: m.recheckAvailable ? "A short, friendly check, the same as the first one. No hints, and never called a test." : nil) {
            if let gain = m.recheckGain {
                SettingsText(text: gain > 0 ? "\(m.name) can now do \(gain) more \(gain == 1 ? "skill" : "skills") on their own than at the start." : "\(m.name) did about the same as at the start. Daily practice is still adding up.", id: "recheckGain")
            }
            if m.recheckAvailable {
                if m.recheckGain != nil { RowDivider() }
                Button("Let's see how far you've come") { onRecheck() }
                    .buttonStyle(FlatActionStyle(primary: true)).roundedFont(18, .heavy).padding(12).accessibilityIdentifier("startRecheck")
            }
        }
    }

    private func section(_ title: String, _ body: String, id: String) -> some View {
        SettingsGroup(header: title) { SettingsText(text: body, id: id) }
    }
}
