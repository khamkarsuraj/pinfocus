import SwiftUI

/// Settings › Sounds (Screens › Settings — Sounds; FR-21 to FR-23, #43). The two pickers and their Preview
/// buttons, the app's own volume, Mute and the end-of-phase tick, with the pointer countdown (#75) beside the
/// tick since both warn that a phase is running out. Each is a three-way Off | 5 sec | 10 sec control (the
/// last 5 or 10 seconds of a phase). Do Not Disturb is 1.1 (FR-24): shown, not yet live.
struct SoundsSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var player: SoundPlayer

    var body: some View {
        Form {
            Section {
                soundRow("Focus ends", selection: $settings.focusEndSound, previewLabel: "Preview focus sound")
                soundRow("Break ends", selection: $settings.breakEndSound, previewLabel: "Preview break sound")
            }
            Section {
                // The speaker glyphs sit beside the slider rather than as its min/max labels: as labels
                // they surface to VoiceOver as two unlabelled buttons, whatever `accessibilityHidden` says.
                LabeledContent("Volume") {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.fill").accessibilityHidden(true)
                        Slider(value: $settings.volume, in: 0...1)
                            .accessibilityLabel("Volume")
                            .accessibilityValue("\(Int((settings.volume * 100).rounded())) percent")
                        Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
                    }
                    .foregroundStyle(.secondary)
                }
                Toggle(isOn: $settings.muted) {
                    Text("Mute")
                    Text("Independent of system volume. Preview still plays.")
                }
            }
            Section {
                countdownRow(
                    "Gentle tick as a phase ends",
                    "A soft tick each second, at the volume above.",
                    selection: $settings.tickChoice
                )
                countdownRow(
                    "Countdown beside the pointer",
                    "Before a break starts or ends, on any screen.",
                    selection: $settings.pointerCountdownChoice
                )
            }
            Section {
                Toggle(isOn: $settings.respectDoNotDisturb) {
                    Text("Respect Do Not Disturb")
                    Text("Visual only while a Focus mode is on.")
                }
                .disabled(true)
            } footer: {
                Text("Do Not Disturb arrives in 1.1.")
            }
        }
        .formStyle(.grouped)
    }

    /// A title and subtitle with Off | 5 sec | 10 sec on the right.
    private func countdownRow(_ title: String, _ subtitle: String, selection: Binding<CountdownChoice>) -> some View {
        Picker(selection: selection) {
            ForEach(CountdownChoice.allCases, id: \.self) { choice in
                Text(choice.shortName)
                    .accessibilityLabel(choice.spokenName)
                    .tag(choice)
            }
        } label: {
            Text(title)
            Text(subtitle)
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    private func soundRow(_ title: String, selection: Binding<SoundChoice>, previewLabel: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Picker(title, selection: selection) {
                    ForEach(SoundChoice.allCases, id: \.self) { choice in
                        Text(choice.displayName).tag(choice)
                    }
                }
                .labelsHidden()
                // Trailing, so both pop-ups' arrows sit in one column beside the Preview buttons.
                .frame(width: 150, alignment: .trailing)
                Button {
                    player.preview(selection.wrappedValue)
                } label: {
                    Label(previewLabel, systemImage: "play.circle")
                        .labelStyle(.iconOnly)
                }
                .disabled(selection.wrappedValue == .none)
                .help("Play at the current volume")
            }
        }
    }
}
