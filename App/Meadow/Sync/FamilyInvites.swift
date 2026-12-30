import CloudKit
import SwiftUI

/// Where an opened invite link arrives. iOS hands the invite to the scene delegate, which may run before any SwiftUI view
/// exists (the link opened a closed app), so the invite waits here until `RootView` takes it.
@MainActor
final class InviteInbox {
    static let shared = InviteInbox()
    var handler: ((CKShare.Metadata) -> Void)? {
        didSet { if let handler, let waiting { self.waiting = nil; handler(waiting) } }
    }
    private var waiting: CKShare.Metadata?

    func deliver(_ metadata: CKShare.Metadata) {
        if let handler { handler(metadata) } else { waiting = metadata }
    }
}

final class MeadowAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = MeadowSceneDelegate.self
        return configuration
    }
}

final class MeadowSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata { Task { @MainActor in InviteInbox.shared.deliver(metadata) } }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        Task { @MainActor in InviteInbox.shared.deliver(metadata) }
    }
}

/// Apple's share sheet for the family's share: the owner picks people there and can stop sharing. Only people they invite can
/// join, with read and write.
struct FamilyShareSheet: UIViewControllerRepresentable {
    let prompt: FamilySyncController.SharePrompt
    let done: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: prompt.share, container: prompt.container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite]
        controller.delegate = context.coordinator
        controller.modalPresentationStyle = .formSheet
        return controller
    }

    func updateUIViewController(_ controller: UICloudSharingController, context: Context) {}

    final class Coordinator: NSObject, UICloudSharingControllerDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func itemTitle(for csc: UICloudSharingController) -> String? { "Meadow family" }
        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) { done() }
        func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) { done() }
    }
}
