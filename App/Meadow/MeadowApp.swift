import SwiftUI
import MeadowEngine

@main
struct MeadowApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if LaunchOptions.current.bees { BeeSheet() } else { RootView() }
            #else
            RootView()
            #endif
        }
    }
}

struct RootView: View {
    @State private var book = ProfileBook()
    @State private var session: SessionModel?
    @State private var placement: PlacementModel?
    @State private var loadError: String?
    @State private var screen: Screen = .home
    @State private var loaded = false
    /// True from saving the first kid until the hand-off is done, so the flow is not swapped for the meadow mid-way.
    @State private var firstRunOpen = false
    private let graph = LaunchOptions.current.noLessons ? nil : try? SkillGraph.loadBundled()
    /// Skills that grew a stage in the session or placement that just finished: the meadow pops those once, and no others.
    @State private var grew: Set<String> = []
    private let store = ProfileStore()
    private let options = LaunchOptions.current
    private var notifier: LocalNotifier { options.silent ? Self.silentNotifier : SystemNotifier() }
    private static let silentNotifier = SilentNotifier()

    enum Screen { case home, gateForManage, manage }

    var body: some View {
        ZStack {
            Theme.cream.ignoresSafeArea()
            if let placement {
                PlacementView(model: placement) { self.placement = nil }
            } else if let session {
                SessionView(model: session) {
                    // Finishing lands back on the meadow home, which shows the day's growth.
                    persist(session.profile)
                    self.session = nil
                }
            } else {
                switch screen {
                case .home where !loaded:
                    Color.clear   // the saved kids are loading; never flash the first-run welcome at a returning kid
                case .home where (book.profiles.isEmpty || firstRunOpen) && !options.uncheckedProfile:
                    OnboardingFlow(addKid: { name, age in
                        firstRunOpen = true
                        do { try book.add(nickname: name, ageGuess: age) } catch { firstRunOpen = false; throw error }
                        store.save(book)
                    }, begin: { firstRunOpen = false; startPlacement() })
                case .home:
                    HomeView(book: book, graph: graph,
                             profile: options.uncheckedProfile ? ChildProfile(nickname: "Maya") : book.active,
                             grew: grew,
                             startError: loadError,
                             select: { id in grew = []; try? book.select(id: id); store.save(book) },
                             start: { grew = []; startSession() },
                             startPlacement: { grew = []; startPlacement() },
                             grownUps: { grew = []; screen = .gateForManage })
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
            if options.moreKids, book.profiles.count == 1 {
                try? book.add(nickname: "Leo", ageGuess: 6)
                try? book.add(nickname: "Aaliyah-Rose", ageGuess: 8)
            }
            if options.grown, var maya = book.profiles.first(where: { $0.nickname == "Maya" }), let graph {
                for (i, skill) in graph.skills.enumerated() where i < graph.skills.count - 2 {
                    maya.records[skill.id] = SkillRecord(state: i % 3 == 0 ? .mastered : .passedAlone, lastCheck: Date(), reviewDue: Date().addingTimeInterval(30 * 86_400))
                }
                try? book.update(maya)
            }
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
            loaded = true
            if options.autostart { startSession(); session?.begin() }
            if options.autoPlacement { startPlacement() }
        }
    }

    private static let tryAgain = "Something went wrong. Please close meadow and open it again."

    private func persist(_ profile: ChildProfile) {
        var profile = profile
        // Added to, not replaced: finishing a lesson saves twice, and the second save sees no change.
        if let graph, let before = book.profiles.first(where: { $0.id == profile.id }) {
            grew.formUnion(graph.grownSkills(from: before, to: profile, now: AppClock.now))
        }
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
        } catch { loadError = Self.tryAgain }
    }

    private func startPlacement() {
        loadError = nil
        guard let graph, let profile = book.active else { loadError = Self.tryAgain; return }
        do {
            let model = try PlacementModel(graph: graph, profile: profile, seed: options.seed ?? UInt64(Date().timeIntervalSince1970))
            model.onCompleted = { persist($0) }
            placement = model
        } catch { loadError = Self.tryAgain }
    }

    private func startSession() {
        loadError = nil
        do {
            guard let graph else { loadError = Self.tryAgain; return }
            guard var profile = book.active else { loadError = Self.tryAgain; return }
            if let id = options.skillId, let target = graph.skill(id) {
                // UI tests only: practice this skill with everything below it passed.
                var records: [String: SkillRecord] = [:]
                func pass(_ s: Skill) { for p in s.prerequisites { if let ps = graph.skill(p) { pass(ps) }; records[p] = SkillRecord(state: .passedAlone, lastCheck: Date(), reviewDue: options.teach ? Date().addingTimeInterval(30 * 86_400) : nil) } }
                pass(target)
                records[id] = SkillRecord(state: .current, lastCheck: options.teach ? nil : Date())
                profile.records = records
            }
            guard let skill = graph.todaySkill(for: profile) else { loadError = "All done for today. See you tomorrow!"; return }
            let model = try SessionModel(skill: skill, graph: graph, profile: profile,
                                         seed: options.seed ?? UInt64(Date().timeIntervalSince1970 / 86_400),
                                         config: profile.sessionConfig(now: AppClock.now))
            model.onCompleted = { persist($0) }
            session = model
        } catch { loadError = Self.tryAgain }
    }
}

/// Home is the meadow: today's flower in view, the streak on top and one big button at the bottom.
/// A device with no kid never reaches it: `OnboardingFlow` runs first.
struct HomeView: View {
    var book: ProfileBook
    var graph: SkillGraph?
    var profile: ChildProfile?
    var grew: Set<String> = []
    var startError: String?
    var select: (String) -> Void
    var start: () -> Void
    var startPlacement: () -> Void
    var grownUps: () -> Void

    var body: some View {
        Group {
            if let graph, let profile { meadowHome(graph: graph, profile: profile) } else { unavailable }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // same cap as the kid screens (judgment call, see PR #45)
    }

    private func meadowHome(graph: SkillGraph, profile: ChildProfile) -> some View {
        ZStack {
            MeadowScene(graph: graph, profile: profile, grew: grew, topInset: book.profiles.count > 1 ? 118 : 96, bottomInset: 132)
            // A soft fade so the scene slides under the status bar and the controls instead of colliding with them.
            VStack {
                LinearGradient(colors: [Theme.skyTop, Theme.skyTop.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 150).ignoresSafeArea(edges: .top)
                Spacer()
            }.allowsHitTesting(false).accessibilityHidden(true)
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    HStack(alignment: .center) {
                        StreakChip(streak: profile.rewards.streak(today: AppClock.now))
                        Spacer(minLength: 8)
                        Button { grownUps() } label: {
                            Text("Grown-ups").padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                            .roundedFont(15, .semibold).foregroundColor(Theme.muted)
                            .background(Capsule().fill(Color.white.opacity(0.7)))
                            .accessibilityIdentifier("homeGrownUps")
                    }
                    if book.profiles.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) { profileButtons }.padding(.vertical, 4).padding(.horizontal, 2) }
                    } else {
                        Text("Hi, \(profile.nickname)!").roundedFont(18, .heavy).foregroundColor(Theme.ink)
                            .padding(.horizontal, 12).padding(.vertical, 4).background(Capsule().fill(Theme.paper.opacity(0.9)))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("hiName")
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8)
                Spacer()
                VStack(spacing: 8) {
                    if let startError { Text(startError).roundedFont(15).foregroundColor(Theme.ink).multilineTextAlignment(.center) }
                    if profile.needsPlacement {
                        // A new kid starts with "let's see where you are", never a test and never invented progress.
                        Button("Let's see where you are") { startPlacement() }
                            .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier("homePlacement")
                    } else {
                        Button("Next lesson") { start() }
                            .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier("homeStart")
                    }
                }
                .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 12)
                .background(LinearGradient(colors: [Theme.hillFar.opacity(0), Theme.hillFar.opacity(0.95)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .bottom))
            }
        }
    }

    /// One chip per kid: a capsule at least 44 pt tall that is as wide as its nickname needs, never stretched or squashed
    /// inside the row. The chosen kid is green-edged and bold; nothing is greyed out.
    @ViewBuilder private var profileButtons: some View {
        ForEach(book.profiles) { p in
            let chosen = p.id == book.activeId
            Button { select(p.id) } label: {
                Text(p.nickname).roundedFont(16, chosen ? .heavy : .bold).foregroundColor(Theme.ink)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 18).frame(minWidth: 64, minHeight: 44)
                    .background(Capsule().fill(chosen ? Theme.greenSoft : Theme.paper))
                    .overlay(Capsule().stroke(chosen ? Theme.green : Theme.tileEdge, lineWidth: chosen ? 2.5 : 1.5))
                    .shadow(color: Theme.sceneShadow, radius: 3, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(p.nickname).accessibilityValue(chosen ? "selected" : "")
            .accessibilityIdentifier("profile-\(p.nickname)")
        }
    }

    /// The lessons could not load (not expected): a calm screen with the way to the grown-up area.
    private var unavailable: some View {
        VStack(spacing: 18) {
            Spacer()
            GuideView(size: 100)
            Text("meadow").roundedFont(40, .heavy).foregroundColor(Theme.ink)
            Text(startError ?? "Something went wrong. Please close meadow and open it again.").roundedFont(16).foregroundColor(Theme.muted).multilineTextAlignment(.center).padding(.horizontal, 24)
            Spacer()
            Button { grownUps() } label: { Text("Grown-ups").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .roundedFont(16, .semibold).foregroundColor(Theme.muted)
                .accessibilityIdentifier("homeGrownUps").padding(.bottom, 12)
        }
    }
}

/// The streak at the top of the meadow: a small sun and "N days in a row". Zero reads gently; it never shows loss.
struct StreakChip: View {
    var streak: Int
    private var text: String { streak == 0 ? "Start your streak" : "\(streak) \(streak == 1 ? "day" : "days") in a row" }
    var body: some View {
        HStack(spacing: 8) {
            SunGlyph().frame(width: 26, height: 26)
            Text(text).roundedFont(16, .heavy).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12).frame(minHeight: 44)
        .background(Capsule().fill(Theme.paper).shadow(color: .black.opacity(0.1), radius: 4, y: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("streakLabel")
    }
}

struct SunGlyph: View {
    var body: some View {
        ZStack {
            ForEach(0..<8) { i in
                Capsule().fill(Theme.orange).frame(width: 3, height: 7).offset(y: -11).rotationEffect(.degrees(Double(i) * 45))
            }
            Circle().fill(Theme.butter).frame(width: 14, height: 14)
        }
    }
}
