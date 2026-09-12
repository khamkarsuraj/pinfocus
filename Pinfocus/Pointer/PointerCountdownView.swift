import SwiftUI

/// The bubble beside the pointer (#75): a small ring and "Break in 3" on the pin's capsule surface.
///
/// The ring empties a step each second in the accent colour, softer when a break is the phase running out,
/// as on the pin (FR-17). The number uses monospaced digits so the bubble keeps its width as it counts (it
/// narrows once, from 10 to 9), and rolls down where the system has the numeric transition (macOS 14) and
/// Reduce Motion is off.
struct PointerCountdownView: View {
    let countdown: PointerCountdown
    let accent: Color
    /// Draws the Reduce Transparency surface regardless of the system setting (snapshot renders).
    var solidSurface = false

    static let height: CGFloat = 30

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A break is what is running out when focus is next.
    private var ringColor: Color {
        countdown.upcoming == .focus ? accent.opacity(0.55) : accent
    }

    var body: some View {
        HStack(spacing: 7) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.2), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: countdown.fraction)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 13, height: 13)

            HStack(spacing: 4) {
                Text(countdown.lead)
                number
            }
            .font(.system(size: 13, weight: .bold))
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .frame(height: Self.height)
        .modifier(PinSurface(forceSolid: solidSurface))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: countdown.seconds)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(countdown.spoken)
    }

    @ViewBuilder private var number: some View {
        let text = Text("\(countdown.seconds)").monospacedDigit()
        if #available(macOS 14, *) {
            text.contentTransition(.numericText(countsDown: true))
        } else {
            text
        }
    }
}
