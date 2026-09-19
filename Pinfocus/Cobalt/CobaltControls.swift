import SwiftUI

// The Cobalt controls (design page "Cobalt — Components"): pill and round buttons, the check toggle, the
// − / + stepper and the pill segmented control. Each keeps the system control's VoiceOver behaviour.

/// A white fill, or glass tinted with it, that brightens under the pointer in 0.2 s (none with Reduce Motion).
private struct HoverFill<S: InsettableShape>: ViewModifier {
    let shape: S
    let rest: Double
    let hover: Double
    var border: Double = 0
    /// Glass where the button sits straight on the backdrop; the ghost buttons stay a plain wash.
    var glass = false

    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        surface(content)
            .contentShape(shape)
            .onHover { isHovering = $0 }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isHovering)
            .opacity(isEnabled ? 1 : 0.5)
    }

    @ViewBuilder
    private func surface(_ content: Content) -> some View {
        let fill = isHovering && isEnabled ? hover : rest
        if glass {
            content.cobaltGlass(in: shape, fill: fill, border: border, interactive: true)
        } else {
            content
                .background(Color.white.opacity(fill), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(border)))
        }
    }
}

/// The filled pill: "Continue", "Pause". Night or white text, whichever reads on the fill.
struct CobaltPrimaryButtonStyle: ButtonStyle {
    var fill: Color = Cobalt.accent
    var label: Color = Cobalt.night
    var height: CGFloat = 36
    var fontSize: CGFloat = 14
    var padding: CGFloat = 22

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .bold))
            .foregroundStyle(label)
            .padding(.horizontal, padding)
            .frame(height: height)
            .background(fill.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
            .contentShape(Capsule())
    }
}

/// The glass pill with a hairline border: "Restore defaults", "Check for Updates".
struct CobaltPillButtonStyle: ButtonStyle {
    var height: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: height)
            .modifier(HoverFill(shape: Capsule(), rest: 0.08, hover: 0.18, border: 0.18, glass: true))
    }
}

/// A round glass button around a glyph: −, +, Preview. Also the popover's wide Restart and Skip.
struct CobaltRoundButtonStyle: ButtonStyle {
    var size: CGFloat = 32
    /// Stretches to the width offered instead of staying a circle.
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: fillsWidth ? nil : size, height: size)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .modifier(HoverFill(shape: Capsule(), rest: 0.14, hover: 0.24, glass: true))
    }
}

/// Text only until the pointer is over it: Back, Skip, the popover's Settings and Quit.
struct CobaltGhostButtonStyle: ButtonStyle {
    var height: CGFloat = 30
    var padding: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        GhostLabel(configuration: configuration, height: height, padding: padding)
    }

    private struct GhostLabel: View {
        let configuration: Configuration
        let height: CGFloat
        let padding: CGFloat
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 13))
                .foregroundStyle(isHovering ? Cobalt.text : Cobalt.secondaryText)
                .padding(.horizontal, padding)
                .frame(height: height)
                .modifier(HoverFill(shape: Capsule(), rest: 0, hover: 0.1))
                .onHover { isHovering = $0 }
        }
    }
}

/// The check toggle: a white disc with a cobalt tick when on, a white outline when off.
struct CobaltCheckToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            ZStack {
                if configuration.isOn {
                    Circle().fill(.white)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Cobalt.deepCobalt)
                } else {
                    Circle().strokeBorder(.white.opacity(0.55), lineWidth: 2)
                }
            }
            .frame(width: 26, height: 26)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(DisabledDim())
        // VoiceOver meets a switch, with the label the caller gave the Toggle.
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }

    private struct DisabledDim: ViewModifier {
        @Environment(\.isEnabled) private var isEnabled

        func body(content: Content) -> some View {
            content.opacity(isEnabled ? 1 : 0.45)
        }
    }
}

/// "30 min" with round − and + buttons that repeat while held. VoiceOver meets one stepper that reads `spoken`.
struct CobaltStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let text: String
    var spoken: String?
    var buttonSize: CGFloat = 32
    var fontSize: CGFloat = 15

    var body: some View {
        HStack(spacing: 10) {
            Text(text)
                .font(.system(size: fontSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Cobalt.text)
            HStack(spacing: 4) {
                Button { value -= 1 } label: { Image(systemName: "minus") }
                    .disabled(value <= range.lowerBound)
                Button { value += 1 } label: { Image(systemName: "plus") }
                    .disabled(value >= range.upperBound)
            }
            .buttonStyle(CobaltRoundButtonStyle(size: buttonSize))
            .modifier(RepeatsWhileHeld())
        }
        .accessibilityRepresentation {
            Stepper(title, value: $value, in: range)
                .accessibilityValue(spoken ?? text)
        }
    }
}

/// One click steps once; holding the button keeps stepping. macOS 13 has no repeat, so it stays one step a click.
private struct RepeatsWhileHeld: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14, *) {
            content.buttonRepeatBehavior(.enabled)
        } else {
            content
        }
    }
}

/// The pill segmented control: the chosen segment is white with cobalt text.
struct CobaltSegmented<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
        var spoken: String?
    }

    let title: String
    @Binding var selection: Value
    let options: [Option]

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button(option.title) { selection = option.value }
                    .buttonStyle(SegmentStyle(isSelected: isSelected))
            }
        }
        .padding(3)
        .cobaltGlass(in: Capsule(), fill: 0.08, border: 0.12)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { option in
                    Text(option.spoken ?? option.title).tag(option.value)
                }
            }
        }
    }

    private struct SegmentStyle: ButtonStyle {
        let isSelected: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 12, weight: isSelected ? .bold : .regular))
                .foregroundStyle(isSelected ? Cobalt.deepCobalt : Cobalt.secondaryText)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(isSelected ? Color.white : .clear, in: Capsule())
                .contentShape(Capsule())
        }
    }
}

/// The glass pill that opens a menu of choices: the current one, then up and down chevrons.
struct CobaltMenuPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    var width: CGFloat = 130

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { option in
                    Text(option.title).tag(option.value)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack {
                Text(options.first { $0.value == selection }?.title ?? "")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Cobalt.secondaryText)
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .frame(width: width, height: 32)
            .cobaltGlass(in: Capsule(), fill: 0.14, interactive: true)
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(title)
        .accessibilityValue(options.first { $0.value == selection }?.title ?? "")
    }
}
