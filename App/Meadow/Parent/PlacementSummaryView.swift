import SwiftUI
import MeadowEngine

/// The plain summary a grown-up sees after "let's see where you are" (docs/lesson-plans/placement.md).
/// Unverified skills are never shown as known.
struct PlacementSummaryView: View {
    var profile: ChildProfile
    var onClose: () -> Void

    var body: some View {
        GrownUpPage(title: "Where \(profile.nickname) starts", titleID: "summaryTitle", leading: nil,
                    trailing: BarItem(label: "Done", id: "summaryDone", emphasis: true, action: onClose)) {
            if let result = profile.placement, let graph = try? SkillGraph.loadBundled() {
                let s = PlacementSummary(result: result, graph: graph)
                if let start = s.startingOn {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "leaf.fill").font(.system(size: 20, weight: .heavy)).foregroundColor(Theme.leafDark)
                            .frame(width: 44, height: 44).background(Circle().fill(Theme.greenSoft)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(start).roundedFont(18, .heavy).fixedSize(horizontal: false, vertical: true)
                            if let note = s.belowAgeNote {
                                Text(note).roundedFont(15, .semibold).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("summaryBelowAge")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16).flatPaperCard(radius: 20)
                    .accessibilityElement(children: .contain).accessibilityIdentifier("summaryStart")
                } else if let note = s.belowAgeNote {
                    Text(note).roundedFont(16, .semibold).accessibilityIdentifier("summaryBelowAge")
                }
                section("Can already do alone", s.canDoAlone, empty: "Nothing yet. That is fine, we start from the beginning.", id: "summaryAlone", mark: "checkmark.circle.fill")
                section("Likely known, being confirmed", s.likelyKnown, empty: "None.", id: "summaryLikely", mark: "circle")
                section("Not checked yet", s.notCheckedYet, empty: "None.", id: "summaryNotChecked", mark: "circle.dotted")
                Text("Skills that are likely known or not checked yet are never counted as passed.").roundedFont(13, .medium).foregroundColor(Theme.muted)
                // The kid's close shows only "Great start!"; this tells the grown-up why placement is short.
                Text("Short is on purpose. Skills we have not seen yet are not counted as known, and they are checked gently in the first sessions.")
                    .roundedFont(13, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("summaryShortOnPurpose")
            } else {
                Text("Placement has not been done yet.").roundedFont(18)
            }
        }
    }

    /// A list of skills with an honest marker each: done alone, likely known, not checked yet.
    @ViewBuilder private func section(_ title: String, _ items: [String], empty: String, id: String, mark: String) -> some View {
        SettingsGroup(header: title) {
            if items.isEmpty {
                SettingsText(text: empty, id: "\(id)-empty", weight: .medium).foregroundColor(Theme.muted)
            } else {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    if i > 0 { RowDivider() }
                    SettingsRow(title: item) {
                        Image(systemName: mark).foregroundColor(mark == "checkmark.circle.fill" ? Theme.green : Theme.tileEdge).accessibilityHidden(true)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}
