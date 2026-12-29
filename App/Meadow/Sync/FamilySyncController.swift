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
        guard Self.supported else { status = .needsNewerIOS; return }
        if isOn { connect() } else { status = .off }
    }

    func set(_ on: Bool) {
        guard Self.supported else { status = .needsNewerIOS; return }
        if on {
            guard cloud == nil else { return }
            UserDefaults.standard.set(true, forKey: Self.switchKey)
            connect()
            // The family's copy may be empty or behind after sync was off, so every record goes again, on its kept edit time.
            keeper?.resendEverything()
            onNews()
        } else { disconnect() }
    }

    /// Removes the family's records from iCloud, then turns sync off. Kids stay on this device.
    func removeCloudCopy() {
        guard #available(iOS 17, *) else { return }
        removing = true; removeError = nil
        Task {
            do {
                if !LaunchOptions.current.standInSync { try await CloudFamilySync.removeCloudCopy() }
                disconnect()
            } catch {
                removeError = "Could not remove Meadow's copy. Check your connection and try again."
            }
            removing = false
        }
    }

    private func connect() {
        guard #available(iOS 17, *), let keeper else { return }
        #if DEBUG
        if LaunchOptions.current.standInSync {
            let sync = StandInSync()
            cloud = sync
            keeper.sync = sync
            status = .upToDate(AppClock.now)
            if LaunchOptions.current.standInAccountLost {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.accountLost() }
            }
            return
        }
        #endif
        let sync = CloudFamilySync()
        sync.onAccountLost = { [weak self] in Task { @MainActor in self?.accountLost() } }
        sync.onStatus = { [weak self] s in Task { @MainActor in self?.status = s } }
        sync.onIncoming = { [weak self] in Task { @MainActor in self?.onNews() } }
        sync.onZoneRemoved = { [weak self] in Task { @MainActor in self?.disconnect() } }
        cloud = sync
        keeper.sync = sync
        status = .starting
    }

    /// The Apple Account signed out or switched: the family's copy belongs to the other account, so sync turns itself off.
    private func accountLost() {
        disconnect()
        status = .noAccount
    }

    private func disconnect() {
        UserDefaults.standard.set(false, forKey: Self.switchKey)
        if #available(iOS 17, *), let sync = cloud as? CloudFamilySync { sync.discardLocalState() }
        cloud = nil
        keeper?.sync = DeviceOnlySync()
        status = .off
    }
}

#if DEBUG
/// What `-uitest-familysync` connects to: it reports sync as on and carries nothing anywhere.
final class StandInSync: FamilySync {
    let mode = FamilySyncMode.family
    func send(_ records: [FamilyRecord]) {}
    func fetch() -> [FamilyRecord] { [] }
}
#endif
