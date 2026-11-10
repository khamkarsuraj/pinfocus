import SwiftUI

/// Settings › Sounds (Screens › Settings — Sounds; FR-21 to FR-23, #43). The two pickers and their Preview
/// buttons, the app's own volume, Mute and the end-of-phase tick, with the pointer countdown (#75) beside the
/// tick since both warn that a phase is running out. Each covers the last 5 or 10 seconds, chosen under its
/// switch. Do Not Disturb is 1.1 (FR-24): shown, not yet live.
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
                Slider(value: $settings.volume, in: 0...1) {
                    Text("Volume")
                } minimumValueLabel: {
                    Image(systemName: "speaker.fill").accessibilityHidden(true)
                } maximumValueLabel: {
                    Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
                }
                .accessibilityLabel("Volume")
                .accessibilityValue("\(Int((settings.volume * 100).rounded())) percent")
                Toggle(isOn: $settings.muted) {
                    Text("Mute")
                    Text("Independent of system volume. Preview still plays.")
                }
            }
            Section {
                Toggle(isOn: $settings.tickEnabled) {
                    Text("Gentle tick as a phase ends")
                    Text("A soft tick once a second as a phase runs out, at the volume above.")
                }
                lengthRow("Tick for the last", selection: $settings.tickSeconds)
                    .disabled(!settings.tickEnabled)
            }
            Section {
                Toggle(isOn: $settings.pointerCountdownEnabled) {
                    Text("Countdown beside the pointer")
                    Text("Before a break starts or ends, on any screen.")
                }
                lengthRow("Count down from", selection: $settings.pointerCountdownSeconds)
                    .disabled(!settings.pointerCountdownEnabled)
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

    /// "5 seconds | 10 seconds" under the tick and countdown switches.
    private func lengthRow(_ title: String, selection: Binding<CountdownLength>) -> some View {
        Picker(title, selection: selection) {
            ForEach(CountdownLength.allCases, id: \.self) { length in
                Text(length.displayName).tag(length)
            }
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
                .accessibilityLabel(title)
                .frame(width: 150)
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
