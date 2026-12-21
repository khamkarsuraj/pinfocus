import SwiftUI

/// The Settings window's tabs, in display order. The last one opened is remembered (#22) in
/// `SettingsStore.lastSettingsTab`.
enum SettingsTab: String, Codable, CaseIterable, Sendable {
    case general
    case timer
    case sounds
    case pins
    case appearance
    case about
}

extension SettingsTab {
    var title: String {
        switch self {
        case .general: "General"
        case .timer: "Timer"
        case .sounds: "Sounds"
        case .pins: "Pins"
        case .appearance: "Appearance"
        case .about: "About"
        }
    }
}

/// The pill at the foot of the Settings window: one tab per pane, the open one filled with the accent.
struct SettingsTabBar: View {
    @Binding var selection: SettingsTab

    var body: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                if tab == selection {
                    Button(tab.title) {}
                        .buttonStyle(CobaltPrimaryButtonStyle(height: 34, fontSize: 13, padding: 16))
                        .accessibilityAddTraits(.isSelected)
                } else {
                    Button(tab.title) { selection = tab }
                        .buttonStyle(CobaltGhostButtonStyle(height: 34, padding: 14))
                }
            }
        }
        .padding(4)
        .cobaltGlass(in: Capsule(), fill: 0.08, border: 0.12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }
}
