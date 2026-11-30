import SwiftUI

/// Settings › Timer (Screens › Settings — Timer; FR-1, FR-4). Durations apply to the next phase; the
/// running phase keeps its end time (see `TimerEngine.configuration`).
struct TimerSettingsView: View {
    static let minuteRange = 1...120
    static let roundRange = 1...12

    @EnvironmentObject private var settings: SettingsStore

    /// "30 min focus, 5 min short break, 15 min long break, 4 rounds", from the store's defaults.
    static var defaultsDescription: String {
        let lengths = SettingsStore.defaultTimerMinutes
        return "\(lengths.focus) min focus, \(lengths.shortBreak) min short break, "
            + "\(lengths.longBreak) min long break, \(lengths.rounds) rounds"
    }

    var body: some View {
        Form {
            Section {
                MinuteStepper("Focus", value: $settings.focusMinutes)
                MinuteStepper("Short break", value: $settings.shortBreakMinutes)
                MinuteStepper("Long break", value: $settings.longBreakMinutes)
                SettingsStepper(
                    "Rounds before a long break",
                    value: $settings.roundsPerSet,
                    in: Self.roundRange,
                    text: "\(settings.roundsPerSet)"
                )
            } footer: {
                Text("Changes apply to the next phase. A running phase keeps its end time.")
            }
            Section {
                Toggle(isOn: $settings.autoStartNextPhase) {
                    Text("Auto-start next phase")
                    Text("Breaks and focus begin on their own when the previous one ends.")
                }
            }
            Section {
                LabeledContent {
                    Button("Restore", action: settings.restoreTimerDefaults)
                        .disabled(settings.timerIsAtDefaults)
                        .accessibilityLabel("Restore the default lengths")
                } label: {
                    Text("Defaults")
                    Text(Self.defaultsDescription)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// A stepper for a minute count in `TimerSettingsView.minuteRange`, showing "25 min".
private struct MinuteStepper: View {
    let title: String
    @Binding var value: Int

    init(_ title: String, value: Binding<Int>) {
        self.title = title
        _value = value
    }

    var body: some View {
        SettingsStepper(
            title,
            value: $value,
            in: TimerSettingsView.minuteRange,
            text: "\(value) min",
            spoken: "\(value) \(value == 1 ? "minute" : "minutes")"
        )
    }
}

/// Label on the left, the value and the stepper on the right, the way System Settings lays steppers out.
/// VoiceOver reads the title as the stepper's label and `spoken` (default `text`) as its value, so an
/// abbreviated "25 min" on screen is read as "25 minutes" (#28).
struct SettingsStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let text: String
    let spoken: String

    init(_ title: String, value: Binding<Int>, in range: ClosedRange<Int>, text: String, spoken: String? = nil) {
        self.title = title
        _value = value
        self.range = range
        self.text = text
        self.spoken = spoken ?? text
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text(text)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Stepper(title, value: $value, in: range)
                    .labelsHidden()
                    .accessibilityValue(spoken)
            }
        }
    }
}
