import Foundation

/// What a grown-up sees under the iCloud switch. `off` is the default and the only state that has never touched iCloud.
enum FamilySyncStatus: Equatable {
    case off
    case needsNewerIOS
    case starting
    case noAccount
    case restricted
    case iCloudFull
    case problem
    case upToDate(Date)

    /// The words under the switch: plain, one sentence, no jargon.
    var line: String {
        switch self {
        case .off: return "Off. Kids stay on this device only."
        case .needsNewerIOS: return "Needs iOS 17 or later. Kids stay on this device only."
        case .starting: return "Turning on…"
        case .noAccount: return "Sign in to iCloud in the Settings app to sync."
        case .restricted: return "iCloud is turned off for Meadow on this device."
        case .iCloudFull: return "The iCloud that keeps your family's kids is full, so syncing is paused. The grown-up who owns that iCloud can free some space."
        case .problem: return "Could not reach iCloud. Meadow tries again by itself."
        case .upToDate(let date): return "On. Last checked \(date.formatted(date: .omitted, time: .shortened))."
        }
    }
}
