import PinfocusCore
import SwiftUI

/// The one screen (#107): the Mac's phase, round and remaining time with a ring, or a short note on how
/// to turn Sync on when nothing is running. No controls.
struct ContentView: View {
    @EnvironmentObject private var controller: PhoneSyncController
    @EnvironmentObject private var sync: SyncEngine

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = controller.shown, snapshot.isActive {
                    VStack(spacing: 0) {
                        TimerScreen(snapshot: snapshot)
                        if controller.liveActivitiesOff {
                            SettingsHint(text: "Live Activities are off for Pinfocus, so there is no Lock Screen banner.")
                                .padding(.bottom, 16)
                        }
                    }
                } else {
                    EmptyScreen(
                        accountStatus: sync.accountStatus,
                        pushStatus: controller.pushStatus,
                        error: sync.lastError,
                        notificationsDenied: controller.notificationsDenied
                    )
                }
            }
            .navigationTitle("Pinfocus")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// The running or paused timer. Redraws once a second from a timeline, like the Mac's pin.
struct TimerScreen: View {
    let snapshot: TimerSnapshot

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = snapshot.remaining(at: context.date)
            VStack(spacing: 24) {
                Spacer()
                ZStack {
                    Circle()
                        .stroke(.quaternary, lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: progress(remaining: remaining))
                        .stroke(tint, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.3), value: snapshot.phase)
                    VStack(spacing: 4) {
                        Text(PinTimeFormatter.clock(remaining))
                            .font(.system(size: 56, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(snapshot.state == .paused ? .secondary : .primary)
                        Text(snapshot.state == .paused ? "Paused" : snapshot.phase.displayName)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 260, height: 260)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(snapshot.state == .paused ? "Paused" : snapshot.phase.displayName)
                .accessibilityValue("\(PinTimeFormatter.spoken(remaining)) remaining")
                Text("Round \(snapshot.round) of \(snapshot.roundsPerSet)")
                    .font(.headline)
                Label("Synced from \(snapshot.controllerName)", systemImage: "icloud")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(
                    "Reminders: \(snapshot.reminderFrequency.displayName.lowercased()). "
                        + "Change this in Pinfocus on your Mac, in Settings › Sync."
                )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 24)
            }
        }
    }

    /// The Mac's ring colour: the accent for focus, softened for breaks, grey while paused.
    private var tint: Color {
        AccentColor.ringColor(snapshot.accentHex, phase: snapshot.phase, state: snapshot.state)
    }

    /// Elapsed fraction, so the ring fills as time passes.
    private func progress(remaining: TimeInterval) -> Double {
        guard snapshot.phaseDuration > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / snapshot.phaseDuration))
    }
}

/// Nothing is running: how to get a timer here, and what is in the way.
struct EmptyScreen: View {
    let accountStatus: SyncAccountStatus?
    let pushStatus: String?
    let error: String?
    let notificationsDenied: Bool

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "pin.circle")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.secondary)
            Text("No timer running")
                .font(.title2.weight(.semibold))
            if PhoneSyncController.isRunningOnMac {
                Text("On a Mac, use Pinfocus for Mac. This iPad version does not sync from here.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 32)
            }
            Text(
                "On your Mac, open Pinfocus › Settings › Sync, turn Sync on and switch this \(deviceWord) on. "
                    + "The countdown then shows here and on the Lock Screen."
            )
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)
            if let accountStatus, accountStatus != .available {
                Label(accountStatus.displayName, systemImage: "exclamationmark.icloud")
                    .foregroundStyle(.secondary)
            }
            if let pushStatus, pushStatus != "Registered" {
                Label("Updates \(pushStatus.lowercased())", systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 32)
            }
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            if notificationsDenied {
                SettingsHint(text: "Reminders are off for Pinfocus.")
            }
            Spacer()
        }
    }

    private var deviceWord: String {
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    }
}

/// A short line and a way into the app's page in Settings, for a permission that is off.
struct SettingsHint: View {
    let text: String

    var body: some View {
        VStack(spacing: 6) {
            Label(text, systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Settings…") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.footnote)
        }
        .padding(.horizontal, 32)
    }
}
