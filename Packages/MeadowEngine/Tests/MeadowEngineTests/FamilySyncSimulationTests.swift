import XCTest
@testable import MeadowEngine

/// Two or three phones each make random edits, their records reach each other in random orders with repeats, and once
/// every record has been delivered the rules FamilySyncTests names must hold for every seed: the same book on every
/// phone, nothing a phone recorded lost or invented, a removed kid still removed, and the later edit winning a kid's
/// name and age, a plan, a skill check, a placement and a streak.
///
/// A history is plain data drawn from the seed alone, and kids are picked by the minute they were added, never by their
/// random ids, so a failing seed replays exactly. A failure prints the seed and the shortest history that still fails.
/// Replay one seed with `MEADOW_SIM_SEED=<n> swift test --filter FamilySyncSimulationTests`.
final class FamilySyncSimulationTests: XCTestCase {
    /// A fixed list, so every run on every machine checks the same histories.
    static let seeds: [UInt64] = Array(1...60)

    // MARK: A history

    struct Op {
        enum Kind: CaseIterable { case addKid, rename, changeAge, removeKid, plan, session, finish, rest, miss, resolveMiss, skillCheck, stats, save, deliver }
        var t: Int          // minutes on the shared clock, strictly increasing, so no two edits tie
        var phone: Int
        var kind: Kind
        var r: UInt64       // this op's own randomness: dropping other ops never changes what it does
    }

    static let weights: [(Op.Kind, Int)] = [(.addKid, 8), (.rename, 10), (.changeAge, 6), (.removeKid, 4), (.plan, 10), (.session, 10),
                                            (.finish, 12), (.rest, 6), (.miss, 6), (.resolveMiss, 6), (.skillCheck, 10), (.stats, 8), (.save, 10), (.deliver, 26)]

    static func history(seed: UInt64) -> (phones: Int, ops: [Op]) {
        var g = SeededGenerator(seed: seed)
        let phones = Int.random(in: 2...3, using: &g)
        let total = weights.reduce(0) { $0 + $1.1 }
        var ops = [Op(t: 1, phone: 0, kind: .addKid, r: g.next())]
        for n in 0..<Int.random(in: 30...60, using: &g) {
            var pick = Int.random(in: 0..<total, using: &g)
            let kind = weights.first { w in defer { pick -= w.1 }; return pick < w.1 }!.0
            ops.append(Op(t: n + 2, phone: Int.random(in: 0..<phones, using: &g), kind: kind, r: g.next()))
        }
        return (phones, ops)
    }

    // MARK: Phones that exchange records through a log

    final class Hub {
        var log: [(from: Int, records: [FamilyRecord])] = []
        var inboxes: [[FamilyRecord]]
        init(phones: Int) { inboxes = Array(repeating: [], count: phones) }
    }

    final class HubSync: FamilySync {
        let index: Int, hub: Hub
        init(_ index: Int, _ hub: Hub) { self.index = index; self.hub = hub }
        let mode = FamilySyncMode.family
        func send(_ records: [FamilyRecord]) { hub.log.append((index, records)) }
        func fetch() -> [FamilyRecord] { defer { hub.inboxes[index] = [] }; return hub.inboxes[index] }
    }

    final class Phone {
        let keeper: FamilyBookKeeper
        let notifier = SilentNotifier()
        var book = ProfileBook()
        init(_ index: Int, hub: Hub, folder: URL, defaults: UserDefaults) {
            keeper = FamilyBookKeeper(store: ProfileStore(file: folder.appending(path: "phone\(index).json"), defaults: defaults), sync: HubSync(index, hub))
        }
        func save(_ minute: Int) { keeper.save(&book, notifier: notifier, now: FamilySyncSimulationTests.clock(minute)) }
    }

    static let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    static func clock(_ minute: Int) -> Date { t0.addingTimeInterval(Double(minute) * 60) }
    /// Phones finish days as the calendar moves on: a day never comes before one the phone already holds, and two phones' days overlap.
    static func dayDate(minute: Int) -> Date { Calendar.current.date(byAdding: .day, value: minute / 6, to: t0) ?? t0 }

    // MARK: What the phones recorded, kept outside the merge

    struct Truth {
        var added: Set<String> = [], removed: Set<String> = []
        var addedAt: [String: Int] = [:]
        var kidRecord: [String: (t: Int, name: String, age: Int?)] = [:]
        var stats: [String: Int] = [:]
        var deadlines: [String: (t: Int, minutes: Int)] = [:]
        var finished: [String: Set<String>] = [:], rest: [String: Set<String>] = [:]
        var sessions: [String: Set<String>] = [:], stickers: [String: Set<String>] = [:]
        var checks: [String: [String: (t: Int, state: SkillState)]] = [:]
    }

    /// Runs a history to the end and returns every rule it broke. `tamper` lets a test spoil the final books.
    func violations(phones count: Int, ops: [Op], tamper: ((inout [ProfileBook]) -> Void)? = nil) -> [String] {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FamilySyncSimulation-\(UUID().uuidString)")
        let suite = "family-sync-simulation-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: folder); defaults.removePersistentDomain(forName: suite) }
        let hub = Hub(phones: count)
        let phones = (0..<count).map { Phone($0, hub: hub, folder: folder, defaults: defaults) }
        var truth = Truth()

        for op in ops {
            var g = SeededGenerator(seed: op.r)
            let phone = phones[op.phone]
            /// The ids are random, so kids are put in the order they were added before one is picked.
            func pickKid() -> ChildProfile? {
                let kids = phone.book.profiles.sorted { (truth.addedAt[$0.id] ?? 0) < (truth.addedAt[$1.id] ?? 0) }
                return kids.isEmpty ? nil : kids[Int.random(in: 0..<kids.count, using: &g)]
            }
            func edit(_ change: (inout ChildProfile) -> Void) {
                guard var p = pickKid() else { return }
                change(&p)
                try? phone.book.update(p)
            }
            switch op.kind {
            case .addKid:
                if let p = try? phone.book.add(nickname: "K\(op.t)", ageGuess: 4 + Int(op.r % 9)) {
                    truth.added.insert(p.id); truth.addedAt[p.id] = op.t; truth.kidRecord[p.id] = (op.t, p.nickname, p.ageGuess)
                }
            case .rename:
                edit { p in p.nickname = "N\(op.t)"; truth.kidRecord[p.id] = (op.t, p.nickname, p.ageGuess) }
            case .changeAge:
                // The name and the age are one record, so an age change made without a rename brings the phone's name with it. The age always
                // differs from the phone's own, or the record would not count as edited.
                edit { p in p.ageGuess = 4 + ((p.ageGuess ?? 4) - 4 + 1 + Int(op.r % 8)) % 10; truth.kidRecord[p.id] = (op.t, p.nickname, p.ageGuess) }
            case .removeKid:
                if let p = pickKid() { try? phone.book.remove(id: p.id); truth.removed.insert(p.id) }
            case .plan:
                edit { p in
                    var plan = ParentPlan(); plan.deadline = TimeOfDay(op.t / 60 % 24, op.t % 60)
                    p.saveParentPlan(plan, now: Self.dayDate(minute: op.t)); truth.deadlines[p.id] = (op.t, plan.deadline.minutes)
                }
            case .session:
                edit { p in
                    let uid = "s\(op.t)"
                    p.sessionLog.append(SessionLogEntry(day: Rewards.dayKey(Self.dayDate(minute: op.t)), skillId: "count20", minutes: 5 + Int(op.r % 9),
                                                        problems: 12, firstTry: 6 + Int(op.r % 6), passedAlone: op.r % 2 == 0, uid: uid))
                    truth.sessions[p.id, default: []].insert(uid)
                }
            case .finish:
                edit { p in
                    let key = Rewards.dayKey(Self.dayDate(minute: op.t))
                    let earned = p.rewards.finishSession(on: Self.dayDate(minute: op.t))
                    p.loop.missedDays.removeAll { $0 == key }
                    truth.finished[p.id, default: []].insert(key); truth.stickers[p.id, default: []].insert(earned.sticker.uid)
                }
            case .rest:
                edit { p in
                    let key = Rewards.dayKey(Self.dayDate(minute: op.t))
                    p.rewards.grantRestDay(Self.dayDate(minute: op.t))
                    p.loop.missedDays.removeAll { $0 == key }
                    truth.rest[p.id, default: []].insert(key)
                }
            case .miss:
                edit { p in
                    let key = Rewards.dayKey(Self.dayDate(minute: op.t))
                    if !p.rewards.finishedDays.contains(key) && !p.rewards.restDays.contains(key) && p.loop.resolutions[key] != .moveToTomorrow && !p.loop.missedDays.contains(key) { p.loop.missedDays.append(key) }
                }
            case .resolveMiss:
                edit { p in
                    let action = MissAction.allCases[Int(op.r % 4)]
                    let key = Rewards.dayKey(Self.dayDate(minute: op.t))
                    p.applyMissAction(action, now: Self.dayDate(minute: op.t))
                    if action == .restDay { truth.rest[p.id, default: []].insert(key) }
                    if action == .restDay || action == .moveToTomorrow { p.loop.missedDays.removeAll { $0 == key } }
                }
            case .stats:
                edit { p in
                    p.placement = PlacementResult(shown: ["count20"], inferred: [], unverified: [], startSkillId: "count20",
                                                  startedBelowAgeGuess: false, ageGuess: p.ageGuess, date: Self.clock(op.t))
                    p.streak = op.t; p.lastStreakDay = Rewards.dayKey(Self.dayDate(minute: op.t))
                    p.answerSeconds["add", default: []].append(Double(op.t))
                    truth.stats[p.id] = op.t
                }
            case .skillCheck:
                edit { p in
                    let skill = ["count20", "parts5", "add10"][Int(op.r % 3)]
                    let state: SkillState = [.current, .passedAlone, .mastered][Int((op.r >> 8) % 3)]
                    p.records[skill] = SkillRecord(state: state, lastCheck: Self.clock(op.t))
                    truth.checks[p.id, default: [:]][skill] = (op.t, state)
                }
            case .save:
                break
            case .deliver:
                let others = hub.log.filter { $0.from != op.phone }
                guard !others.isEmpty else { break }
                for _ in 0..<Int.random(in: 1...3, using: &g) {   // the same batch may be picked again: a repeat
                    // A fetch can hold part of one send: records arrive one by one as they are paged in.
                    hub.inboxes[op.phone] += others[Int.random(in: 0..<others.count, using: &g)].records.shuffled(using: &g).filter { _ in Int.random(in: 0..<3, using: &g) > 0 }
                }
            }
            if op.kind != .deliver { phone.save(op.t) }
        }

        // Every record reaches every phone, shuffled and twice, until a full round leaves nothing new to send.
        var g = SeededGenerator(seed: ops.last?.r ?? 0)
        var minute = (ops.last?.t ?? 0) + 1
        var settled = false
        for _ in 0..<10 where !settled {
            let before = hub.log.count
            for p in phones.indices.shuffled(using: &g) {
                for _ in 0..<2 { hub.inboxes[p] += hub.log.filter { $0.from != p }.shuffled(using: &g).flatMap { $0.records.shuffled(using: &g) } }
                phones[p].save(minute); minute += 1
            }
            settled = hub.log.count == before
        }
        var books = phones.map(\.book)
        tamper?(&books)

        var out: [String] = []
        if !settled { out.append("the phones were still sending records after ten rounds") }
        let alive = truth.added.subtracting(truth.removed)
        // Two sessions or stickers of one day sit in the order the phone made them on that phone and in uid order on a phone
        // that merged them, so only their order within a day is set aside. Every other difference fails.
        func byId(_ b: ProfileBook) -> [String: ChildProfile] {
            Dictionary(uniqueKeysWithValues: b.profiles.map { p in
                var q = p
                q.sessionLog.sort { ($0.day, $0.uid) < ($1.day, $1.uid) }
                q.rewards.stickers.sort { ($0.day, $0.uid) < ($1.day, $1.uid) }
                return (p.id, q)
            })
        }
        let first = byId(books[0])
        for (n, b) in books.enumerated() where n > 0 && byId(b) != first { out.append("phone \(n) ends with a different book from phone 0") }
        for (n, b) in books.enumerated() {
            let ids = Set(b.profiles.map(\.id))
            if ids != alive { out.append("phone \(n) holds kids \(ids.count) but \(alive.count) were added and not removed; wrong: \(ids.symmetricDifference(alive).count)") }
        }
        for (n, b) in books.enumerated() {
            for p in b.profiles where alive.contains(p.id) {
                let who = "phone \(n) kid \(p.nickname)"
                if let v = truth.kidRecord[p.id], p.nickname != v.name || p.ageGuess != v.age {
                    out.append("\(who) should be \(v.name) aged \(String(describing: v.age)), the latest edit, not \(p.nickname) aged \(String(describing: p.ageGuess))")
                }
                if let t = truth.stats[p.id], p.placement?.date != Self.clock(t) || p.streak != t || p.lastStreakDay != Rewards.dayKey(Self.dayDate(minute: t)) {
                    out.append("\(who) should hold the placement and streak of minute \(t), holds streak \(p.streak) placed \(String(describing: p.placement?.date))")
                }
                if let v = truth.deadlines[p.id], p.loop.plan.deadline.minutes != v.minutes { out.append("\(who) plan deadline \(p.loop.plan.deadline.minutes) is not the latest edit's \(v.minutes)") }
                check(Set(p.rewards.finishedDays), truth.finished[p.id] ?? [], "finished days", who, &out)
                check(Set(p.rewards.restDays), truth.rest[p.id] ?? [], "rest days", who, &out)
                check(Set(p.sessionLog.map(\.uid)), truth.sessions[p.id] ?? [], "sessions", who, &out)
                check(Set(p.rewards.stickers.map(\.uid)), truth.stickers[p.id] ?? [], "stickers", who, &out)
                if p.sessionLog.count != Set(p.sessionLog.map(\.uid)).count { out.append("\(who) holds a session twice") }
                if p.rewards.stickers.count != Set(p.rewards.stickers.map(\.uid)).count { out.append("\(who) holds a sticker twice") }
                let handled = Set(p.rewards.finishedDays).union(p.rewards.restDays).union(p.loop.resolutions.filter { $0.value == .moveToTomorrow }.keys)
                if !Set(p.loop.missedDays).isDisjoint(with: handled) { out.append("\(who) still has a miss on a finished, rest or moved day") }
                if p.rewards.bloomed * Rewards.flowerStages + p.rewards.flowerStage != p.rewards.finishedDays.count {
                    out.append("\(who) flower counts \(p.rewards.bloomed * Rewards.flowerStages + p.rewards.flowerStage) days, \(p.rewards.finishedDays.count) were finished")
                }
                for (skill, want) in truth.checks[p.id] ?? [:] where p.records[skill]?.lastCheck != Self.clock(want.t) || p.records[skill]?.state != want.state {
                    out.append("\(who) skill \(skill) should hold the check at minute \(want.t) (\(want.state)), holds \(String(describing: p.records[skill]?.state)) at \(String(describing: p.records[skill]?.lastCheck))")
                }
            }
        }
        return out
    }

    private func check(_ got: Set<String>, _ want: Set<String>, _ what: String, _ who: String, _ out: inout [String]) {
        if !want.isSubset(of: got) { out.append("\(who) lost \(what): \(want.subtracting(got).sorted())") }
        if !got.isSubset(of: want) { out.append("\(who) holds \(what) nobody recorded: \(got.subtracting(want).sorted())") }
    }

    // MARK: Failure report

    static func describe(_ op: Op) -> String {
        "minute \(op.t), phone \(["a", "b", "c"][op.phone]): \(op.kind)"
    }

    /// Drops one op at a time while the history still fails, until each remaining op is needed.
    func shortest(phones: Int, ops: [Op], tamper: ((inout [ProfileBook]) -> Void)? = nil) -> [Op] {
        var ops = ops
        var shrunk = true
        while shrunk {
            shrunk = false
            var i = ops.count - 1
            while i >= 0 {
                var trial = ops; trial.remove(at: i)
                if !violations(phones: phones, ops: trial, tamper: tamper).isEmpty { ops = trial; shrunk = true }
                i -= 1
            }
        }
        return ops
    }

    func report(seed: UInt64, phones: Int, ops: [Op], tamper: ((inout [ProfileBook]) -> Void)? = nil) -> String? {
        guard !violations(phones: phones, ops: ops, tamper: tamper).isEmpty else { return nil }
        let small = shortest(phones: phones, ops: ops, tamper: tamper)
        return "seed \(seed) with \(phones) phones breaks the merge rules.\n"
            + violations(phones: phones, ops: small, tamper: tamper).map { "  - \($0)" }.joined(separator: "\n")
            + "\nShortest failing history (\(small.count) of \(ops.count) ops, minutes are the shared clock):\n"
            + small.map { "  \(Self.describe($0))" }.joined(separator: "\n")
            + "\nReplay: MEADOW_SIM_SEED=\(seed) swift test --filter FamilySyncSimulationTests"
    }

    // MARK: Tests

    func testEverySeedEndsWithTheSameBookAndNothingLost() {
        let only = ProcessInfo.processInfo.environment["MEADOW_SIM_SEED"].flatMap { UInt64($0) }
        for seed in only.map({ [$0] }) ?? Self.seeds {
            let (phones, ops) = Self.history(seed: seed)
            if let text = report(seed: seed, phones: phones, ops: ops) { XCTFail(text) }
        }
    }

    func testAHistoryIsTheSameEveryTimeItIsDrawnFromItsSeed() {
        let one = Self.history(seed: 7), two = Self.history(seed: 7)
        XCTAssertEqual(one.phones, two.phones)
        XCTAssertEqual(one.ops.map { "\($0.t) \($0.phone) \($0.kind) \($0.r)" }, two.ops.map { "\($0.t) \($0.phone) \($0.kind) \($0.r)" })
        XCTAssertNotEqual(one.ops.map(\.r), Self.history(seed: 8).ops.map(\.r))
    }

    /// Kid ids are random, so two runs of one seed must still end with the same kids, named and filled the same.
    func testASeedReplaysToTheSameBooks() {
        func summary(_ seed: UInt64) -> [String] {
            let (phones, ops) = Self.history(seed: seed)
            var out: [String] = []
            _ = violations(phones: phones, ops: ops) { books in
                out = books[0].profiles.map { "\($0.nickname) \(String(describing: $0.ageGuess)) \($0.rewards.finishedDays) \($0.sessionLog.map(\.uid).sorted()) \($0.loop.missedDays)" }.sorted()
            }
            return out
        }
        var kept = 0
        for seed in Self.seeds.prefix(20) {
            let first = summary(seed)
            XCTAssertEqual(first, summary(seed), "seed \(seed)")
            kept += first.count
        }
        XCTAssertGreaterThan(kept, 0, "the seeds leave kids to compare")
    }

    /// The simulation is only worth running if it can fail: a phone whose final book lost a finished day must be named
    /// with its seed and a history cut down to the ops that matter.
    func testALostFinishedDayIsReportedWithItsSeedAndAShortHistory() throws {
        let seed: UInt64 = 3
        let (phones, ops) = Self.history(seed: seed)
        let loseADay: (inout [ProfileBook]) -> Void = { books in
            guard var p = books[0].profiles.first(where: { !$0.rewards.finishedDays.isEmpty }) else { return }
            p.rewards.finishedDays.removeLast()
            try? books[0].update(p)
        }
        let text = try XCTUnwrap(report(seed: seed, phones: phones, ops: ops, tamper: loseADay))
        XCTAssertTrue(text.contains("seed 3 "), text)
        XCTAssertTrue(text.contains("lost finished days"), text)
        XCTAssertTrue(text.contains("MEADOW_SIM_SEED=3"), text)
        let shown = text.components(separatedBy: "\n").filter { $0.hasPrefix("  minute") }.count
        XCTAssertLessThan(shown, ops.count / 2, "the history is cut down")
        XCTAssertTrue(text.contains(": finish"), "the finish that the lost day came from stays in")
    }
}
