import AppKit
import SwiftUI
@testable import Pinfocus

// The scenes `AppStoreScreenshotTests` composes: the canvas, bezelled displays, desktop pictures and
// stand-in windows the real pin, popover, Settings and onboarding views are shown in.

/// The 1440×900 canvas: a pale backdrop the cobalt windows stand out on, a caption with one line of
/// detail across the top, and the scene standing on the bottom edge.
struct Screenshot<Content: View>: View {
    let caption: String
    let detail: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [Color(cobaltHex: 0xF4F8FF), Color(cobaltHex: 0xCFDDFF)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Cobalt.accent.opacity(0.55), Cobalt.accent.opacity(0)],
                center: UnitPoint(x: 0.12, y: 0.95),
                startRadius: 0,
                endRadius: 620
            )
            RadialGradient(
                colors: [Cobalt.cobalt.opacity(0.30), Cobalt.cobalt.opacity(0)],
                center: UnitPoint(x: 0.92, y: 0.75),
                startRadius: 0,
                endRadius: 560
            )
            content()
            VStack(spacing: 8) {
                Text(caption)
                    .font(Cobalt.headline(50))
                    .foregroundStyle(Cobalt.night)
                Text(detail)
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(Cobalt.night.opacity(0.66))
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 34)
        }
        .frame(width: AppStoreScreenshotTests.canvas.width, height: AppStoreScreenshotTests.canvas.height)
        .clipped()
    }
}

/// A display with a thin dark bezel. `content` is laid out at 1/`zoom` of the display and magnified, so
/// the pin and the popover read at App Store thumbnail size. A cropped display runs off the bottom edge.
struct DisplayFrame<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    let zoom: CGFloat
    var cropsBottom = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 20,
            bottomLeadingRadius: cropsBottom ? 0 : 20,
            bottomTrailingRadius: cropsBottom ? 0 : 20,
            topTrailingRadius: 20,
            style: .continuous
        )
        content()
            .frame(width: width / zoom, height: height / zoom)
            .scaleEffect(zoom)
            .frame(width: width, height: height)
            .clipShape(shape)
            .padding(.top, 9)
            .padding(.horizontal, 9)
            .padding(.bottom, cropsBottom ? 0 : 9)
            .background(
                Color(cobaltHex: 0x0B0C12),
                in: UnevenRoundedRectangle(
                    topLeadingRadius: 28,
                    bottomLeadingRadius: cropsBottom ? 0 : 28,
                    bottomTrailingRadius: cropsBottom ? 0 : 28,
                    topTrailingRadius: 28,
                    style: .continuous
                )
            )
            .shadow(color: Cobalt.night.opacity(0.35), radius: 36, y: 18)
            .offset(y: cropsBottom ? 60 : 0)
    }
}

/// A desktop picture: soft colour fields for the glass to pick up. `daylight` is the pale one, for the
/// pin in its light appearance.
struct Wallpaper: View {
    enum Palette { case aurora, ember, daylight }
    let palette: Palette

    var body: some View {
        GeometryReader { proxy in
            let side = max(proxy.size.width, proxy.size.height)
            ZStack {
                switch palette {
                case .aurora:
                    Color(cobaltHex: 0x0B1026)
                    blob(0x2F5BFF, x: 0.20, y: 0.25, radius: 0.60, side: side)
                    blob(0x9B5CFF, x: 0.85, y: 0.15, radius: 0.50, side: side)
                    blob(0x19C3B1, x: 0.70, y: 0.95, radius: 0.55, side: side)
                    blob(0xFF7A59, x: 0.05, y: 1.00, radius: 0.40, side: side)
                case .ember:
                    Color(cobaltHex: 0x1A0B22)
                    blob(0xFF6B4A, x: 0.15, y: 0.20, radius: 0.60, side: side)
                    blob(0xFFB347, x: 0.90, y: 0.90, radius: 0.55, side: side)
                    blob(0xC0398F, x: 0.80, y: 0.10, radius: 0.50, side: side)
                case .daylight:
                    Color(cobaltHex: 0xCFDDFF)
                    blob(0x8FB0FF, x: 0.15, y: 0.20, radius: 0.60, side: side)
                    blob(0xC9B8FF, x: 0.85, y: 0.15, radius: 0.50, side: side)
                    blob(0x8FE3FF, x: 0.70, y: 0.95, radius: 0.55, side: side)
                    blob(0xFFC2A8, x: 0.05, y: 1.00, radius: 0.40, side: side)
                }
            }
        }
        .clipped()
    }

    private func blob(_ hex: UInt32, x: CGFloat, y: CGFloat, radius: CGFloat, side: CGFloat) -> some View {
        RadialGradient(
            colors: [Color(cobaltHex: hex).opacity(0.9), Color(cobaltHex: hex).opacity(0)],
            center: UnitPoint(x: x, y: y),
            startRadius: 0,
            endRadius: side * radius
        )
    }
}

/// A full-screen writing app, light: a document list and a page of text for the pin to float over.
struct WritingApp: View {
    private static let documents = ["Launch notes", "Reading list", "Interview questions", "Weekly review", "Ideas"]
    private static let paragraphs = [
        "The plan for this week is simple: one thing at a time. Each morning starts with the hardest task, "
            + "while the day is still quiet, and nothing else gets a turn until the timer says so.",
        "Thirty minutes is long enough to get somewhere and short enough to begin without dread. "
            + "When the bell rings, stand up, look out of the window, and let the next step arrive on its own.",
        "Four rounds make a set. After the fourth, take the long break and mean it: walk, eat, call someone. "
            + "The work will still be there, and it will look smaller when you come back.",
    ]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Notes").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 6)
                ForEach(Self.documents, id: \.self) { title in
                    Text(title)
                        .font(.system(size: 13, weight: title == Self.documents[0] ? .semibold : .regular))
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                        .background(
                            title == Self.documents[0] ? Color.black.opacity(0.07) : .clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                }
                Spacer()
            }
            .padding(.top, 44)
            .padding(.horizontal, 12)
            .frame(width: 190)
            .background { Rectangle().fill(Color(cobaltHex: 0xF1F1F4)) }

            VStack(alignment: .leading, spacing: 0) {
                // The note's cover picture: something colourful for the pin's glass to sit over.
                Wallpaper(palette: .aurora).frame(height: 132)
                VStack(alignment: .leading, spacing: 14) {
                    Text("Launch notes").font(.system(size: 30, weight: .bold, design: .serif))
                    Text("Monday").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    ForEach(Self.paragraphs, id: \.self) { paragraph in
                        Text(paragraph).font(.system(size: 15, design: .serif)).lineSpacing(6)
                    }
                }
                .frame(width: 420, alignment: .leading)
                .padding(.top, 30)
                .padding(.leading, 48)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { Rectangle().fill(Color.white) }
        }
        .foregroundStyle(Color(cobaltHex: 0x1D1D1F))
        .environment(\.colorScheme, .light)
    }
}

/// A small dark editor window, so the larger display shows work in progress under its pin.
struct CodeWindow: View {
    private static let lines: [(String, UInt32)] = [
        ("func nextPhase(after phase: Phase) -> Phase {", 0xC9D1FF),
        ("    switch phase {", 0xC9D1FF),
        ("    case .focus where round == roundsPerSet:", 0x8FE3FF),
        ("        return .longBreak", 0xFFB86B),
        ("    case .focus:", 0x8FE3FF),
        ("        return .shortBreak", 0xFFB86B),
        ("    case .shortBreak, .longBreak:", 0x8FE3FF),
        ("        return .focus", 0xFFB86B),
        ("    }", 0xC9D1FF),
        ("}", 0xC9D1FF),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                TrafficLights().padding(.leading, 12)
                Spacer()
                Text("TimerEngine.swift").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Color.clear.frame(width: 60, height: 1)
            }
            .frame(height: 30)
            .background(Color.white.opacity(0.06))
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Self.lines, id: \.0) { line in
                    Text(line.0)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Color(cobaltHex: line.1))
                }
            }
            .padding(16)
        }
        .frame(width: 380, alignment: .leading)
        .background(Color(cobaltHex: 0x14162B))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
    }
}

/// The top of a desktop: the menu bar with the chip (as the running status item) on the right. The chip's
/// frame is published through `ChipAnchorKey`, so a popover can hang from it.
struct MenuBarStrip: View {
    static let height: CGFloat = 26

    @ObservedObject var engine: TimerEngine
    /// Off for a narrow display: only the app name stays on the left, so the right end is never cut.
    var showsMenus = true

    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: "apple.logo").font(.system(size: 14))
            Text("Finder").bold()
            if showsMenus {
                Text("File"); Text("Edit"); Text("View"); Text("Go")
            }
            Spacer()
            MenuBarStatusItems(engine: engine)
        }
        .modifier(MenuBarChrome())
    }
}

/// The right end of the menu bar: the chip, Wi-Fi, battery and the clock.
struct MenuBarStatusItems: View {
    @ObservedObject var engine: TimerEngine

    var body: some View {
        let content = ChipContent.make(phase: engine.phase, state: engine.state, remaining: engine.remaining())
        HStack(spacing: 18) {
            Image(nsImage: ChipImage.make(content))
                .renderingMode(.template)
                .anchorPreference(key: ChipAnchorKey.self, value: .bounds) { $0 }
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("Mon 9:41")
        }
    }
}

/// The menu bar's text style, height and translucent bar.
struct MenuBarChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: MenuBarStrip.height)
            .background(.ultraThinMaterial)
            .environment(\.colorScheme, .dark)
    }
}

/// Where the chip sits in a `MenuBarStrip`, for the ancestor that places the popover under it.
struct ChipAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// A popover body: the popover's night tint over a blur of the desktop. `arrowX` adds the arrow pointing up
/// at the chip, that far from the card's centre line.
struct PopoverCard<Content: View>: View {
    var arrowX: CGFloat?
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = PopoverShape(cornerRadius: 14, arrowX: arrowX)
        content()
            .padding(.top, arrowX == nil ? 0 : PopoverShape.arrowHeight)
            .background(Color(nsColor: PopoverView.tint))
            .background(.ultraThinMaterial)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.14)))
            .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
            .environment(\.colorScheme, .dark)
    }
}

/// A rounded rectangle with, when `arrowX` is set, an arrow on its top edge that far from the centre, drawn
/// as one outline so the border runs round the arrow too.
nonisolated struct PopoverShape: InsettableShape {
    static let arrowHeight: CGFloat = 10
    static let arrowWidth: CGFloat = 22

    let cornerRadius: CGFloat
    let arrowX: CGFloat?
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> PopoverShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard let arrowX else {
            return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)
        }
        let body = CGRect(x: rect.minX, y: rect.minY + Self.arrowHeight, width: rect.width, height: rect.height - Self.arrowHeight)
        let radius = cornerRadius
        let tipX = rect.midX + arrowX
        var path = Path()
        path.move(to: CGPoint(x: body.minX + radius, y: body.minY))
        path.addLine(to: CGPoint(x: tipX - Self.arrowWidth / 2, y: body.minY))
        path.addLine(to: CGPoint(x: tipX, y: rect.minY))
        path.addLine(to: CGPoint(x: tipX + Self.arrowWidth / 2, y: body.minY))
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.minY), tangent2End: CGPoint(x: body.maxX, y: body.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.maxY), tangent2End: CGPoint(x: body.minX, y: body.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.maxY), tangent2End: CGPoint(x: body.minX, y: body.minY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.minY), tangent2End: CGPoint(x: body.maxX, y: body.minY), radius: radius)
        path.closeSubpath()
        return path
    }
}

/// The close, minimise and zoom buttons.
struct TrafficLights: View {
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Color(red: 1, green: 0.37, blue: 0.34))
            Circle().fill(Color(red: 1, green: 0.74, blue: 0.18))
            Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25))
        }
        .frame(height: 12)
    }
}

/// A Cobalt window, Settings or onboarding: the real view with the traffic lights over its clear title bar.
struct CobaltWindowFrame<Content: View>: View {
    let cornerRadius: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .overlay(alignment: .topLeading) {
                TrafficLights()
                    .padding(.leading, 14)
                    .frame(height: 38)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.18)))
            .shadow(color: Cobalt.night.opacity(0.45), radius: 36, y: 18)
    }
}
