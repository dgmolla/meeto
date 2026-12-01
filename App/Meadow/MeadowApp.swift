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
    @State private var loadError: String?
    private let store = ProfileStore()
    private let options = LaunchOptions.current

    var body: some View {
        ZStack {
            Theme.cream.ignoresSafeArea()
            if let session {
                SessionView(model: session) { self.session = nil }
            } else {
                HomeView(startError: loadError) { startSession() }
            }
        }
        .onAppear { Speaker.shared.enabled = !options.silent }
    }

    private func startSession() {
        do {
            let graph = try SkillGraph.loadBundled()
            let profile = store.load(reset: options.resetProfile)
            guard let skill = graph.todaySkill(for: profile) else { loadError = "Nothing to practice today."; return }
            session = try SessionModel(skill: skill, graph: graph, profile: profile, store: store,
                                       seed: options.seed ?? UInt64(Date().timeIntervalSince1970 / 86_400))
        } catch { loadError = "Could not start: \(error)" }
    }
}

struct HomeView: View {
    var startError: String?
    var start: () -> Void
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
                .padding(.horizontal, 20).padding(.bottom, 24)
        }
    }
}
