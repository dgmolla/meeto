import CloudKit
import Foundation
import MeadowEngine
import SwiftUI

/// The grown-up's iCloud switch and what it drives. The switch is off until a grown-up turns it on behind the gate;
/// off, no iCloud object exists and the keeper stays device-only. One instance lives in `RootView`.
@MainActor
final class FamilySyncController: ObservableObject {
    static let switchKey = "meadow.familySync.on"
    static var supported: Bool { if #available(iOS 17, *) { return true } else { return false } }

    /// Where a joined family's zone lives: the owner's name and the zone's name, kept so a relaunch reconnects to it.
    static let joinedOwnerKey = "meadow.familySync.joinedOwner"
    static let joinedZoneKey = "meadow.familySync.joinedZone"

    /// An invite this device opened and a grown-up has not yet answered.
    struct Invite { var metadata: CKShare.Metadata? }

    @Published private(set) var status: FamilySyncStatus = .off
    #if DEBUG
    /// How many iCloud fetches have finished with their status set, shown to UI tests as `icloudFetchesDone`.
    @Published private(set) var fetchesFinished = 0
    #endif
    @Published var invite: Invite?
    /// What the share sheet is shown for: the family's share and its container, ready once the owner asks to invite.
    @Published var sharePrompt: SharePrompt?
    @Published private(set) var preparingInvite = false
    @Published var inviteError: String?
    @Published private(set) var leaving = false
    /// Shown where Join was pressed, not under the owner's invite row, which a joining grown-up never sees.
    @Published private(set) var joining = false
    @Published var joinError: String?
    private static let joinFailed = "Check your connection and open the invite again."
    @Published private(set) var removing = false
    @Published var removeError: String?

    var isOn: Bool { UserDefaults.standard.bool(forKey: Self.switchKey) && Self.supported }
    /// True while this device reads another Apple Account's family instead of its own.
    @Published private(set) var joined = false

    private var keeper: FamilyBookKeeper?
    private var cloud: AnyObject?
    /// What the app does when other devices' records arrived: merge, save, and plan reminders again.
    var onNews: () -> Void = {}

    /// At launch: resumes sync only if a grown-up turned it on earlier, on a system that can run it.
    func start(keeper: FamilyBookKeeper) {
        self.keeper = keeper
        guard Self.supported else { status = .needsNewerIOS; return }
        joined = UserDefaults.standard.string(forKey: Self.joinedZoneKey) != nil
        if isOn { connect() } else { status = .off }
    }

    /// The family's zone this device joined, kept while its switch is off.
    private var joinedZone: CKRecordZone.ID? {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: Self.joinedZoneKey).flatMap { zone in
            defaults.string(forKey: Self.joinedOwnerKey).map { CKRecordZone.ID(zoneName: zone, ownerName: $0) }
        }
    }

    struct SharePrompt: Identifiable { let id = UUID(); let share: CKShare; let container: CKContainer }

    /// A grown-up opened an invite link. Nothing happens until they pass the gate and say yes (`acceptInvite`).
    /// An invite to this Apple Account's own family (the owner tapped the link they sent) is dropped: joining it would swap the
    /// working sync for a participant's that never sees the owner's own zone.
    func receive(_ metadata: CKShare.Metadata) {
        guard metadata.participantRole != .owner else { return }
        hold(Invite(metadata: metadata))
    }

    /// Every invite waits here for a grown-up, the UI tests' stand-in too, so a build without family invites drops each one
    /// before the gate shows.
    func hold(_ pending: Invite) {
        guard FamilyInvites.available else { return }
        invite = pending
    }

    /// Joins the family the invite names. Kids on this device stay and are sent to the family, which sends its kids back.
    func acceptInvite() {
        guard Self.supported, let pending = invite else { invite = nil; return }
        invite = nil
        guard #available(iOS 17, *) else { return }
        joinError = nil
        #if DEBUG
        if LaunchOptions.current.standInSync, pending.metadata == nil {
            if LaunchOptions.current.standInJoinFails { joinError = Self.joinFailed; return }
            join(zone: CKRecordZone.ID(zoneName: "MeadowFamily", ownerName: "stand-in-owner"))
            return
        }
        #endif
        guard let metadata = pending.metadata else { return }
        joining = true
        Task {
            do {
                try await CloudFamilySync.accept(metadata)
                join(zone: metadata.share.recordID.zoneID)
            } catch {
                joinError = Self.joinFailed
            }
            joining = false
        }
    }

    private func join(zone: CKRecordZone.ID) {
        if cloud != nil { disconnect(forgetFamily: true) }
        UserDefaults.standard.set(zone.ownerName, forKey: Self.joinedOwnerKey)
        UserDefaults.standard.set(zone.zoneName, forKey: Self.joinedZoneKey)
        UserDefaults.standard.set(true, forKey: Self.switchKey)
        joined = true
        connect()
        keeper?.resendEverything()
        onNews()
    }

    /// Makes the family's share and hands it to Apple's share sheet, where the owner picks who to invite and can stop sharing.
    func prepareInvite() {
        guard #available(iOS 17, *), FamilyInvites.available, isOn, !joined, !preparingInvite else { return }
        preparingInvite = true; inviteError = nil
        Task {
            do {
                let (share, container) = try await CloudFamilySync.familyShare()
                sharePrompt = SharePrompt(share: share, container: container)
            } catch {
                inviteError = "Could not prepare the invite. Check your connection and try again."
            }
            preparingInvite = false
        }
    }

    /// Leaves another Apple Account's family. Kids stay on this device and stop matching the family's other devices.
    func leaveFamily() {
        guard #available(iOS 17, *) else { return }
        leaving = true; removeError = nil
        Task {
            do {
                // Straight to the kept zone, so a device whose switch is off leaves without sending its kids on the way out.
                if let zone = joinedZone, !LaunchOptions.current.standInSync { try await CloudFamilySync.leave(zone: zone) }
                disconnect(forgetFamily: true)
            } catch {
                removeError = "Could not leave this family. Check your connection and try again."
            }
            leaving = false
        }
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
        } else { disconnect(forgetFamily: false) }
    }

    /// Removes the family's records from iCloud, then turns sync off. Kids stay on this device.
    func removeCloudCopy() {
        guard #available(iOS 17, *) else { return }
        removing = true; removeError = nil
        Task {
            do {
                if !LaunchOptions.current.standInSync { try await CloudFamilySync.removeCloudCopy() }
                disconnect(forgetFamily: true)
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
        let sync = CloudFamilySync(joining: joinedZone)
        sync.onAccountLost = { [weak self] in Task { @MainActor in self?.accountLost() } }
        sync.onStatus = { [weak self] s in Task { @MainActor in self?.status = s } }
        sync.onIncoming = { [weak self] in Task { @MainActor in self?.onNews() } }
        sync.onZoneRemoved = { [weak self] in Task { @MainActor in self?.disconnect(forgetFamily: true) } }
        #if DEBUG
        sync.onFetchFinished = { [weak self] in Task { @MainActor in self?.fetchesFinished += 1 } }
        #endif
        cloud = sync
        keeper.sync = sync
        status = .starting
    }

    /// The Apple Account signed out or switched: the family's copy belongs to the other account, so sync turns itself off.
    private func accountLost() {
        disconnect(forgetFamily: true)
        status = .noAccount
    }

    /// Turning the switch off keeps the joined family, so turning it on again rejoins it instead of starting a new zone of this
    /// grown-up's own; leaving, the family's zone going, or the Apple Account going forgets it.
    private func disconnect(forgetFamily: Bool) {
        UserDefaults.standard.set(false, forKey: Self.switchKey)
        if forgetFamily {
            UserDefaults.standard.removeObject(forKey: Self.joinedOwnerKey)
            UserDefaults.standard.removeObject(forKey: Self.joinedZoneKey)
            joined = false
        }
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
