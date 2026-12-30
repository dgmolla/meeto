import Foundation

/// How two devices' records for one family become one. Every rule is commutative and idempotent, so devices that
/// have seen the same records hold the same family however the records arrived.
public enum FamilyMerge {
    /// Two records with the same id.
    public static func merge(_ a: FamilyRecord, _ b: FamilyRecord) -> FamilyRecord {
        let aIsLater = isLater(a, than: b)
        let first = aIsLater ? a : b, second = aIsLater ? b : a
        var out = first
        out.editedAt = max(a.editedAt, b.editedAt)
        switch (first.body, second.body) {
        case let (.stats(x), .stats(y)):
            out.body = .stats(mergeStats(x, y))
        case let (.reconciled(x), .reconciled(y)):
            out.body = .reconciled(day: laterDay(x, y))
        case let (.progress(skill, x), .progress(_, y)):
            out.body = .progress(skillId: skill, record: mergeSkill(x, y))
        case let (.dayFact(day, x), .dayFact(_, y)):
            out.body = .dayFact(day: day, mergeDay(later: x, other: y))
        case let (.growth(x), .growth(y)):
            out.body = .growth(mergeGrowth(x, y))
        default:
            break   // kid and plan keep the later record whole, which is how the later edit wins; sessions and stickers are whole facts, so equal ids mean equal words
        }
        return out
    }

    /// Later edit wins; at the same instant the record whose encoded text sorts higher does, so both devices pick the same record.
    private static func isLater(_ a: FamilyRecord, than b: FamilyRecord) -> Bool {
        if a.editedAt != b.editedAt { return a.editedAt > b.editedAt }
        return encoded(a) >= encoded(b)
    }

    private static func encoded<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    private static func dayDate(_ key: String?) -> Date? { key.flatMap { Rewards.date(fromDayKey: $0) } }

    private static func laterDay(_ a: String?, _ b: String?) -> String? {
        switch (dayDate(a), dayDate(b)) {
        case let (x?, y?): return x >= y ? a : b
        case (_?, nil): return a
        case (nil, _?): return b
        default: return a ?? b
        }
    }

    private static func laterResult(_ a: PlacementResult?, _ b: PlacementResult?) -> PlacementResult? {
        guard let a else { return b }
        guard let b else { return a }
        return a.date != b.date ? (a.date > b.date ? a : b) : (encoded(a) >= encoded(b) ? a : b)
    }

    /// A placement or streak the other device never made is never lost.
    private static func mergeStats(_ x: FamilyRecord.StatsBody, _ y: FamilyRecord.StatsBody) -> FamilyRecord.StatsBody {
        var z = x
        z.placement = laterResult(x.placement, y.placement)
        z.recheck = laterResult(x.recheck, y.recheck)
        if let day = laterDay(x.lastStreakDay, y.lastStreakDay), day == y.lastStreakDay, day != x.lastStreakDay {
            z.streak = y.streak; z.lastStreakDay = y.lastStreakDay
        } else if x.lastStreakDay == y.lastStreakDay {
            z.streak = max(x.streak, y.streak)
        }
        for (kind, samples) in y.answerSeconds {
            let mine = z.answerSeconds[kind] ?? []
            if samples.count > mine.count || (samples.count == mine.count && mine.lexicographicallyPrecedes(samples)) { z.answerSeconds[kind] = samples }
        }
        return z
    }

    /// The later check wins. A skill never checked on one device loses to one checked on the other; with no check on
    /// either, the further-grown state wins, so a passed skill is not lost to an unchecked one.
    private static func mergeSkill(_ a: SkillRecord, _ b: SkillRecord) -> SkillRecord {
        switch (a.lastCheck, b.lastCheck) {
        case let (x?, y?) where x != y: return x > y ? a : b
        case (_?, nil): return a
        case (nil, _?): return b
        default:
            let ka = [a.state.growthStage, a.reviewCount, a.fadeLevel], kb = [b.state.growthStage, b.reviewCount, b.fadeLevel]
            if ka != kb { return ka.lexicographicallyPrecedes(kb) ? b : a }
            return encoded(a) >= encoded(b) ? a : b
        }
    }

    static func isHandled(_ d: FamilyRecord.DayBody) -> Bool {
        d.finished || d.rest || d.resolution == .moveToTomorrow || d.resolution == .restDay
    }

    /// A finished, rest or moved day is never a miss, so a miss one device recorded before the other's news arrived is dropped.
    private static func mergeDay(later x: FamilyRecord.DayBody, other y: FamilyRecord.DayBody) -> FamilyRecord.DayBody {
        var z = FamilyRecord.DayBody(finished: x.finished || y.finished, rest: x.rest || y.rest, missed: x.missed || y.missed,
                                     resolution: x.resolution ?? y.resolution, doneSentence: x.doneSentence ?? y.doneSentence)
        if isHandled(z) { z.missed = false }
        return z
    }

    /// A day both devices counted grows the flower once: each side's total plus the days only the other side counted.
    private static func mergeGrowth(_ x: FamilyRecord.GrowthBody, _ y: FamilyRecord.GrowthBody) -> FamilyRecord.GrowthBody {
        let xs = Set(x.days), ys = Set(y.days)
        let days = Array(xs.union(ys)).sorted { (dayDate($0) ?? .distantPast, $0) < (dayDate($1) ?? .distantPast, $1) }
        return .init(total: max(x.total + ys.subtracting(xs).count, y.total + xs.subtracting(ys).count), days: days,
                     lastBloomDay: laterDay(x.lastBloomDay, y.lastBloomDay))
    }

    public struct Applied {
        public var book: ProfileBook
        /// Kids whose data changed or who arrived.
        public var changedKids: [String]
        public var removedKids: [String]
        /// Records of kids whose own record has not arrived yet, to try again with the next ones.
        public var waiting: [FamilyRecord]
        public var ledger: FamilyLedger
        public var changed: Bool { !changedKids.isEmpty || !removedKids.isEmpty }
    }

    /// Merges records received from other devices into `book`. Built without `ProfileBook.init`, which keeps three kids.
    public static func apply(_ incoming: [FamilyRecord], to book: ProfileBook, ledger: FamilyLedger, now: Date) -> Applied {
        var ledger = ledger
        var removed: [String] = []
        for r in incoming where r.kind == .tombstone && !ledger.removedKids.contains(r.kidId) {
            ledger.removedKids.insert(r.kidId)
            if book.profiles.contains(where: { $0.id == r.kidId }) { removed.append(r.kidId) }
        }
        var profiles = book.profiles.filter { !removed.contains($0.id) }
        let live = incoming.filter { $0.kind != .tombstone && !ledger.removedKids.contains($0.kidId) }
        let byKid = Dictionary(grouping: live, by: \.kidId)
        var changedKids: [String] = []
        var waiting: [FamilyRecord] = []

        func mergedRecords(local: [FamilyRecord], remote: [FamilyRecord]) -> [String: FamilyRecord] {
            var all = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for r in remote { all[r.id] = all[r.id].map { merge($0, r) } ?? r }
            return all
        }

        for (i, p) in profiles.enumerated() {
            guard let remote = byKid[p.id] else { continue }
            let local = split(p, ledger: ledger, now: now)
            let merged = mergedRecords(local: local, remote: remote)
            guard merged != Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) else { continue }
            if let rebuilt = assemble(kidId: p.id, merged: Array(merged.values), base: p) {
                profiles[i] = rebuilt; changedKids.append(p.id)
                for r in merged.values { ledger.records[r.id] = r }   // keeps the merged edit times, which later edits are judged against
            }
        }
        let known = Set(profiles.map(\.id))
        for kidId in byKid.keys.filter({ !known.contains($0) }).sorted() {
            let records = byKid[kidId] ?? []
            let merged = mergedRecords(local: [], remote: records)
            if let rebuilt = assemble(kidId: kidId, merged: Array(merged.values), base: nil) {
                profiles.append(rebuilt); changedKids.append(kidId)
                for r in merged.values { ledger.records[r.id] = r }
            } else { waiting += records }
        }
        var result = book
        result.adopt(profiles)
        return Applied(book: result, changedKids: changedKids, removedKids: removed, waiting: waiting, ledger: ledger)
    }

    private static func split(_ p: ChildProfile, ledger: FamilyLedger, now: Date) -> [FamilyRecord] {
        FamilyRecords.split(p, previous: ledger.records, now: now)
    }

    /// A kid from merged records. Settings that stay on a device (`alertedDay`, `doneNotedDay`) are kept from `base`.
    /// Lists are put in day order, and a day's sessions and stickers in their places in the day, so devices that merged the
    /// same records hold the same kid as the device that made them.
    static func assemble(kidId: String, merged: [FamilyRecord], base: ChildProfile?) -> ChildProfile? {
        guard let kid = merged.compactMap({ r -> FamilyRecord.KidBody? in if case let .kid(b) = r.body { return b } else { return nil } }).first else { return nil }
        var p = base ?? ChildProfile(id: kidId, nickname: kid.nickname)
        p.nickname = kid.nickname; p.ageGuess = kid.ageGuess
        p.records = [:]; p.sessionLog = []
        p.rewards.stickers = []
        p.rewards.finishedDays = []; p.rewards.restDays = []
        p.loop.missedDays = []; p.loop.resolutions = [:]; p.loop.lastDoneDay = nil; p.loop.lastDoneSentence = nil
        var sessions: [(String, SessionLogEntry)] = [], stickers: [(String, EarnedSticker)] = []
        var doneDays: [(String, String)] = []
        var growthDays: [String] = []
        for r in merged {
            switch r.body {
            case let .plan(b):
                p.loop.plan = b.plan; p.loop.setUp = b.setUp; p.loop.smallerGoalThrough = b.smallerGoalThrough
            case let .stats(b):
                p.placement = b.placement; p.recheck = b.recheck; p.streak = b.streak; p.lastStreakDay = b.lastStreakDay
                p.answerSeconds = b.answerSeconds
            case let .reconciled(day): p.loop.lastReconciledDay = day
            case let .progress(skill, record): p.records[skill] = record
            case let .session(e): sessions.append((r.id, e))
            case let .sticker(s): stickers.append((r.id, s))
            case let .dayFact(day, d):
                if d.finished { p.rewards.finishedDays.append(day) }
                if d.rest { p.rewards.restDays.append(day) }
                if d.missed { p.loop.missedDays.append(day) }
                if let res = d.resolution { p.loop.resolutions[day] = res }
                if let s = d.doneSentence { doneDays.append((day, s)) }
            case let .growth(g):
                p.rewards.flowerStage = g.total % Rewards.flowerStages
                p.rewards.bloomed = g.total / Rewards.flowerStages
                p.rewards.lastBloomDay = g.lastBloomDay
                growthDays = g.days
            case .kid, .tombstone: break
            }
        }
        // The flower's total can arrive before the day records it counted. A day it counts is finished, so it is kept here:
        // otherwise this phone's own growth record would claim the total over fewer days, and the days arriving later
        // would be counted again.
        for day in growthDays where !p.rewards.finishedDays.contains(day) { p.rewards.finishedDays.append(day) }
        func dayOrder(_ a: String, _ b: String) -> Bool {
            (Rewards.date(fromDayKey: a) ?? .distantPast, a) < (Rewards.date(fromDayKey: b) ?? .distantPast, b)
        }
        p.rewards.finishedDays.sort(by: dayOrder); p.rewards.restDays.sort(by: dayOrder); p.loop.missedDays.sort(by: dayOrder)
        // Two phones can give one day the same place, so the record id breaks the tie. One stored before places existed has
        // none and sorts first, by its record id.
        func listOrder<T: PlacedInDay>(_ a: (String, T), _ b: (String, T)) -> Bool {
            guard a.1.day == b.1.day else { return dayOrder(a.1.day, b.1.day) }
            return (a.1.placeInDay ?? -1, a.0) < (b.1.placeInDay ?? -1, b.0)
        }
        p.sessionLog = sessions.sorted(by: listOrder).map(\.1)
        p.rewards.stickers = stickers.sorted(by: listOrder).map(\.1)
        if let latest = doneDays.sorted(by: { dayOrder($0.0, $1.0) }).last { p.loop.lastDoneDay = latest.0; p.loop.lastDoneSentence = latest.1 }
        return p
    }
}

/// A session or a sticker, which every device lists by day and then by its place in the day (`FamilyMerge.assemble`).
protocol PlacedInDay {
    var day: String { get }
    var placeInDay: Int? { get }
}

extension SessionLogEntry: PlacedInDay {}
extension EarnedSticker: PlacedInDay {}

extension Array where Element: PlacedInDay {
    /// One more than the highest place held for `day`, not the day's count: a phone holding only part of another phone's
    /// day would otherwise give a new one a place already taken, and the merge could sort it before an earlier one.
    func nextPlace(on day: String) -> Int {
        (lazy.filter { $0.day == day }.compactMap(\.placeInDay).max() ?? -1) + 1
    }
}
