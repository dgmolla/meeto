import SwiftUI
import MeadowEngine

@main
struct MeadowApp: App {
    @UIApplicationDelegateAdaptor(MeadowAppDelegate.self) private var appDelegate
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if LaunchOptions.current.bees { BeeSheet() } else if LaunchOptions.current.parts { PartsSheet() } else if LaunchOptions.current.art { ArtSheet() } else { RootView() }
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
    /// Every save of the kids' book goes through the keeper, so a family sync added later sees each change.
    @State private var keeper = FamilyBookKeeper()
    @StateObject private var family = FamilySyncController()
    private let options = LaunchOptions.current
    private var notifier: LocalNotifier { options.silent ? Self.silentNotifier : SystemNotifier() }
    private static let silentNotifier = SilentNotifier()

    enum Screen { case home, gateForManage, manage }
    /// An invite waits for a grown-up: first the gate, then a plain yes or no.
    enum InviteStage { case none, gate, confirm }
    @State private var inviteStage = InviteStage.none
    private var invitePending: Bool { family.invite != nil && session == nil && placement == nil }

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
                        keeper.save(&book, notifier: notifier, now: AppClock.now)
                    }, begin: { firstRunOpen = false; startPlacement() },
                       useFamily: { family.set(true) })
                case .home:
                    HomeView(book: book, graph: graph,
                             profile: options.uncheckedProfile ? ChildProfile(nickname: "Maya") : book.active,
                             grew: grew,
                             startError: loadError,
                             select: { id in grew = []; try? book.select(id: id); keeper.save(&book, notifier: notifier, now: AppClock.now) },
                             start: { grew = []; startSession() },
                             startPlacement: { grew = []; startPlacement() },
                             grownUps: { grew = []; screen = .gateForManage })
                case .gateForManage:
                    ParentalGate(onPass: { screen = .manage }, onCancel: { screen = .home })
                        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                case .manage:
                    GrownUpShell(book: $book, notifier: notifier, onRecheck: { startRecheck($0) }, onSave: { keeper.save(&book, notifier: notifier, now: AppClock.now) }, onClose: { screen = .home })
                        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                }
            }
        }
        #if DEBUG
        .overlay(alignment: .topLeading) { ArrivalMarker() }
        #endif
        .overlay {
            if inviteStage == .gate && invitePending {
                ParentalGate(title: "A grown-up joins", onPass: { inviteStage = .confirm }, onCancel: { inviteStage = .none; family.invite = nil })
                    .background(Theme.cream.ignoresSafeArea())
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                    .accessibilityAddTraits(.isModal)
            }
            if family.joining {
                ZStack { Color.black.opacity(0.25).ignoresSafeArea(); Text("Joining this family…").roundedFont(20, .heavy).padding(24).background(Theme.cream).cornerRadius(16).accessibilityIdentifier("joiningFamily") }
                    .accessibilityAddTraits(.isModal)
            }
        }
        // On its own view: two alerts on one view can shadow each other on iOS 16.
        .background(Color.clear.alert("Could not join this family", isPresented: Binding(get: { family.joinError != nil }, set: { if !$0 { family.joinError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(family.joinError ?? "") })
        .alert(FamilySyncController.supported ? "Join this family?" : "Needs iOS 17 or later",
               isPresented: Binding(get: { inviteStage == .confirm && invitePending }, set: { if !$0 { inviteStage = .none } })) {
            if FamilySyncController.supported {
                Button("Not now", role: .cancel) { family.invite = nil }
                Button("Join") { family.acceptInvite() }
            } else {
                Button("OK", role: .cancel) { family.invite = nil }
            }
        } message: {
            Text(FamilySyncController.supported
                 ? "The kids on this device join this family, and the family's kids come here. Everyone in the family sees them. Your kids stay on this device if you leave."
                 : "This device can keep kids on it only. Joining a family works on iOS 17 or later.")
        }
        .onChange(of: family.invite == nil) { gone in if !gone, inviteStage == .none { inviteStage = .gate } }
        .environmentObject(family)
        .onAppear {
            InviteInbox.shared.handler = { family.receive($0) }
            Speaker.shared.enabled = !options.silent
            Speaker.shared.recordedVoice = SpokenClips.recordedVoiceIsLive
            // A reset launch starts from the default Sounds setting, not one an earlier run left on the device. A launch-argument value stays.
            if options.resetProfile { UserDefaults.standard.removeObject(forKey: SuccessCue.switchKey) }
            book = keeper.load(reset: options.resetProfile, seedDemo: options.resetProfile && !options.noProfiles)
            if options.resetProfile {
                for key in [FamilySyncController.switchKey, FamilySyncController.joinedOwnerKey, FamilySyncController.joinedZoneKey] { UserDefaults.standard.removeObject(forKey: key) }
            }
            // News from other devices waits while a session or check is open: the kid's own save merges it right after.
            family.onNews = { if session == nil, placement == nil { keeper.refresh(&book, notifier: notifier, now: AppClock.now) } }
            family.start(keeper: keeper)
            #if DEBUG
            if options.standInInvite { family.invite = FamilySyncController.Invite(metadata: nil) }
            #endif
            // Open days are reconciled and the reminders re-planned each time the app opens.
            if options.moreKids, book.profiles.count == 1 {
                try? book.add(nickname: "Leo", ageGuess: 6)
                try? book.add(nickname: "Aaliyah-Rose", ageGuess: 8)
            }
            if options.grown || options.passedCount != nil, var maya = book.profiles.first(where: { $0.nickname == "Maya" }), let graph {
                let passed = options.passedCount ?? graph.skills.count - 2
                for (i, skill) in graph.skills.enumerated() where i < passed {
                    maya.records[skill.id] = SkillRecord(state: i % 3 == 0 ? .mastered : .passedAlone, lastCheck: Date(), reviewDue: Date().addingTimeInterval(30 * 86_400))
                }
                if let n = options.passedCount, n < graph.skills.count { maya.records[graph.skills[n].id] = SkillRecord(state: .current, lastCheck: Date()) }
                try? book.update(maya)
            }
            if options.twoMisses, var maya = book.profiles.first(where: { $0.nickname == "Maya" }) {
                // UI tests: a plan set up two days ago, with both days missed.
                let two = Calendar.current.date(byAdding: .day, value: -2, to: Date()) ?? Date()
                maya.saveParentPlan(ParentPlan(), now: two)
                maya.reconcileLoop(now: AppClock.now)
                try? book.update(maya)
            }
            if options.streak, var maya = book.profiles.first(where: { $0.nickname == "Maya" }) {
                let cal = Calendar.current
                for n in [3, 2, 1] { _ = maya.rewards.finishSession(on: cal.date(byAdding: .day, value: -n, to: AppClock.now) ?? AppClock.now) }
                try? book.update(maya)
            }
            if options.report, var maya = book.profiles.first(where: { $0.nickname == "Maya" }) {
                // UI tests: a week of practice and a placement a month ago, so the reports have something to say.
                let cal = Calendar.current
                func ago(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: AppClock.now) ?? AppClock.now }
                // Every finished day has a session, and the day six days ago is open: a week the app can really reach.
                for n in [5, 3, 2, 1, 0] { _ = maya.rewards.finishSession(on: ago(n)) }
                maya.rewards.grantRestDay(ago(4))
                maya.sessionLog = [
                    SessionLogEntry(day: Rewards.dayKey(ago(5)), skillId: "count20", minutes: 8, problems: 12, firstTry: 10, passedAlone: true),
                    SessionLogEntry(day: Rewards.dayKey(ago(3)), skillId: "parts5", minutes: 10, problems: 12, firstTry: 9, passedAlone: false),
                    SessionLogEntry(day: Rewards.dayKey(ago(2)), skillId: "parts5", minutes: 12, problems: 12, firstTry: 9, passedAlone: false),
                    SessionLogEntry(day: Rewards.dayKey(ago(1)), skillId: "parts5", minutes: 10, problems: 12, firstTry: 9, passedAlone: false),
                    SessionLogEntry(day: Rewards.dayKey(ago(0)), skillId: "parts5", minutes: 10, problems: 12, firstTry: 9, passedAlone: false)]
                maya.placement = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: "parts5", startedBelowAgeGuess: true, ageGuess: 7, date: ago(30))
                try? book.update(maya)
            }
            for var p in book.profiles { p.reconcileLoop(now: AppClock.now); try? book.update(p); Reminders.sync(p, notifier: notifier, now: AppClock.now) }
            keeper.save(&book, notifier: notifier, now: AppClock.now)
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
        // Planned before the save: the save may merge other devices' changes and plan those kids again itself, and a
        // plan made from this copy afterward would undo that.
        Reminders.sync(profile, notifier: notifier, now: AppClock.now)   // a finished day cancels today's reminder and alert
        keeper.save(&book, notifier: notifier, now: AppClock.now)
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
                records[id] = SkillRecord(state: .current, lastCheck: options.teach ? nil : Date(), fadeLevel: options.fadeLevel ?? 0)
                profile.records = records
            }
            guard let skill = graph.todaySkill(for: profile) else { loadError = "All done for today. See you tomorrow!"; return }
            var config = profile.sessionConfig(now: AppClock.now)
            if options.noSteps { config.stepProblems = 0 }
            if options.resetProfile, !options.fade, options.fadeLevel == nil { config.maxTeachExamples = 1 }
            let model = try SessionModel(skill: skill, graph: graph, profile: profile,
                                         seed: options.seed ?? UInt64(Date().timeIntervalSince1970 / 86_400),
                                         config: config, now: { AppClock.lesson })
            model.onCompleted = { persist($0) }
            session = model
        } catch { loadError = Self.tryAgain }
    }
}

/// Home is the meadow: today's flower in view, kid faces and a greeting on top, and one paper day card with the big button at the bottom.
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
    /// The day card's measured height: the meadow keeps that much room under it, so a taller card (large text, a wrapped chip) never hides the lowest flower.
    @State private var cardHeight: CGFloat = 214

    var body: some View {
        Group {
            if let graph, let profile { meadowHome(graph: graph, profile: profile) } else { unavailable }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // same cap as the kid screens (judgment call, see PR #45)
    }

    private func meadowHome(graph: SkillGraph, profile: ChildProfile) -> some View {
        let today = graph.todaySkill(for: profile, now: AppClock.now)
        return ZStack {
            MeadowScene(graph: graph, profile: profile, grew: grew, topInset: book.profiles.count > 1 ? 122 : 100, bottomInset: cardHeight + 8)
            // A soft fade so the scene slides under the status bar and the controls instead of colliding with them.
            VStack {
                LinearGradient(colors: [Theme.skyTop, Theme.skyTop.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 150).ignoresSafeArea(edges: .top)
                Spacer()
            }.allowsHitTesting(false).accessibilityHidden(true)
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    HStack(alignment: .center) {
                        if book.profiles.count > 1 {
                            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) { profileButtons }.padding(.vertical, 4).padding(.horizontal, 2) }
                        }
                        Spacer(minLength: 8)
                        Button { grownUps() } label: {
                            Text("Grown-ups").padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                            .roundedFont(15, .semibold).foregroundColor(Theme.muted)
                            .clayPill(fill: Theme.paper.opacity(0.85))
                            .accessibilityIdentifier("homeGrownUps")
                    }
                    Text("Hi, \(profile.nickname)!").roundedFont(18, .heavy).foregroundColor(Theme.ink)
                        .padding(.horizontal, 12).padding(.vertical, 4).clayPill()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("hiName")
                }
                .padding(.horizontal, 16).padding(.top, 8)
                Spacer()
                dayCard(profile: profile, today: today, graph: graph)
                    .background(GeometryReader { g in Color.clear.preference(key: CardHeightKey.self, value: g.size.height) })
                    .onPreferenceChange(CardHeightKey.self) { cardHeight = $0 }
                    .padding(.horizontal, 12).padding(.bottom, 8)
            }
        }
    }

    /// One paper card near the thumb: today's flower and the streak, then the big button.
    /// A kid with no placement yet gets "Let's see where you are" in the same place, never a lesson or invented progress.
    private func dayCard(profile: ChildProfile, today: Skill?, graph: SkillGraph) -> some View {
        VStack(spacing: 12) {
            if let startError { Text(startError).roundedFont(15).foregroundColor(Theme.ink).multilineTextAlignment(.center) }
            if profile.needsPlacement {
                Button("Let's see where you are") { startPlacement() }
                    .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier("homePlacement")
            } else {
                let streak = StreakChip(streak: profile.rewards.streak(today: AppClock.now))
                Group {
                    if today == nil {
                        streak.frame(maxWidth: .infinity, alignment: .leading)   // no flower to name: the chip leads the card, not floats at its right edge
                    } else {
                        // "Start your streak" is wide: when it does not fit beside the flower's name it drops under it.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) { flowerTitle(today, graph: graph); Spacer(minLength: 4); streak }
                            VStack(alignment: .leading, spacing: 8) { HStack(spacing: 12) { flowerTitle(today, graph: graph); Spacer(minLength: 0) }; streak }
                        }
                    }
                }
                .padding(.horizontal, 4)
                .accessibilityElement(children: .contain)
                Button("Let's go") { start() }
                    .buttonStyle(PressableStyle()).roundedFont(22, .heavy).accessibilityIdentifier("homeStart")
            }
        }
        .padding(14)
        .paperCard()
        #if DEBUG
        // The card is no accessibility element of its own, so UI tests find its top edge here, inside its padding where nothing takes a touch.
        .overlay(alignment: .top) { Color.clear.frame(height: 1).accessibilityIdentifier("dayCardTop") }
        #endif
    }

    @ViewBuilder private func flowerTitle(_ today: Skill?, graph: SkillGraph) -> some View {
        if let today {
            MiniBloom(petal: Theme.petal(for: today.id, in: graph)).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(today.kidName).roundedFont(20, .heavy).foregroundColor(Theme.ink).lineLimit(2).minimumScaleFactor(0.85).accessibilityIdentifier("dayCardFlower")
                Text("Today's flower").roundedFont(14, .semibold).foregroundColor(Theme.muted)
            }
        }
    }

    /// One face per kid: at least 44 pt, the chosen kid ringed in green, nobody greyed out.
    @ViewBuilder private var profileButtons: some View {
        ForEach(Array(book.profiles.enumerated()), id: \.element.id) { i, p in
            let chosen = p.id == book.activeId
            Button { select(p.id) } label: {
                KidAvatar(nickname: p.nickname, index: i, chosen: chosen).frame(minWidth: 44, minHeight: 44).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(p.nickname).accessibilityValue(chosen ? "selected" : "")
            .accessibilityIdentifier("profile-\(p.nickname)")
        }
    }

    /// The lessons could not load (not expected): a calm screen with the way to the grown-up area.
    private var unavailable: some View {
        StageScreen(title: FixedLines.restartTitle, titleID: "unavailableTitle", line: startError ?? FixedLines.restartLine,
                    lineID: "unavailableLine", speaks: false) {
            GuideView(size: 110)
        } foot: {
            Button { grownUps() } label: {
                Text("Grown-ups").padding(.horizontal, 18).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .roundedFont(16, .semibold).foregroundColor(Theme.muted)
            .clayPill(fill: Theme.cream)
            .accessibilityIdentifier("homeGrownUps")
        }
    }
}

struct CardHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The streak chip on the day card: a small sun and "N days"; VoiceOver hears "N days in a row". Zero reads gently; it never shows loss.
struct StreakChip: View {
    var streak: Int
    private var text: String { streak == 0 ? "Start your streak" : "\(streak) \(streak == 1 ? "day" : "days") in a row" }
    private var short: String { streak == 0 ? "Start your streak" : "\(streak) \(streak == 1 ? "day" : "days")" }
    var body: some View {
        HStack(spacing: 6) {
            SunGlyph().frame(width: 26, height: 26)
            Text(short).roundedFont(16, .heavy).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12).frame(minHeight: 44)
        .background(Capsule().fill(Color(red: 1, green: 0.957, blue: 0.824)))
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

#if DEBUG
/// A one-point element whose label is the last line a card read on its own ("none" before any), so a UI test sees an arrival read while the launch is silent.
private struct ArrivalMarker: View {
    @ObservedObject private var log = ArrivalLog.shared
    var body: some View {
        Color.clear.frame(width: 1, height: 1).allowsHitTesting(false)
            .accessibilityIdentifier("beeReadsOnArrival")
            .accessibilityLabel(log.last ?? "none")
            .accessibilityValue("\(log.count)")
    }
}
#endif
