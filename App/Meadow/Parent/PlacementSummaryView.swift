import SwiftUI
import MeadowEngine

/// The plain summary a grown-up sees after "let's see where you are" (docs/lesson-plans/placement.md).
/// Unverified skills are never shown as known.
struct PlacementSummaryView: View {
    var profile: ChildProfile
    var onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Where \(profile.nickname) starts").roundedFont(28, .heavy).accessibilityIdentifier("summaryTitle")
                if let result = profile.placement, let graph = try? SkillGraph.loadBundled() {
                    let s = PlacementSummary(result: result, graph: graph)
                    if let start = s.startingOn {
                        section("Starting on", [start], id: "summaryStart")
                    }
                    if let note = s.belowAgeNote {
                        Text(note).roundedFont(16, .semibold).accessibilityIdentifier("summaryBelowAge")
                    }
                    section("Can already do alone", s.canDoAlone, empty: "Nothing yet. That is fine, we start from the beginning.", id: "summaryAlone")
                    section("Likely known, being confirmed", s.likelyKnown, empty: "None.", id: "summaryLikely")
                    section("Not checked yet", s.notCheckedYet, empty: "None.", id: "summaryNotChecked")
                    Text("Skills that are likely known or not checked yet are never counted as passed.").roundedFont(14).foregroundColor(Theme.muted)
                    // Moved here from the kid's last screen: the kid sees "Great start!", the grown-up reads why it was short.
                    Text("Short is on purpose. Skills we have not seen yet are not counted as known, and they are checked gently in the first sessions.")
                        .roundedFont(14).foregroundColor(Theme.muted).accessibilityIdentifier("summaryShortOnPurpose")
                } else {
                    Text("Placement has not been done yet.").roundedFont(18)
                }
                Button("Done") { onClose() }
                    .buttonStyle(PressableStyle()).roundedFont(20, .heavy)
                    .accessibilityIdentifier("summaryDone")
            }
            .padding(20)
        }
        .foregroundColor(Theme.ink)
        .readableWidth()
        .background(Theme.cream.ignoresSafeArea())
    }

    @ViewBuilder private func section(_ title: String, _ items: [String], empty: String = "", id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).roundedFont(14, .bold).foregroundColor(Theme.muted)
            if items.isEmpty { Text(empty).roundedFont(16) }
            ForEach(items, id: \.self) { Text($0).roundedFont(18, .semibold) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
