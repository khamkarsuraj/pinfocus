import AppKit
import SwiftUI

// Steps 4 and 5 of `OnboardingView`: the phone-time result with the suggested lengths, and the pin
// placement page with its desktop sketch.

// MARK: - Step 4

struct ResultStep: View {
    let estimate: PhoneTimeEstimate
    @Binding var lengths: SuggestedLengths

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(OnboardingCopy.resultLead)
                    .font(.system(size: 12))
                    .foregroundStyle(Cobalt.secondaryText)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    BigNumber(time: estimate.perDay, period: OnboardingCopy.perDay)
                    Text("·")
                        .font(Cobalt.headline(30))
                        .foregroundStyle(Cobalt.text)
                    BigNumber(time: estimate.perWeek, period: OnboardingCopy.perWeek)
                }
                Text(OnboardingCopy.resultTrail)
                    .font(.system(size: 12))
                    .foregroundStyle(Cobalt.secondaryText)
            }
            // One sentence of static text for VoiceOver instead of two big numbers and a trail (#28).
            .accessibilityRepresentation { Text(estimate.sentence) }

            lengthRows
            VStack(spacing: 2) {
                Text(OnboardingCopy.resultWhy)
                Text(OnboardingCopy.resultFootnote)
            }
            .font(.system(size: 11))
            .foregroundStyle(Cobalt.secondaryText)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
        }
    }

    /// Focus, short break and long break with − and +, the way Settings › Timer shows them.
    private var lengthRows: some View {
        VStack(spacing: 6) {
            LengthRow(OnboardingCopy.focusLabel, value: $lengths.focusMinutes)
            LengthRow(OnboardingCopy.shortBreakLabel, value: $lengths.shortBreakMinutes)
            LengthRow(OnboardingCopy.longBreakLabel, detail: OnboardingCopy.longBreakDetail, value: $lengths.longBreakMinutes)
        }
        .frame(width: 400)
    }
}

/// "2.1 hours" heavy with "a day" small beside it.
private struct BigNumber: View {
    let time: PhoneTimeEstimate.FormattedTime
    let period: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(time.text)
                .font(Cobalt.headline(30))
                .kerning(-0.6)
                .monospacedDigit()
                .foregroundStyle(Cobalt.text)
            Text(period)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Cobalt.secondaryText)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// One glass row of the lengths: label, optional grey detail, then "25 min" with − and +.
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
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Cobalt.text)
            if let detail {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Cobalt.secondaryText)
            }
            Spacer()
            CobaltStepper(
                title: title,
                value: $value,
                range: TimerSettingsView.minuteRange,
                text: "\(value) min",
                spoken: "\(value) minutes",
                buttonSize: 28,
                fontSize: 13
            )
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(height: 38)
        .cobaltGlass(in: shape, fill: 0.08, border: 0.1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }
}

// MARK: - Step 5

struct PlacePinStep: View {
    let displayCount: Int
    let accent: Color

    var body: some View {
        VStack(spacing: 14) {
            DesktopIllustration(accent: accent)
            VStack(spacing: 6) {
                StepTitle(text: OnboardingCopy.placePinTitle)
                StepBody(text: bodyText)
            }
        }
    }

    private var bodyText: String {
        displayCount > 1 ? OnboardingCopy.placePinBody + " " + OnboardingCopy.placePinEveryDisplay : OnboardingCopy.placePinBody
    }
}

/// A 360×150 sketch of a desktop: the menu bar with the chip, and a floating pin with a drag hint under
/// it. Decorative, hidden from VoiceOver.
private struct DesktopIllustration: View {
    let accent: Color

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)

            // Menu bar with the chip and the clock.
            HStack(spacing: 10) {
                Spacer()
                Text("25:00")
                    .font(.system(size: 10, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Cobalt.night)
                    .padding(.horizontal, 6)
                    .frame(height: 15)
                    .background(.white, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                Text("9:41 AM")
                    .font(.system(size: 10))
                    .foregroundStyle(Cobalt.secondaryText)
            }
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(Cobalt.glass.opacity(0.55))

            // The pin.
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 3)
                    Circle().stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                .frame(width: 27, height: 27)
                VStack(alignment: .leading, spacing: 0) {
                    Text("25:00")
                        .font(.system(size: 18, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Cobalt.text)
                    Text("Ready · 1 of 4")
                        .font(.system(size: 10))
                        .foregroundStyle(Cobalt.secondaryText)
                }
            }
            .padding(EdgeInsets(top: 8, leading: 9, bottom: 8, trailing: 14))
            .background(Cobalt.glass.opacity(0.6), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.22)))
            .shadow(color: Color(cobaltHex: 0x04083C).opacity(0.5), radius: 15, y: 12)
            .modifier(CobaltFloat())
            .padding(.top, 40)
            .padding(.trailing, 18)

            Text(OnboardingCopy.dragHint)
                .font(.system(size: 11))
                .foregroundStyle(Cobalt.secondaryText)
                .padding(.top, 108)
                .padding(.trailing, 30)
        }
        .frame(width: 360, height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.2)))
        .accessibilityHidden(true)
    }
}
