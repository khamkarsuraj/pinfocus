import PinfocusCore
import SwiftUI

/// Pinfocus for iPhone and iPad (#107): a view-only companion. It registers the device with Sync, shows
/// the timer the Mac is running, keeps a Live Activity on the Lock Screen and in the Dynamic Island
/// (#108), and posts the reminders the Mac asked for (#109). There is nothing to tap: the point is to get
/// back to the Mac.
@main
struct PinfocusiOSApp: App {
    @UIApplicationDelegateAdaptor(PhoneAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appDelegate.controller)
                .environmentObject(appDelegate.controller.sync)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                appDelegate.controller.becameActive()
            } else {
                appDelegate.controller.becameInactive()
            }
        }
    }
}
