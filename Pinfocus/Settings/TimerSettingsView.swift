import SwiftUI

/// Settings › Timer (FR-1, FR-4). Durations apply to the next phase; the running phase keeps its end
/// time (see `TimerEngine.configuration`).
struct TimerSettingsView: View {
    static let minuteRange = 1...120
    static let roundRange = 1...12

    @EnvironmentObject private var settings: SettingsStore

    /// "Defaults: 30 · 5 · 15 min, 4 rounds", from the store's defaults.
    static var defaultsDescription: String {
        let lengths = SettingsStore.defaultTimerMinutes
        return "Defaults: \(lengths.focus) · \(lengths.shortBreak) · \(lengths.longBreak) min, \(lengths.rounds) rounds"
    }

    var body: some View {
        CobaltPane(
            title: "Set your rhythm.",
            subtitle: "Lengths apply to the next phase. A running phase keeps its end time."
        ) {
            SettingsPinHero()
        } rows: {
            minuteRow("timer", "Focus", value: $settings.focusMinutes)
            minuteRow("cup.and.saucer", "Short break", value: $settings.shortBreakMinutes)
            minuteRow("moon", "Long break", value: $settings.longBreakMinutes)
            CobaltRow(symbol: "arrow.triangle.2.circlepath", title: "Rounds before a long break") {
                CobaltStepper(
                    title: "Rounds before a long break",
                    value: $settings.roundsPerSet,
                    range: Self.roundRange,
                    text: "\(settings.roundsPerSet)"
                )
            }
            CobaltToggleRow(
                symbol: "play",
                title: "Auto-start next phase",
                subtitle: "Breaks and focus begin on their own.",
                isOn: $settings.autoStartNextPhase
            )
        } footer: {
            HStack {
                Text(Self.defaultsDescription)
                Spacer()
                Button("Restore defaults", action: settings.restoreTimerDefaults)
                    .buttonStyle(CobaltPillButtonStyle(height: 30))
                    .disabled(settings.timerIsAtDefaults)
                    .accessibilityLabel("Restore the default lengths")
            }
        }
    }

    /// A minute count in `minuteRange`, shown as "25 min" and read as "25 minutes" (#28).
    private func minuteRow(_ symbol: String, _ title: String, value: Binding<Int>) -> some View {
        let minutes = value.wrappedValue
        return CobaltRow(symbol: symbol, title: title) {
            CobaltStepper(
                title: title,
                value: value,
                range: Self.minuteRange,
                text: "\(minutes) min",
                spoken: "\(minutes) \(minutes == 1 ? "minute" : "minutes")"
            )
        }
    }
}
