import SwiftUI
import MeadowEngine

@main
struct MeadowApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
    }
}

struct RootView: View {
    @State private var session: SessionModel?
    @State private var meadowProfile: ChildProfile?
    private let graph = try? SkillGraph.loadBundled()
    @State private var loadError: String?
    private let store = ProfileStore()
    private let options = LaunchOptions.current

    var body: some View {
        ZStack {
            Theme.cream.ignoresSafeArea()
            if let graph, let meadowProfile {
                MeadowView(graph: graph, profile: meadowProfile) { self.meadowProfile = nil }
            } else if let session {
                SessionView(model: session) { showMeadow in
                    let profile = session.profile
                    self.session = nil
                    if showMeadow { meadowProfile = profile }
                }
            } else {
                HomeView(startError: loadError, start: { startSession() }, meadow: { meadowProfile = currentProfile() })
            }
        }
        .onAppear { Speaker.shared.enabled = !options.silent }
    }

    private func currentProfile() -> ChildProfile {
        options.uncheckedProfile ? ChildProfile(nickname: "Maya") : store.load(reset: options.resetProfile)
    }

    private func startSession() {
        do {
            let graph = try SkillGraph.loadBundled()
            var profile = currentProfile()
            if let id = options.skillId, let target = graph.skill(id) {
                // UI tests only: practice this skill with everything below it passed.
                var records: [String: SkillRecord] = [:]
                func pass(_ s: Skill) { for p in s.prerequisites { if let ps = graph.skill(p) { pass(ps) }; records[p] = SkillRecord(state: .passedAlone, lastCheck: Date()) } }
                pass(target)
                records[id] = SkillRecord(state: .current, lastCheck: Date())
                profile = ChildProfile(nickname: profile.nickname, records: records)
            }
            guard let skill = graph.todaySkill(for: profile) else { loadError = "Nothing to practice today."; return }
            session = try SessionModel(skill: skill, graph: graph, profile: profile, store: store,
                                       seed: options.seed ?? UInt64(Date().timeIntervalSince1970 / 86_400))
        } catch { loadError = "Could not start: \(error)" }
    }
}

struct HomeView: View {
    var startError: String?
    var start: () -> Void
    var meadow: () -> Void
    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            GuideView(size: 120)
            Text("meadow").font(.rounded(44, .heavy)).foregroundColor(Theme.ink)
            if let startError { Text(startError).font(.rounded(16)).foregroundColor(Theme.muted) }
            Spacer()
            Button("Start today") { start() }
                .buttonStyle(PressableStyle()).font(.rounded(22, .heavy))
                .accessibilityIdentifier("homeStart")
                .padding(.horizontal, 20)
            Button("My meadow") { meadow() }
                .font(.rounded(18, .heavy)).foregroundColor(Theme.greenEdge).frame(minHeight: 44)
                .accessibilityIdentifier("homeMeadow")
                .padding(.bottom, 16)
        }
    }
}
