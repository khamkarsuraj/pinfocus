import SwiftUI

/// SwiftUI lifecycle with an AppKit delegate that owns the windows and status item.
/// There is no main `WindowGroup`: pins and the menu bar chip are the UI; Settings is the only full window.
@main
struct PinfocusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsPlaceholderView()
                .environmentObject(appDelegate.settings)
                .environmentObject(appDelegate.engine)
        }
    }
}

/// Placeholder until the Settings window (M4) lands.
struct SettingsPlaceholderView: View {
    @EnvironmentObject private var engine: TimerEngine
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        VStack(spacing: 8) {
            Text("Pinfocus settings arrive in M4.")
            Text("\(engine.phase.displayName) · round \(engine.round) of \(engine.roundsPerSet)")
                .foregroundStyle(.secondary)
                .font(.callout)
            // The way back after "Hide pins" until the menu bar popover (M3) exists.
            Toggle("Show pins", isOn: $settings.pinsVisible)
                .padding(.top, 8)
        }
        .padding(32)
        .frame(minWidth: 360, minHeight: 200)
    }
}
