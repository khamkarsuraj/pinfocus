import AppKit
import SwiftUI

/// Settings › Pins (FR-10, FR-11, FR-13). Size, opacity and all-displays apply live through
/// `PinWindowController`; the display list is read-only in 1.0 (per-display on/off is FR-14, v1.1).
struct PinsSettingsView: View {
    static let opacityRange = 0.4...1.0

    @EnvironmentObject private var settings: SettingsStore
    @State private var displays = PinDisplay.connected()

    var body: some View {
        CobaltPane(title: "Where your timer lives.", subtitle: "Size, see-through and which screens show a pin.") {
            SettingsPinHero()
        } rows: {
            CobaltRow(symbol: "arrow.up.left.and.arrow.down.right", title: "Size") {
                CobaltSegmented(
                    title: "Size",
                    selection: $settings.pinSize,
                    options: PinSize.allCases.map { .init(value: $0, title: $0.menuTitle) }
                )
            }
            CobaltRow(symbol: "circle.lefthalf.filled", title: "Opacity") {
                HStack(spacing: 10) {
                    Text(PinMenu.opacityTitle(settings.pinOpacity))
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(Cobalt.secondaryText)
                    Slider(value: $settings.pinOpacity, in: Self.opacityRange, step: 0.05)
                        .tint(.white)
                        .frame(width: 150)
                        .accessibilityLabel("Opacity")
                        .accessibilityValue(PinMenu.opacityTitle(settings.pinOpacity))
                }
                .padding(.trailing, 6)
            }
            CobaltToggleRow(
                symbol: "rectangle.on.rectangle",
                title: "Show on all displays",
                subtitle: "One pin per screen, all mirroring the same timer.",
                isOn: $settings.showOnAllDisplays,
                hint: "Off shows one pin, on the display with the menu bar until you drag it to another"
            )
            CobaltSectionLabel(text: "Displays")
            ForEach(rows) { row in
                CobaltRow(symbol: row.isMain ? "menubar.dock.rectangle" : "display", title: row.name, subtitle: row.detail) {
                    EmptyView()
                }
                .accessibilityElement(children: .combine)
            }
        }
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
