import AppKit
import SwiftUI

// Steps 4 and 5 of `OnboardingView`: the phone-time result with the suggested lengths, and the pin
// placement page with its desktop sketch.

// MARK: - Step 4

struct ResultStep: View {
    let estimate: PhoneTimeEstimate
    @Binding var lengths: SuggestedLengths

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text(OnboardingCopy.resultLead)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                HStack(alignment: .center, spacing: 22) {
                    BigNumber(time: estimate.perDay, period: OnboardingCopy.perDay)
                    Rectangle()
                        .fill(.primary.opacity(0.14))
                        .frame(width: 1, height: 28)
                    BigNumber(time: estimate.perWeek, period: OnboardingCopy.perWeek)
                }
                Text(OnboardingCopy.resultTrail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            // One sentence of static text for VoiceOver instead of two big numbers and a trail (#28).
            .accessibilityRepresentation { Text(estimate.sentence) }

            lengthsCard
            VStack(spacing: 4) {
                Text(OnboardingCopy.resultWhy)
                Text(OnboardingCopy.resultFootnote)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 60)
    }

    /// Focus, short break and long break as steppers, the way Settings › Timer shows them.
    private var lengthsCard: some View {
        VStack(spacing: 0) {
            LengthRow(OnboardingCopy.focusLabel, value: $lengths.focusMinutes)
            Divider()
            LengthRow(OnboardingCopy.shortBreakLabel, value: $lengths.shortBreakMinutes)
            Divider()
            LengthRow(OnboardingCopy.longBreakLabel, detail: OnboardingCopy.longBreakDetail, value: $lengths.longBreakMinutes)
        }
        .frame(maxWidth: 440)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.1)))
    }
}

/// "2.1" large with "hours a day" beside it.
private struct BigNumber: View {
    let time: PhoneTimeEstimate.FormattedTime
    let period: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(time.number)
                .font(.system(size: 40, weight: .bold))
                .monospacedDigit()
            Text("\(time.unit) \(period)")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
        }
    }
}

/// One row of the lengths card: label, optional grey detail, then "25 min" and a stepper.
private struct LengthRow: View {
    let title: String
    var detail: String?
    @Binding var value: Int

    init(_ title: String, detail: String? = nil, value: Binding<Int>) {
        self.title = title
        self.detail = detail
        _value = value
    }

    var body: some View {
        HStack {
            Text(title)
            if let detail {
                Text(detail).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(value) min")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Stepper(title, value: $value, in: TimerSettingsView.minuteRange)
                .labelsHidden()
                .accessibilityValue("\(value) minutes")
        }
        .font(.system(size: 13))
        .padding(EdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 14))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

// MARK: - Step 5

struct PlacePinStep: View {
    let displayCount: Int
    let accent: Color

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                StepTitle(text: OnboardingCopy.placePinTitle)
                Text(bodyText)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            DesktopIllustration(accent: accent)
        }
        .padding(.horizontal, 50)
    }

    private var bodyText: String {
        displayCount > 1 ? OnboardingCopy.placePinBody + " " + OnboardingCopy.placePinEveryDisplay : OnboardingCopy.placePinBody
    }
}

/// A 440×200 sketch of a desktop: the menu bar with a ringed chip, a window, and a pin with a drag hint
/// (Screens › Onboarding — Place your first pin). Decorative, hidden from VoiceOver.
private struct DesktopIllustration: View {
    let accent: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.quaternary.opacity(0.5))
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.primary.opacity(0.1))

            // Menu bar with the chip and the clock.
            HStack(spacing: 10) {
                Spacer()
                Text("25:00")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                    .padding(.horizontal, 6)
                    .frame(height: 16)
                    .background(.primary, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(accent, lineWidth: 2).padding(-3))
                Text("9:41 AM")
                    .font(.system(size: 10))
            }
            .padding(.horizontal, 10)
            .frame(height: 22)

            // A window.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: .black.opacity(0.1), radius: 9, y: 6)
                .frame(width: 250, height: 170)
                .offset(x: 24, y: 48)

            // The pin.
            HStack(spacing: 9) {
                ZStack {
                    Circle().stroke(.primary.opacity(0.1), lineWidth: 3.5)
                    Circle().stroke(accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                }
                .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("25:00")
                        .font(.system(size: 19, weight: .semibold, design: .monospaced))
                    Text("Ready · 1 of 4")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: 150, height: 54)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.12)))
            .shadow(color: .black.opacity(0.16), radius: 9, y: 6)
            .offset(x: 440 - 150 - 16, y: 34)

            // Dashed curve from under the pin down to the hint, with an arrow head at the end.
            Path { path in
                path.move(to: CGPoint(x: 346, y: 104))
                path.addCurve(to: CGPoint(x: 302, y: 136), control1: CGPoint(x: 334, y: 126), control2: CGPoint(x: 322, y: 132))
            }
            .stroke(.secondary, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [3, 4]))
            Path { path in
                path.move(to: CGPoint(x: 308, y: 130))
                path.addLine(to: CGPoint(x: 301, y: 137))
                path.addLine(to: CGPoint(x: 310, y: 139))
            }
            .stroke(.secondary, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))

            Text(OnboardingCopy.dragHint)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .offset(x: 196, y: 148)
        }
        .frame(width: 440, height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }
}
