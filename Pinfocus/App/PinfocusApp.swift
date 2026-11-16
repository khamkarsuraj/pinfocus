import SwiftUI

/// SwiftUI lifecycle with an AppKit delegate that owns the windows and status item.
/// There is no main `WindowGroup`: pins and the menu bar chip are the UI; Settings is the only full window.
@main
struct PinfocusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environmentObject(appDelegate.settings)
                .environmentObject(appDelegate.engine)
                .environmentObject(appDelegate.soundPlayer)
                .environmentObject(appDelegate.launchAtLogin)
                .environmentObject(appDelegate.onboarding)
                .environmentObject(appDelegate.softwareUpdates)
                .environmentObject(appDelegate.syncController)
        }
    }
}
