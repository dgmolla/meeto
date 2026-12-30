import Foundation

/// The close-of-day rewards: a sticker per finished session, a flower that grows because the day was finished,
/// and a streak of finished days that parent-granted rest days do not break.
/// Rewards come only after "done", never on an item (docs/product/engagement-vs-rigor.md). All counts are
/// placeholders, tuned in the pilot.
public enum Rewards {
    /// Stickers a kid can earn, in the order they are handed out. Placeholder art names.
    public static let stickerCatalog = ["sun", "ladybug", "rainbow", "cloud", "star", "leaf", "tortoise", "hare", "moon", "drop", "heart", "pawprint"]
    /// Days of finishing it takes one flower to bloom. Placeholder.
    public static let flowerStages = 5

    public static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    static func date(fromDayKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}

public struct EarnedSticker: Codable, Equatable {
    /// The art's name from the catalog.
    public var id: String
    public var day: String
    /// Names this one sticker on every device: random for a new sticker, so two devices that earn the same art on the
    /// same day keep two. A sticker stored before this field gets a name made from its words, the same on every device.
    public var uid: String
    /// Its place among its day's stickers, set by `finishSession`; nil for one stored before this field.
    public var placeInDay: Int?

    public init(id: String, day: String, uid: String = UUID().uuidString, placeInDay: Int? = nil) {
        self.id = id; self.day = day; self.uid = uid; self.placeInDay = placeInDay
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        day = try c.decode(String.self, forKey: .day)
        uid = try c.decodeIfPresent(String.self, forKey: .uid) ?? LegacyName.of("sticker/\(day)/\(id)")
        placeInDay = try c.decodeIfPresent(Int.self, forKey: .placeInDay)
    }
}

/// A stable name for something stored before it had one: the same words give the same name on every device, without
/// putting the words (a first-try count, say) into an id.
enum LegacyName {
    static func of(_ words: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325   // FNV-1a
        for b in words.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return "old-" + String(h, radix: 16)
    }
}

/// How one day shows in the week strip on the close screen.
public enum DayMark: Equatable {
    case finished, rest, none
}

public struct WeekDay: Equatable {
    public let initial: String
    public let mark: DayMark
    public let isToday: Bool
}

/// One kid's reward state. Stored with the profile, on the device only.
public struct RewardBook: Codable, Equatable {
    public var finishedDays: [String] = []
    public var restDays: [String] = []
    public var stickers: [EarnedSticker] = []
    /// How far the current flower has grown, 0 to `flowerStages`. At the top it blooms and a new seed starts.
    public var flowerStage = 0
    /// Flowers that have fully bloomed so far: the collectible.
    public var bloomed = 0
    /// The day the current bloom happened, so a second session that day still shows the flower in bloom.
    public var lastBloomDay: String?

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        finishedDays = try c.decodeIfPresent([String].self, forKey: .finishedDays) ?? []
        restDays = try c.decodeIfPresent([String].self, forKey: .restDays) ?? []
        stickers = try c.decodeIfPresent([EarnedSticker].self, forKey: .stickers) ?? []
        flowerStage = try c.decodeIfPresent(Int.self, forKey: .flowerStage) ?? 0
        bloomed = try c.decodeIfPresent(Int.self, forKey: .bloomed) ?? 0
        lastBloomDay = try c.decodeIfPresent(String.self, forKey: .lastBloomDay)
    }

    /// Finished days in the current run, ending today or yesterday. A rest day bridges a gap but adds nothing.
    /// Today not being finished yet never breaks the run, because the day is not over.
    public func streak(today: Date) -> Int {
        let finished = Set(finishedDays), rest = Set(restDays)
        var count = 0
        var cursor = today
        for offset in 0..<400 {
            let key = Rewards.dayKey(cursor)
            if finished.contains(key) { count += 1 }
            else if rest.contains(key) { /* bridges, adds nothing */ }
            else if offset > 0 { break }   // today is allowed to be open; any earlier gap ends the run
            guard let previous = Calendar.current.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    /// The last seven days ending today, for the strip on the close screen.
    public func week(today: Date) -> [WeekDay] {
        let finished = Set(finishedDays), rest = Set(restDays)
        let symbols = Calendar.current.veryShortWeekdaySymbols
        return (0..<7).reversed().compactMap { back -> WeekDay? in
            guard let day = Calendar.current.date(byAdding: .day, value: -back, to: today) else { return nil }
            let key = Rewards.dayKey(day)
            let mark: DayMark = finished.contains(key) ? .finished : (rest.contains(key) ? .rest : .none)
            let weekday = Calendar.current.component(.weekday, from: day)
            return WeekDay(initial: symbols[weekday - 1], mark: mark, isToday: back == 0)
        }
    }

    /// A parent grants a rest day: that day does not break the streak. It never takes a reward away: if the kid
    /// finishes a session on a rest day anyway, the sticker, the flower and the streak count as on any day.
    public mutating func grantRestDay(_ date: Date) {
        let key = Rewards.dayKey(date)
        if !restDays.contains(key) { restDays.append(key) }
    }

    public func hasRestDay(_ date: Date) -> Bool { restDays.contains(Rewards.dayKey(date)) }

    /// What finishing a session earns. A sticker every session; the flower and the streak count the day once.
    public struct Earned: Equatable {
        public let sticker: EarnedSticker
        public let flowerStage: Int
        public let flowerJustBloomed: Bool
        public let flowerGrewToday: Bool
        public let streak: Int
        public let week: [WeekDay]
    }

    public mutating func finishSession(on date: Date) -> Earned {
        let key = Rewards.dayKey(date)
        let sticker = EarnedSticker(id: Rewards.stickerCatalog[stickers.count % Rewards.stickerCatalog.count], day: key,
                                    placeInDay: stickers.nextPlace(on: key))
        stickers.append(sticker)
        var grew = false, bloomedNow = false
        if !finishedDays.contains(key) {
            finishedDays.append(key)
            grew = true
            flowerStage += 1
            if flowerStage >= Rewards.flowerStages { bloomedNow = true; bloomed += 1; flowerStage = 0; lastBloomDay = key }
        }
        // A later session on the day of the bloom still shows the flower in bloom, not a fresh seed.
        let showsBloom = bloomedNow || (!grew && lastBloomDay == key)
        return Earned(sticker: sticker, flowerStage: showsBloom ? Rewards.flowerStages : flowerStage, flowerJustBloomed: showsBloom,
                      flowerGrewToday: grew, streak: streak(today: date), week: week(today: date))
    }

    /// Older profiles had only a streak count and the last day. Rebuild that run so it is not lost.
    mutating func migrateLegacyStreak(count: Int, lastDay: String?) {
        guard finishedDays.isEmpty, count > 0, let lastDay, let last = Rewards.date(fromDayKey: lastDay) else { return }
        for back in 0..<count {
            if let d = Calendar.current.date(byAdding: .day, value: -back, to: last) { finishedDays.append(Rewards.dayKey(d)) }
        }
    }
}
