import SwiftUI

extension EnvironmentValues {
    /// True inside a surface that is already glass. Glass cannot sample glass, so controls there keep their wash.
    @Entry var isOnCobaltGlass = false
}

extension View {
    /// Liquid Glass in `shape` on macOS 26, tinted with the white wash it replaces so the colour stays the
    /// same. Before macOS 26, and on top of another glass surface, the wash and hairline themselves.
    func cobaltGlass<S: InsettableShape>(in shape: S, fill: Double, border: Double = 0, interactive: Bool = false) -> some View {
        modifier(CobaltGlass(shape: shape, fill: fill, border: border, interactive: interactive))
    }
}

private struct CobaltGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    let fill: Double
    let border: Double
    let interactive: Bool

    @Environment(\.isOnCobaltGlass) private var isOnGlass
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if #available(macOS 26, *), !isOnGlass {
            content
                .environment(\.isOnCobaltGlass, true)
                .glassEffect(Glass.clear.tint(.white.opacity(fill)).interactive(interactive), in: shape)
                // Glass has its own edge; Increase Contrast still gets the hairline.
                .overlay(shape.strokeBorder(.white.opacity(contrast == .increased ? border : 0)))
        } else {
            content
                .background(Color.white.opacity(fill), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(border)))
        }
    }
}
