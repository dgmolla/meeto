import SwiftUI
import MeadowEngine

@main
struct MeadowApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
    }
}

struct RootView: View {
    @State private var book = ProfileBook()
    @State private var session: SessionModel?
    @State private var placement: PlacementModel?
    @State private var meadowProfile: ChildProfile?
    @State private var loadError: String?
    @State private var screen: Screen = .home
    private let graph = try? SkillGraph.loadBundled()
    private let store = ProfileStore()
    private let options = LaunchOptions.current
    private var notifier: LocalNotifier { options.silent ? Self.silentNotifier : SystemNotifier() }
    private static let silentNotifier = SilentNotifier()

    enum Screen { case home, gateForManage, manage }

    var body: some View {
        ZStack {
            Theme.cream.ignoresSafeArea()
            if let graph, let meadowProfile {
                MeadowView(graph: graph, profile: meadowProfile) { self.meadowProfile = nil }
            } else if let placement {
                PlacementView(model: placement) { self.placement = nil }
            } else if let session {
                SessionView(model: session) { showMeadow in
                    let profile = session.profile
                    persist(profile)
                    self.session = nil
                    if showMeadow { meadowProfile = profile }
                }
            } else {
                switch screen {
                case .home:
                    HomeView(book: book, startError: loadError,
                             select: { id in try? book.select(id: id); store.save(book) },
                             start: { startSession() },
                             startPlacement: { startPlacement() },
                             meadow: { meadowProfile = options.uncheckedProfile ? ChildProfile(nickname: "Maya") : book.active },
                             grownUps: { screen = .gateForManage })
                case .gateForManage:
                    ParentalGate(onPass: { screen = .manage }, onCancel: { screen = .home })
                        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                case .manage:
                    ManageProfilesView(book: $book, notifier: notifier, onRecheck: { startRecheck($0) }, onSave: { store.save(book) }, onClose: { screen = .home })
                        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                }
            }
        }
        .onAppear {
            Speaker.shared.enabled = !options.silent
            book = store.load(reset: options.resetProfile, seedDemo: options.resetProfile && !options.noProfiles)
            // Open days are reconciled and the reminders re-planned each time the app opens.
            if options.twoMisses, var maya = book.profiles.first(where: { $0.nickname == "Maya" }) {
                // UI tests: a plan set up two days ago, with both days missed.
                let two = Calendar.current.date(byAdding: .day, value: -2, to: Date()) ?? Date()
                maya.saveParentPlan(ParentPlan(), now: two)
                maya.reconcileLoop(now: AppClock.now)
                try? book.update(maya)
            }
            if options.report, var maya = book.profiles.first(where: { $0.nickname == "Maya" }) {
                // UI tests: a week of practice and a placement a month ago, so the reports have something to say.
                let cal = Calendar.current
                func ago(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: AppClock.now) ?? AppClock.now }
                for n in [6, 5, 3, 2, 1, 0] { _ = maya.rewards.finishSession(on: ago(n)) }
                maya.rewards.grantRestDay(ago(4))
                maya.sessionLog = [
                    SessionLogEntry(day: Rewards.dayKey(ago(5)), skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true),
                    SessionLogEntry(day: Rewards.dayKey(ago(2)), skillId: "parts5", minutes: 12, problems: 12, firstTry: 9, passedAlone: false)]
                maya.placement = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: "parts5", startedBelowAgeGuess: true, ageGuess: 7, date: ago(30))
                try? book.update(maya)
            }
            for var p in book.profiles { p.reconcileLoop(now: AppClock.now); try? book.update(p); Reminders.sync(p, notifier: notifier, now: AppClock.now) }
            store.save(book)
        }
    }

    private func persist(_ profile: ChildProfile) {
        var profile = profile
        Reminders.noteDoneIfNeeded(&profile, notifier: notifier, now: AppClock.now)
        try? book.update(profile)
        store.save(book)
        Reminders.sync(profile, notifier: notifier, now: AppClock.now)   // a finished day cancels today's reminder and alert
    }

    /// "Let's see how far you've come": the same check, run again after four weeks. It measures; it never replaces progress.
    private func startRecheck(_ kid: ChildProfile) {
        guard let graph else { return }
        try? book.select(id: kid.id)
        do {
            let model = try PlacementModel(graph: graph, profile: kid, seed: options.seed ?? UInt64(Date().timeIntervalSince1970), isRecheck: true)
            model.onCompleted = { persist($0) }
            placement = model
            screen = .home
        } catch { loadError = "Could not start: \(error)" }
    }

    private func startPlacement() {
        loadError = nil
        guard let graph, let profile = book.active else { loadError = "Add a kid first (grown-ups only)."; return }
        do {
            let model = try PlacementModel(graph: graph, profile: profile, seed: options.seed ?? UInt64(Date().timeIntervalSince1970))
            model.onCompleted = { persist($0) }
            placement = model
        } catch { loadError = "Could not start: \(error)" }
    }

    private func startSession() {
        loadError = nil
        do {
            guard let graph else { loadError = "Could not load the lessons."; return }
            guard var profile = book.active else { loadError = "Add a kid first (grown-ups only)."; return }
            if let id = options.skillId, let target = graph.skill(id) {
                // UI tests only: practice this skill with everything below it passed.
                var records: [String: SkillRecord] = [:]
                func pass(_ s: Skill) { for p in s.prerequisites { if let ps = graph.skill(p) { pass(ps) }; records[p] = SkillRecord(state: .passedAlone, lastCheck: Date()) } }
                pass(target)
                records[id] = SkillRecord(state: .current, lastCheck: Date())
                profile.records = records
            }
            guard let skill = graph.todaySkill(for: profile) else { loadError = "Nothing to practice today."; return }
            let model = try SessionModel(skill: skill, graph: graph, profile: profile,
                                         seed: options.seed ?? UInt64(Date().timeIntervalSince1970 / 86_400),
                                         config: profile.sessionConfig(now: AppClock.now))
            model.onCompleted = { persist($0) }
            session = model
        } catch { loadError = "Could not start: \(error)" }
    }
}

struct HomeView: View {
    var book: ProfileBook
    var startError: String?
    var select: (String) -> Void
    var start: () -> Void
    var startPlacement: () -> Void
    var meadow: () -> Void
    var grownUps: () -> Void

    @ViewBuilder private var profileButtons: some View {
        ForEach(book.profiles) { p in
            Button(p.nickname) { select(p.id) }
                .buttonStyle(PressableStyle(fill: p.id == book.activeId ? Theme.greenSoft : .white, edge: p.id == book.activeId ? Theme.green : Theme.tileEdge, foreground: Theme.ink))
                .roundedFont(18, .heavy)
                .lineLimit(1)
                .accessibilityLabel(p.nickname).accessibilityValue(p.id == book.activeId ? "selected" : "")
                .accessibilityIdentifier("profile-\(p.nickname)")
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            GuideView(size: 100)
            Text("meadow").roundedFont(40, .heavy).foregroundColor(Theme.ink)
            if book.profiles.count > 1 {
                // Side by side when the names fit, stacked when they do not (long nicknames, large text).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { profileButtons }
                    VStack(spacing: 10) { profileButtons }
                }.padding(.horizontal, 20)
            } else if let only = book.profiles.first {
                Text("Hi, \(only.nickname)!").roundedFont(22, .heavy).foregroundColor(Theme.ink).accessibilityIdentifier("hiName")
            }
            if let startError { Text(startError).roundedFont(16).foregroundColor(Theme.muted).multilineTextAlignment(.center).padding(.horizontal, 24) }
            Spacer()
            if book.active?.needsPlacement == true {
                // A new kid starts with "let's see where you are", never a test and never invented progress.
                Button("Let's see where you are") { startPlacement() }
                    .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                    .accessibilityIdentifier("homePlacement").padding(.horizontal, 20)
            } else if book.active != nil {
                Button("Start today") { start() }
                    .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                    .accessibilityIdentifier("homeStart").padding(.horizontal, 20)
                Button("My meadow") { meadow() }
                    .roundedFont(18, .heavy).foregroundColor(Theme.greenEdge).frame(minHeight: 44)
                    .accessibilityIdentifier("homeMeadow")
            }
            Button("Grown-ups") { grownUps() }
                .roundedFont(16, .semibold).foregroundColor(Theme.muted).frame(minHeight: 44)
                .accessibilityIdentifier("homeGrownUps").padding(.bottom, 12)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // same cap as the kid screens (judgment call, see PR #45)
    }
}
