import Foundation

/// The kid profiles (three added on a device; a merged family may hold more), kept on the device in one file. Nothing is sent anywhere.
///
/// The file is written whole on every save (`.atomic`: a new file, then a rename), so a change is on disk when `save`
/// returns. Earlier builds kept the book in UserDefaults, which takes a write at once but puts it on disk only later:
/// an app reinstalled in that window opened with the change gone, and a removed kid came back.
public struct ProfileStore {
    public let file: URL
    private let defaults: UserDefaults
    /// Where earlier builds kept the book, and before that the single v0 profile.
    static let bookKey = "meadow.profiles.v1"
    static let legacyKey = "meadow.profile.v0"

    public init(file: URL = URL.applicationSupportDirectory.appending(path: "profiles.json"), defaults: UserDefaults = .standard) {
        self.file = file
        self.defaults = defaults
    }

    /// `reset` clears everything. `seedDemo` then adds one synthetic profile (UI tests only).
    public func load(reset: Bool = false, seedDemo: Bool = false) -> ProfileBook {
        if reset { try? FileManager.default.removeItem(at: file); removeEarlierCopies() }
        if let data = try? Data(contentsOf: file), let book = try? JSONDecoder().decode(ProfileBook.self, from: data) { return book }
        if let book = earlierBook() {
            // Moved, not copied: a kid removed later must not stay behind in the earlier copy.
            if save(book) { removeEarlierCopies() }
            return book
        }
        var book = ProfileBook()
        if seedDemo { _ = try? book.add(nickname: "Maya", ageGuess: 7, records: PlacementStub.synthetic().records) }
        return book
    }

    @discardableResult
    public func save(_ book: ProfileBook) -> Bool {
        guard let data = try? JSONEncoder().encode(book) else { return false }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func earlierBook() -> ProfileBook? {
        if let data = defaults.data(forKey: Self.bookKey), let book = try? JSONDecoder().decode(ProfileBook.self, from: data) { return book }
        if let data = defaults.data(forKey: Self.legacyKey), let old = try? JSONDecoder().decode(ChildProfile.self, from: data) {
            return ProfileBook(profiles: [old], activeId: old.id)
        }
        return nil
    }

    private func removeEarlierCopies() {
        defaults.removeObject(forKey: Self.bookKey)
        defaults.removeObject(forKey: Self.legacyKey)
    }
}
