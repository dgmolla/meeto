import Foundation
import MeadowEngine

/// Up to three kid profiles, stored locally on the device. Synthetic data only for now; nothing is sent anywhere.
struct ProfileStore {
    private let bookKey = "meadow.profiles.v1"
    private let legacyKey = "meadow.profile.v0"
    private let defaults = UserDefaults.standard

    /// `reset` clears everything. `seedDemo` then adds one synthetic profile (UI tests only).
    func load(reset: Bool, seedDemo: Bool) -> ProfileBook {
        if reset { defaults.removeObject(forKey: bookKey); defaults.removeObject(forKey: legacyKey) }
        if let data = defaults.data(forKey: bookKey), let book = try? JSONDecoder().decode(ProfileBook.self, from: data) { return book }
        // Migrate the single v0 profile, if there is one.
        if let data = defaults.data(forKey: legacyKey), let old = try? JSONDecoder().decode(ChildProfile.self, from: data) {
            let book = ProfileBook(profiles: [old], activeId: old.id)
            save(book)
            return book
        }
        var book = ProfileBook()
        if seedDemo { _ = try? book.add(nickname: "Maya", ageGuess: 7, records: PlacementStub.synthetic().records) }
        return book
    }

    func save(_ book: ProfileBook) {
        if let data = try? JSONEncoder().encode(book) { defaults.set(data, forKey: bookKey) }
    }
}
