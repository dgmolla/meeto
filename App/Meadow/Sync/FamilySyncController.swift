import Foundation
import MeadowEngine
import SwiftUI

/// The grown-up's iCloud switch and what it drives. The switch is off until a grown-up turns it on behind the gate;
/// off, no iCloud object exists and the keeper stays device-only. One instance lives in `RootView`.
@MainActor
final class FamilySyncController: ObservableObject {
    static let switchKey = "meadow.familySync.on"
    static var supported: Bool { if #available(iOS 17, *) { return true } else { return false } }

    @Published private(set) var status: FamilySyncStatus = .off
    @Published private(set) var removing = false
    @Published var removeError: String?

    var isOn: Bool { UserDefaults.standard.bool(forKey: Self.switchKey) && Self.supported }

    private var keeper: FamilyBookKeeper?
    private var cloud: AnyObject?
    /// What the app does when other devices' records arrived: merge, save, and plan reminders again.
    var onNews: () -> Void = {}

    /// At launch: resumes sync only if a grown-up turned it on earlier, on a system that can run it.
    func start(keeper: FamilyBookKeeper) {
        self.keeper = keeper
        guard Self.supported else { status = UserDefaults.standard.bool(forKey: Self.switchKey) ? .needsNewerIOS : .off; return }
        if isOn { connect() } else { status = .off }
    }

    func set(_ on: Bool) {
        guard Self.supported else { status = .needsNewerIOS; return }
        if on { UserDefaults.standard.set(true, forKey: Self.switchKey); connect(); onNews() }
        else { disconnect() }
    }

    /// Removes the family's records from iCloud, then turns sync off. Kids stay on this device.
    func removeCloudCopy() {
        guard #available(iOS 17, *) else { return }
        removing = true; removeError = nil
        Task {
            do {
                try await CloudFamilySync.removeCloudCopy()
                disconnect()
            } catch {
                removeError = "Could not remove Meadow's copy. Check your connection and try again."
            }
            removing = false
        }
    }

    private func connect() {
        guard #available(iOS 17, *), let keeper else { return }
        let sync = CloudFamilySync()
        sync.onStatus = { [weak self] s in Task { @MainActor in self?.status = s } }
        sync.onIncoming = { [weak self] in Task { @MainActor in self?.onNews() } }
        sync.onZoneRemoved = { [weak self] in Task { @MainActor in self?.disconnect() } }
        cloud = sync
        keeper.sync = sync
        status = .starting
    }

    private func disconnect() {
        UserDefaults.standard.set(false, forKey: Self.switchKey)
        if #available(iOS 17, *), let sync = cloud as? CloudFamilySync { sync.discardLocalState() }
        cloud = nil
        keeper?.sync = DeviceOnlySync()
        keeper?.forgetLedger()
        status = .off
    }
}
