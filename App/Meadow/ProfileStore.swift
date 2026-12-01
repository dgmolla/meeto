import Foundation
import MeadowEngine

/// One kid profile, stored locally on the device. Synthetic data only in v0; nothing is sent anywhere.
struct ProfileStore {
    private let key = "meadow.profile.v0"
    private let defaults = UserDefaults.standard

    func load(reset: Bool) -> ChildProfile {
        if reset { defaults.removeObject(forKey: key) }
        if let data = defaults.data(forKey: key), let p = try? JSONDecoder().decode(ChildProfile.self, from: data) { return p }
        return PlacementStub.synthetic()
    }

    func save(_ profile: ChildProfile) {
        if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: key) }
    }
}
