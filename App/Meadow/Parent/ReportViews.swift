import SwiftUI
import MeadowEngine

/// The Sunday report, in plain words, for the grown-up. Mockup 09. Computed on this device.
struct WeeklyReportView: View {
    var profile: ChildProfile
    var onClose: () -> Void
    private var graph: SkillGraph? { try? SkillGraph.loadBundled() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let graph {
                    let r = WeeklyReport(profile: profile, graph: graph, now: AppClock.now)
                    Text("\(r.name)'s week").roundedFont(28, .heavy).accessibilityIdentifier("weeklyTitle")
                    WeekStrip(days: r.week)
                    Text("Done on \(r.daysDone) \(r.daysDone == 1 ? "day" : "days")\(r.restDays > 0 ? ". \(r.restDays) rest \(r.restDays == 1 ? "day" : "days")." : ".")")
                        .roundedFont(18, .heavy).accessibilityIdentifier("weeklyDays")
                    section("Practiced", r.practiced.isEmpty ? "No sessions this week." : r.practiced.joined(separator: ", "), id: "weeklyPracticed")
                    section("Time and skills", timeAndSkills(r), id: "weeklyTime")
                    section("Still shaky", r.shaky.isEmpty ? "Nothing shaky right now." : r.shaky.joined(separator: ", "), id: "weeklyShaky")
                    section("This week / next", "\(r.thisWeek) \(r.next)", id: "weeklyNext")
                    section("Something to praise", "\"\(r.praise)\"", id: "weeklyPraise")
                    Text("On this device only. Nothing here is shared.").roundedFont(13).foregroundColor(Theme.muted)
                }
                Button("Done") { onClose() }.buttonStyle(PressableStyle()).roundedFont(20, .heavy).accessibilityIdentifier("weeklyDone")
            }
            .padding(20)
        }
        .foregroundColor(Theme.ink).readableWidth().background(Theme.cream.ignoresSafeArea())
    }

    private func timeAndSkills(_ r: WeeklyReport) -> String {
        var parts: [String] = []
        if let m = r.minutesPerDay { parts.append("About \(m) \(m == 1 ? "minute" : "minutes") a day.") }
        if !r.passedAlone.isEmpty { parts.append("Passed on their own: \(r.passedAlone.joined(separator: ", ")).") }
        return parts.isEmpty ? "No time to report yet." : parts.joined(separator: " ")
    }

    private func section(_ title: String, _ body: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).roundedFont(13, .bold).foregroundColor(Theme.muted)
            Text(body).roundedFont(17, .semibold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.paper))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

/// The monthly conference view. For the grown-up only: the kid never sees how they compare with a school year.
struct MonthlyReportView: View {
    var profile: ChildProfile
    var onRecheck: () -> Void
    var onClose: () -> Void
    private var graph: SkillGraph? { try? SkillGraph.loadBundled() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let graph {
                    let m = MonthlyReport(profile: profile, graph: graph, now: AppClock.now)
                    Text("\(m.name)'s month").roundedFont(28, .heavy).accessibilityIdentifier("monthlyTitle")
                    section("Compared with their school year (for you only)", levelText(m), id: "monthlyLevel")
                    section("Where \(m.name) started", m.startedOn.map { s in m.startedWith.isEmpty ? s : "\(s). Done alone at the start: \(m.startedWith.joined(separator: ", "))." } ?? "Placement has not been done yet.", id: "monthlyStart")
                    section("Now", nowText(m), id: "monthlyNow")
                    if m.recheckAvailable || m.recheckGain != nil { recheckCard(m) }
                    section("Plan for next month", m.planNextMonth.isEmpty ? "Reviewing what is solid." : m.planNextMonth.joined(separator: ", then "), id: "monthlyPlan")
                    section("Something to talk about", m.talkAbout, id: "monthlyTalk")
                    Text("On this device only. Nothing here is shared.").roundedFont(13).foregroundColor(Theme.muted)
                }
                Button("Done") { onClose() }.buttonStyle(PressableStyle()).roundedFont(20, .heavy).accessibilityIdentifier("monthlyDone")
            }
            .padding(20)
        }
        .foregroundColor(Theme.ink).readableWidth().background(Theme.cream.ignoresSafeArea())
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
        let passed = "\(m.passedNow) \(m.passedNow == 1 ? "skill" : "skills") done on their own so far, from \(m.passedAtStart) at the start."
        return (m.nowOn.map { "Working on \($0). " } ?? "") + passed
    }

    @ViewBuilder private func recheckCard(_ m: MonthlyReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Same check, run again after 4 weeks").roundedFont(13, .bold).foregroundColor(Theme.muted)
            if let gain = m.recheckGain {
                Text(gain > 0 ? "\(m.name) can now do \(gain) more \(gain == 1 ? "skill" : "skills") on their own than at the start." : "\(m.name) did about the same as at the start. Daily practice is still adding up.")
                    .roundedFont(17, .semibold).accessibilityIdentifier("recheckGain")
            }
            if m.recheckAvailable {
                Button("Let's see how far you've come") { onRecheck() }
                    .buttonStyle(PressableStyle()).roundedFont(18, .heavy).accessibilityIdentifier("startRecheck")
                Text("A short, friendly check, the same as the first one. No hints, and never called a test.").roundedFont(13).foregroundColor(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.paper))
    }

    private func section(_ title: String, _ body: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).roundedFont(13, .bold).foregroundColor(Theme.muted)
            Text(body).roundedFont(17, .semibold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.paper))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
