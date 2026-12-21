import AppKit
import SwiftUI

/// The onboarding window's content, in Cobalt: five steps at 620×440 over the cobalt backdrop, each a
/// heavy headline with its controls, then the step dots and a footer with Back / Skip on the left and
/// the forward pill in the middle. It is dark whatever the system appearance. Buttons and values use
/// Cobalt's accent; the pin sketched on the last step wears the ring colour from Settings › Appearance
/// (FR-17) so it matches the pins.
struct OnboardingView: View {
    static let size = NSSize(width: 620, height: 440)

    @ObservedObject var flow: OnboardingFlow
    @ObservedObject var settings: SettingsStore
    /// How many displays carry a pin; the last step mentions the others when there is more than one.
    var displayCount: Int = NSScreen.screens.count

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            // The title bar is transparent; keep the content clear of the traffic lights.
            Color.clear.frame(height: 26)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            StepDots(step: flow.step)
            footer
        }
        .padding(EdgeInsets(top: 0, leading: 22, bottom: 18, trailing: 22))
        .frame(width: Self.size.width, height: Self.size.height)
        .background(CobaltBackground())
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: flow.step)
    }

    @ViewBuilder
    private var content: some View {
        switch flow.step {
        case .welcome: WelcomeStep()
        case .phoneCheck: PhoneCheckStep(selection: $flow.pickupOption)
        case .phoneTime: PhoneTimeStep(minutesPerPickup: $flow.minutesPerPickup, workHoursPerDay: $flow.workHoursPerDay)
        case .result: ResultStep(estimate: flow.estimate, lengths: $flow.lengths)
        case .placePin: PlacePinStep(displayCount: displayCount, accent: Color(nsColor: settings.accentColor))
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            HStack(spacing: 4) {
                if flow.canGoBack {
                    Button(OnboardingCopy.back, action: flow.goBack)
                }
                if flow.canSkip {
                    Button(OnboardingCopy.skip, action: flow.skip)
                        .help(OnboardingCopy.skipHint)
                        .accessibilityHint(OnboardingCopy.skipHint)
                }
            }
            .buttonStyle(CobaltGhostButtonStyle())
            .frame(width: 140, alignment: .leading)

            Spacer()
            Button(forwardTitle, action: flow.goForward)
                .buttonStyle(CobaltPrimaryButtonStyle())
            Spacer()

            Color.clear.frame(width: 140, height: 1)
        }
    }

    /// Continue on the first three steps, "Use these" on the result, "Start first focus" at the end.
    private var forwardTitle: String {
        switch flow.step {
        case .welcome, .phoneCheck, .phoneTime: OnboardingCopy.continue
        case .result: OnboardingCopy.useThese
        case .placePin: OnboardingCopy.startFirstFocus
        }
    }
}

/// Five dots above the footer, the current one a white dash. Read to VoiceOver as "Step 2 of 5".
private struct StepDots: View {
    let step: OnboardingStep

    var body: some View {
        HStack(spacing: 5) {
            ForEach(OnboardingStep.allCases, id: \.rawValue) { candidate in
                Capsule()
                    .fill(.white.opacity(candidate == step ? 1 : 0.35))
                    .frame(width: candidate == step ? 18 : 6, height: 6)
            }
        }
        // Read as one piece of static text ("Step 2 of 5"), not an unknown element (#28).
        .accessibilityRepresentation { Text(step.progressText) }
    }
}

/// The step's heading: 24 pt heavy, marked as a header so VoiceOver users can jump to it.
struct StepTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Cobalt.headline(24))
            .kerning(-0.5)
            .foregroundStyle(Cobalt.text)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 480)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The grey line under a heading.
struct StepBody: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .lineSpacing(3)
            .foregroundStyle(Cobalt.secondaryText)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 440)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Step 1

private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .shadow(color: Color(cobaltHex: 0x04083C).opacity(0.5), radius: 20, y: 16)
                .modifier(CobaltFloat())
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                StepTitle(text: OnboardingCopy.welcomeTitle)
                StepBody(text: OnboardingCopy.welcomeBody)
            }
        }
    }
}

// MARK: - Step 2

private struct PhoneCheckStep: View {
    @Binding var selection: PhonePickupOption

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                StepTitle(text: OnboardingCopy.phoneCheckTitle)
                StepBody(text: OnboardingCopy.phoneCheckSubtitle)
            }
            HStack(spacing: 10) {
                ForEach(PhonePickupOption.allCases) { option in
                    PickupCard(option: option, isSelected: option == selection) { selection = option }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(OnboardingCopy.phoneCheckGroupLabel)
        }
    }
}

/// One of the four answer cards: the range large, the hint small. The chosen card is white with cobalt
/// text; the others are glass that brightens under the pointer.
private struct PickupCard: View {
    let option: PhonePickupOption
    let isSelected: Bool
    let select: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: select) {
            VStack(spacing: 4) {
                Text(option.rangeText)
                    .font(Cobalt.headline(26))
                    .foregroundStyle(isSelected ? Cobalt.deepCobalt : Cobalt.text)
                Text(option.hint)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Cobalt.deepCobalt : Cobalt.secondaryText)
            }
            .frame(width: 112, height: 84)
            .modifier(CardSurface(isSelected: isSelected, isHovering: isHovering, shape: shape))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(option.spoken)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }
}

// MARK: - Step 3

private struct PhoneTimeStep: View {
    @Binding var minutesPerPickup: Int
    @Binding var workHoursPerDay: Int

    var body: some View {
        VStack(spacing: 26) {
            StepTitle(text: OnboardingCopy.phoneTimeTitle)
            LabelledSlider(
                question: OnboardingCopy.minutesPerCheckQuestion,
                value: $minutesPerPickup,
                range: OnboardingFlow.minutesPerPickupRange,
                short: { "\($0) min" },
                spoken: { "\($0) \($0 == 1 ? "minute" : "minutes")" }
            )
            LabelledSlider(
                question: OnboardingCopy.workHoursQuestion,
                value: $workHoursPerDay,
                range: OnboardingFlow.workHoursRange,
                short: { "\($0) h" },
                spoken: { "\($0) hours" }
            )
        }
    }
}

/// Question on the left, the value in the accent on the right, a whole-number slider below with its
/// ends labelled.
private struct LabelledSlider: View {
    let question: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let short: (Int) -> String
    let spoken: (Int) -> String

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(question)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Cobalt.text)
                Spacer()
                Text(short(value))
                    .font(Cobalt.headline(15))
                    .monospacedDigit()
                    .foregroundStyle(Cobalt.accent)
                    .accessibilityHidden(true)
            }
            Slider(value: sliderValue, in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                .tint(.white)
                .accessibilityLabel(question)
                .accessibilityValue(spoken(value))
            HStack {
                Text(short(range.lowerBound))
                Spacer()
                Text(short(range.upperBound))
            }
            .font(.system(size: 11))
            .foregroundStyle(Cobalt.secondaryText)
            .accessibilityHidden(true)
        }
        .frame(width: 440)
    }

    private var sliderValue: Binding<Double> {
        Binding(get: { Double(value) }, set: { value = Int($0.rounded()) })
    }
}

/// White when chosen, glass otherwise.
private struct CardSurface: ViewModifier {
    let isSelected: Bool
    let isHovering: Bool
    let shape: RoundedRectangle

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if isSelected {
            content.background(Color.white, in: shape)
        } else {
            content.cobaltGlass(in: shape, fill: isHovering ? 0.12 : 0.08, border: contrast == .increased ? 0.5 : 0.14, interactive: true)
        }
    }
}
