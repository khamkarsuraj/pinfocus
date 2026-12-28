import AppKit
import SwiftUI
@testable import Pinfocus

// The scenes `SiteScreenshotTests` adds to the App Store ones: a whole display without a bezel, the popover
// under the chip, and the pointer with its countdown.

/// What a display shows, with nothing outside it: the website draws the device frame. `content` is laid out
/// over the wallpaper at 1/`zoom` of `canvas` and magnified, so pins and the popover read at the website's
/// sizes. The menu bar is drawn when `engine` is given; a full-screen app has none. `showsMenus` off drops
/// the Finder menus for a display too narrow to hold the whole bar.
struct Desktop<Content: View>: View {
    let canvas: CGSize
    let zoom: CGFloat
    var palette: Wallpaper.Palette = .aurora
    var engine: TimerEngine?
    var showsMenus = true
    @ViewBuilder let content: (DesktopLayout) -> Content

    var body: some View {
        Wallpaper(palette: palette)
            .overlay(alignment: .top) {
                if let engine { MenuBarStrip(engine: engine, showsMenus: showsMenus) }
            }
            .overlayPreferenceValue(ChipAnchorKey.self) { anchor in
                GeometryReader { proxy in
                    ZStack { content(DesktopLayout(size: proxy.size, chip: anchor.map { proxy[$0] })) }
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .frame(width: canvas.width / zoom, height: canvas.height / zoom)
            .scaleEffect(zoom)
            .frame(width: canvas.width, height: canvas.height)
            .clipped()
    }
}

/// What a `Desktop`'s content can place itself by: the display's size in its own points, and the chip's frame.
struct DesktopLayout {
    let size: CGSize
    let chip: CGRect?
}

/// The popover hanging from the chip as `NSPopover` places it: the arrow on the chip's centre, the body
/// shifted left as far as it must to stay on the display.
struct PopoverUnderChip<Content: View>: View {
    let layout: DesktopLayout
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let chip = layout.chip {
            let centre = min(chip.midX, layout.size.width - 10 - PopoverView.width / 2)
            PopoverCard(arrowX: chip.midX - centre, content: content)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .offset(x: centre - layout.size.width / 2, y: MenuBarStrip.height + 1)
        }
    }
}

/// The countdown bubble where the app puts it: beside the pointer, below and to the right of its tip.
struct PointerScene: View {
    let countdown: PointerCountdown
    let accent: Color

    var body: some View {
        PointerCountdownView(countdown: countdown, accent: accent)
            .padding(.leading, PointerCountdownPlacement.gapRight)
            .padding(.top, PointerCountdownPlacement.gapVertical)
            .overlay(alignment: .topLeading) { PointerArrow() }
            .fixedSize()
    }
}

/// The arrow pointer, black with a white outline, its tip at the top-left corner.
struct PointerArrow: View {
    private static let outline: [CGPoint] = [
        CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 17), CGPoint(x: 4.4, y: 13), CGPoint(x: 7.3, y: 19.6),
        CGPoint(x: 10, y: 18.4), CGPoint(x: 7.2, y: 12.3), CGPoint(x: 12.6, y: 12.3),
    ]

    var body: some View {
        let shape = Path { path in
            path.addLines(Self.outline)
            path.closeSubpath()
        }
        shape.fill(.black)
            .overlay(shape.stroke(.white, style: StrokeStyle(lineWidth: 1.2, lineJoin: .miter)))
            .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
            .frame(width: 13, height: 20, alignment: .topLeading)
    }
}
