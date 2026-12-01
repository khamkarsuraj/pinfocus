import AppKit
import PinfocusCore
import SwiftUI

/// Settings › Sync (#105): the iCloud toggle, the focus reminder for iPhone and iPad (#117), and the device
/// list in three groups, each device with a toggle and a remove button. The list and the toggles are cached locally, so the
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
    /// The device whose remove button was clicked, while its confirmation is up.
    @State private var removing: SyncDevice?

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
                    Text(
                        "During focus, a minute on the phone brings up a full-screen reminder over the app in use. "
                            + "Not now dismisses it for the rest of the focus, or until 5 or 10 more minutes of use."
                    )
                }
                .disabled(!settings.syncEnabled)
            }
            Section("This Mac") {
                Label {
                    Text(sync.thisDevice.name)
                } icon: {
                    Image(systemName: SyncDevice.Kind.mac.symbolName)
                }
                .accessibilityElement(children: .combine)
                Toggle("Sync other MacBooks", isOn: $settings.syncFollowsOtherMacs)
                    .accessibilityHint("Shows a timer started on another Mac in the pins and the chip here")
                    .disabled(!settings.syncEnabled)
            }
            deviceSection("Apple Devices", kinds: [.iPhone, .iPad], empty: "Open Pinfocus on your iPhone or iPad once and it appears here.")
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
                HStack(spacing: 12) {
                    Toggle(isOn: binding(for: device)) {
                        Label {
                            Text(device.name)
                            Text(SyncDeviceRow.detail(for: device, now: now()))
                        } icon: {
                            Image(systemName: device.kind.symbolName)
                        }
                    }
                    .accessibilityHint("Sends this Mac's timer to \(device.name)")
                    Button {
                        removing = device
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Remove \(device.name)")
                    .accessibilityLabel("Remove \(device.name)")
                }
                .contextMenu {
                    Button("Remove \(device.name)…") { removing = device }
                }
            }
        }
        .toggleStyle(.switch)
        .disabled(!settings.syncEnabled)
        .confirmationDialog(
            removing.map { "Remove \($0.name)?" } ?? "",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { device in
            Button("Remove", role: .destructive) { sync.remove(deviceID: device.id) }
            Button("Cancel", role: .cancel) {}
        } message: { device in
            Text(SyncDeviceRow.removeMessage(for: device))
        }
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

/// The subtitle under a device's name, and the remove confirmation.
enum SyncDeviceRow {
    /// Under "Remove <name>?": what removing does and that it is not final.
    static func removeMessage(for device: SyncDevice) -> String {
        switch device.kind {
        case .mac:
            return "This Mac stops following its timer. It comes back when Sync is on there."
        case .iPhone, .iPad:
            return "This Mac stops sending its timer there. It comes back when Pinfocus opens on it."
        }
    }

    /// "Last seen 2 hours ago", or "Not seen for 31 days" once stale.
    static func detail(for device: SyncDevice, now: Date) -> String {
        if device.isStale(at: now) {
            let days = Int(now.timeIntervalSince(device.lastSeen) / 86_400)
            return "Not seen for \(days) days"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Last seen \(formatter.localizedString(for: device.lastSeen, relativeTo: now))"
    }
}
