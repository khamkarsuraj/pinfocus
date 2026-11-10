import AppKit
import SwiftUI

/// Settings › Pins (Screens › Settings — Pins; FR-10, FR-11, FR-13). Size, opacity and all-displays apply
/// live through `PinWindowController`; the display list is read-only in 1.0 (per-display on/off is FR-14,
/// v1.1).
struct PinsSettingsView: View {
    static let opacityRange = 0.4...1.0

    @EnvironmentObject private var settings: SettingsStore
    @State private var displays = PinDisplay.connected()

    var body: some View {
        Form {
            Section {
                Picker("Size", selection: $settings.pinSize) {
                    ForEach(PinSize.allCases, id: \.self) { size in
                        Text(size.menuTitle).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                LabeledContent("Opacity") {
                    HStack(spacing: 8) {
                        Text(PinMenu.opacityTitle(settings.pinOpacity))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Slider(value: $settings.pinOpacity, in: Self.opacityRange, step: 0.05)
                            .frame(width: 160)
                            .accessibilityLabel("Opacity")
                            .accessibilityValue(PinMenu.opacityTitle(settings.pinOpacity))
                    }
                }
            }
            Section {
                Toggle(isOn: $settings.showOnAllDisplays) {
                    Text("Show on all displays")
                    Text("One pin per screen, all mirroring the same timer.")
                }
                .accessibilityHint("Off shows one pin, on the display with the menu bar until you drag it to another")
            }
            Section {
                ForEach(rows) { row in
                    Label {
                        Text(row.name)
                        Text(row.detail)
                    } icon: {
                        Image(systemName: row.isMain ? "menubar.dock.rectangle" : "display")
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Displays")
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            displays = PinDisplay.connected()
        }
    }

    private var rows: [PinDisplayRow] {
        PinDisplayRow.rows(
            for: displays,
            positions: settings.pinPositions,
            allDisplays: settings.showOnAllDisplays,
            singlePinDisplay: settings.singlePinDisplay
        )
    }
}

/// One line of the Settings › Pins display list.
struct PinDisplayRow: Identifiable, Equatable {
    let id: DisplayID
    let name: String
    /// "Main · Top-right", "Bottom-left", "No pin while All displays is off".
    let detail: String
    let isMain: Bool

    /// `displays` in `NSScreen.screens` order: the first carries the menu bar and is the main one. With
    /// all displays off, the single pin is on `singlePinDisplay` while it is connected, else on the main one.
    static func rows(
        for displays: [PinDisplay],
        positions: [DisplayID: CGPoint],
        allDisplays: Bool,
        singlePinDisplay: DisplayID? = nil
    ) -> [PinDisplayRow] {
        let pinned = (displays.first { $0.id == singlePinDisplay } ?? displays.first)?.id
        return displays.enumerated().map { index, display in
            let isMain = index == 0
            var parts: [String] = []
            if isMain { parts.append("Main") }
            if allDisplays || display.id == pinned {
                parts.append(corner(of: positions[display.id]))
            } else {
                parts.append("No pin while All displays is off")
            }
            let name = display.name.isEmpty ? "Display \(index + 1)" : display.name
            return PinDisplayRow(id: display.id, name: name, detail: parts.joined(separator: " · "), isMain: isMain)
        }
    }

    /// Which corner a saved fraction is nearest to; no saved position means the default top-right.
    static func corner(of fraction: CGPoint?) -> String {
        guard let fraction else { return "Top-right" }
        let vertical = fraction.y >= 0.5 ? "Top" : "Bottom"
        let horizontal = fraction.x >= 0.5 ? "right" : "left"
        return "\(vertical)-\(horizontal)"
    }
}
