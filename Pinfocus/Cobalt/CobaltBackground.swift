import AppKit
import SwiftUI

/// The window backdrop: the cobalt gradient under a 6 pt grid of dots, fading to night at the foot.
/// `dimmed` lays the dark glass over it, as the Settings window does.
struct CobaltBackground: View {
    var dimmed = false

    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Cobalt.cobalt, location: 0),
                    .init(color: Cobalt.deepCobalt, location: 0.55),
                    .init(color: Cobalt.night, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(nsImage: Self.dots)
                .resizable(resizingMode: .tile)
            LinearGradient(
                stops: [.init(color: Cobalt.night.opacity(0), location: 0.55), .init(color: Cobalt.night.opacity(0.85), location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
            if dimmed {
                Cobalt.glass.opacity(0.5)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// One 6 pt tile of the dotted texture: a 2 pt dot of 16 % white.
    private static let dots = NSImage(size: NSSize(width: 6, height: 6), flipped: false) { _ in
        NSColor.white.withAlphaComponent(0.16).setFill()
        NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 2, height: 2)).fill()
        return true
    }
}

/// Lifts a hero six points and back over six seconds. Still with Reduce Motion.
struct CobaltFloat: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isUp = false

    func body(content: Content) -> some View {
        content
            .offset(y: isUp ? -6 : 0)
            .onAppear { float(!reduceMotion) }
            .onChange(of: reduceMotion) { float(!$0) }
    }

    /// Starts the float, or settles the hero back when Reduce Motion comes on while it shows.
    private func float(_ floats: Bool) {
        if floats {
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { isUp = true }
        } else if isUp {
            withAnimation(.easeOut(duration: 0.2)) { isUp = false }
        }
    }
}

/// The floating glyph tile a pane opens with: a white symbol on a 64 pt square of glass.
struct CobaltGlyphHero: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 26, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 64, height: 64)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.22)))
            .shadow(color: Color(cobaltHex: 0x04083C).opacity(0.45), radius: 20, y: 16)
            .modifier(CobaltFloat())
            .accessibilityHidden(true)
    }
}
