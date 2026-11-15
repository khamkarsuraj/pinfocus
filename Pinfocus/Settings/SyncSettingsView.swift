import AppKit
import PinfocusCore
import SwiftUI

/// Settings › Sync (#105): the iCloud toggle, the reminder frequency for iPhone and iPad, and the device
/// list in three groups, each device with a toggle. The list and the toggles are cached locally, so the
/// pane is filled on launch before iCloud answers. Off by default; nothing here runs until it is on.
struct SyncSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var controller: SyncController

    var body: some View {
        SyncSettingsForm(settings: settings, sync: controller.sync, pushStatus: controller.pushStatus)
    }
}

/// The form itself, over the engine it observes. Split out so the engine is an `ObservedObject` (an
/// `EnvironmentObject` cannot be reached through another object).
struct SyncSettingsForm: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var sync: SyncEngine
    /// From `SyncController`: whether iCloud's silent push can reach this Mac.
    var pushStatus: String?
    var now: () -> Date = { Date() }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $settings.syncEnabled) {
                    Text("Sync timer with my other devices")
                    Text("Shares the running timer through your iCloud account. Nothing leaves it.")
                }
                .accessibilityHint("Shares this Mac's timer with your iPhone, iPad and other Macs")
                statusRow
            }
            Section {
                Picker(selection: $settings.syncReminderFrequency) {
                    ForEach(ReminderFrequency.allCases, id: \.self) { frequency in
                        Text(frequency.displayName).tag(frequency)
                    }
                } label: {
                    Text("Remind me on iPhone and iPad")
                    Text("A Lock Screen reminder while a phase runs. The countdown is always there.")
                }
                .disabled(!settings.syncEnabled)
            }
            Section("This Mac") {
                Label {
                    Text(sync.thisDevice.name)
                    Text(sync.thisDevice.model)
                } icon: {
                    Image(systemName: SyncDevice.Kind.mac.symbolName)
                }
                .accessibilityElement(children: .combine)
                Toggle(isOn: $settings.syncFollowsOtherMacs) {
                    Text("Follow timers started on other Macs")
                    Text("Their timer shows in the pins and the chip here. Any control here takes it over.")
                }
                .disabled(!settings.syncEnabled)
            }
            deviceSection("iPhone & iPad", kinds: [.iPhone, .iPad], empty: "Open Pinfocus on your iPhone or iPad once and it appears here.")
            deviceSection("Other Macs", kinds: [.mac], empty: "Turn Sync on in Pinfocus on another Mac and it appears here.")
        }
        .formStyle(.grouped)
    }

    /// iCloud as the engine last saw it; a way into System Settings when there is no account.
    @ViewBuilder private var statusRow: some View {
        if settings.syncEnabled {
            LabeledContent("iCloud") {
                HStack(spacing: 8) {
                    Text(statusText)
                        .foregroundStyle(.secondary)
                    if sync.accountStatus == .noAccount {
                        Button("Open System Settings…", action: Self.openICloudSettings)
                            .controlSize(.small)
                    }
                }
            }
            LabeledContent("Updates") {
                Text(pushStatus ?? "Checking…")
                    .foregroundStyle(.secondary)
            }
            if let error = sync.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusText: String {
        sync.accountStatus?.displayName ?? "Checking…"
    }

    static func openICloudSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preferences.AppleIDPrefPane") {
            NSWorkspace.shared.open(url)
        }
    }

    private func deviceSection(_ title: String, kinds: [SyncDevice.Kind], empty: String) -> some View {
        let devices = kinds.flatMap(sync.devices(of:)).sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        return Section(title) {
            if devices.isEmpty {
                Text(empty)
                    .foregroundStyle(.secondary)
            }
            ForEach(devices) { device in
                Toggle(isOn: binding(for: device)) {
                    Label {
                        Text(device.name)
                        Text(SyncDeviceRow.detail(for: device, now: now()))
                    } icon: {
                        Image(systemName: device.kind.symbolName)
                    }
                }
                .accessibilityHint("Sends this Mac's timer to \(device.name)")
                .contextMenu {
                    Button("Remove \(device.name)") { sync.remove(deviceID: device.id) }
                }
            }
        }
        .toggleStyle(.switch)
        .disabled(!settings.syncEnabled)
    }

    private func binding(for device: SyncDevice) -> Binding<Bool> {
        Binding(
            get: { settings.syncEnabledDevices.contains(device.id) },
            set: { on in
                if on {
                    settings.syncEnabledDevices.insert(device.id)
                } else {
                    settings.syncEnabledDevices.remove(device.id)
                }
            }
        )
    }
}

/// The subtitle under a device's name.
enum SyncDeviceRow {
    /// "iPhone16,1 · Last seen 2 hours ago", or "Not seen for 31 days" once stale.
    static func detail(for device: SyncDevice, now: Date) -> String {
        let seen: String
        if device.isStale(at: now) {
            let days = Int(now.timeIntervalSince(device.lastSeen) / 86_400)
            seen = "Not seen for \(days) days"
        } else {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            seen = "Last seen \(formatter.localizedString(for: device.lastSeen, relativeTo: now))"
        }
        return device.model.isEmpty ? seen : "\(device.model) · \(seen)"
    }
}
