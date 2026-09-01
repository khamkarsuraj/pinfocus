import SwiftUI

/// One wide glass row: a glyph, a title with an optional second line, and a control on the right.
/// It brightens under the pointer.
struct CobaltRow<Trailing: View>: View {
    let symbol: String
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Cobalt.text)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Cobalt.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 10))
        .frame(minHeight: subtitle == nil ? 50 : 58)
        .cobaltGlass(in: shape, fill: isHovering ? 0.12 : 0.08, border: 0.1)
        .onHover { isHovering = $0 }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isHovering)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }
}

/// A row whose control is a check toggle. The toggle carries the row's title for VoiceOver.
struct CobaltToggleRow: View {
    let symbol: String
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool
    var hint: String?

    var body: some View {
        CobaltRow(symbol: symbol, title: title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(CobaltCheckToggleStyle())
                .accessibilityHint(hint ?? "")
        }
    }
}

/// The small capitals above a group of rows: "DISPLAYS".
struct CobaltSectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .semibold))
            .kerning(1)
            .foregroundStyle(Cobalt.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 6, leading: 4, bottom: 0, trailing: 4))
            .accessibilityAddTraits(.isHeader)
    }
}

/// A Settings pane: a floating hero, the heavy headline with a line under it, then the rows and an
/// optional footer line, all in a 580 pt column that scrolls when a pane outgrows the window.
struct CobaltPane<Hero: View, Rows: View, Footer: View>: View {
    static var columnWidth: CGFloat { 580 }

    let title: String
    let subtitle: String
    @ViewBuilder var hero: () -> Hero
    @ViewBuilder var rows: () -> Rows
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                hero()
                VStack(spacing: 6) {
                    Text(title)
                        .font(Cobalt.headline(30))
                        .kerning(-0.6)
                        .foregroundStyle(Cobalt.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Cobalt.secondaryText)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 8) {
                    rows()
                }
                footer()
                    .font(.system(size: 12))
                    .foregroundStyle(Cobalt.secondaryText)
            }
            .frame(width: Self.columnWidth)
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
            .padding(.bottom, 6)
        }
    }
}

extension CobaltPane where Footer == EmptyView {
    init(title: String, subtitle: String, @ViewBuilder hero: @escaping () -> Hero, @ViewBuilder rows: @escaping () -> Rows) {
        self.init(title: title, subtitle: subtitle, hero: hero, rows: rows, footer: { EmptyView() })
    }
}
