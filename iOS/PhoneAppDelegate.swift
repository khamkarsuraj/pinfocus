import PinfocusCore
import UIKit

/// Owns the sync controller and receives iCloud's silent push (#103). The push wakes the app in the
/// background for a few seconds: long enough to read the store and update the Live Activity.
@MainActor
final class PhoneAppDelegate: NSObject, UIApplicationDelegate {
    let controller = PhoneSyncController()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        controller.start()
        application.registerForRemoteNotifications()
        return true
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        Task { @MainActor in
            let changed = await controller.didReceiveRemoteNotification()
            completionHandler(changed ? .newData : .noData)
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        controller.pushRegistered()
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        controller.pushRegistrationFailed(error)
    }
}
