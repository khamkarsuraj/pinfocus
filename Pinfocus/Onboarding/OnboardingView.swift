import AppKit
import SwiftUI

/// The onboarding window's content (Screens › Onboarding, five pages at 620×440). One view per step,
/// a shared footer with Back / Skip, the step dots and the forward button. Semantic colours only; the
/// accent is the ring colour from Settings › Appearance (FR-17) so the flow matches the pins.
struct OnboardingView: View {
    static let size = NSSize(width: 620, height: 440)

    @ObservedObject var flow: OnboardingFlow
    @ObservedObject var settings: SettingsStore
    /// How many displays carry a pin; the last step mentions the others when there is more than one.
    var displayCount: Int = NSScreen.screens.count

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            // The title bar is transparent and 38 pt tall; keep the content clear of the traffic lights.
            Color.clear.frame(height: 38)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(Color(nsColor: settings.accentColor))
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
            HStack(spacing: 8) {
                if flow.canGoBack {
                    Button(OnboardingCopy.back, action: flow.goBack)
                        .buttonStyle(.bordered)
                }
                if flow.canSkip {
                    Button(OnboardingCopy.skip, action: flow.skip)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityHint(OnboardingCopy.skipHint)
                }
            }
            .frame(width: 150, alignment: .leading)

            Spacer()
            StepDots(step: flow.step)
            Spacer()

            Button(forwardTitle, action: flow.goForward)
                .buttonStyle(.borderedProminent)
                .frame(width: 150, alignment: .trailing)
        }
        .controlSize(.large)
        .padding(EdgeInsets(top: 16, leading: 20, bottom: 20, trailing: 20))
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

/// Five 7 pt dots, the current one in the accent. Read to VoiceOver as "Step 2 of 5".
private struct StepDots: View {
    let step: OnboardingStep

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases, id: \.rawValue) { candidate in
                Circle()
                    .fill(candidate == step ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.18)))
                    .frame(width: 7, height: 7)
            }
        }
        // Read as one piece of static text ("Step 2 of 5"), not an unknown element (#28).
        .accessibilityRepresentation { Text(step.progressText) }
    }
}

/// The step's heading: 22 pt bold, marked as a header so VoiceOver users can jump to it.
struct StepTitle: View {
    let text: String
    var size: CGFloat = 22

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .bold))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Step 1

private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            StepTitle(text: OnboardingCopy.welcomeTitle, size: 26)
            Text(OnboardingCopy.welcomeBody)
                .font(.system(size: 14))
                .lineSpacing(3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
        }
        .padding(.horizontal, 60)
    }
}

// MARK: - Step 2

private struct PhoneCheckStep: View {
    @Binding var selection: PhonePickupOption

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                StepTitle(text: OnboardingCopy.phoneCheckTitle)
                Text(OnboardingCopy.phoneCheckSubtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                ForEach(PhonePickupOption.allCases) { option in
                    PickupCard(option: option, isSelected: option == selection) { selection = option }
                }
            }
            .frame(maxWidth: 460)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(OnboardingCopy.phoneCheckGroupLabel)
        }
        .padding(.horizontal, 60)
    }
}

/// One of the four answer cards: the range large, the hint small, a 2 pt accent border when selected.
private struct PickupCard: View {
    let option: PhonePickupOption
    let isSelected: Bool
    let select: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button(action: select) {
            VStack(spacing: 2) {
                Text(option.rangeText)
                    .font(.system(size: 20, weight: .semibold))
                Text(option.hint)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay(shape.strokeBorder(borderStyle, lineWidth: isSelected ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.spoken)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    private var borderStyle: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(.primary.opacity(contrast == .increased ? 0.5 : 0.12))
    }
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
        .padding(.horizontal, 70)
    }
}

/// Question on the left, the value in the accent on the right, a whole-number slider below with its
/// ends labelled (Screens › Onboarding — Phone time and work hours).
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
                    .font(.system(size: 14, weight: .medium))
                Spacer()
                Text(short(value))
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            Slider(value: sliderValue, in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                .accessibilityLabel(question)
                .accessibilityValue(spoken(value))
            HStack {
                Text(short(range.lowerBound))
                Spacer()
                Text(short(range.upperBound))
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }

    private var sliderValue: Binding<Double> {
        Binding(get: { Double(value) }, set: { value = Int($0.rounded()) })
    }
}
