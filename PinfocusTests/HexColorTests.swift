import AppKit
import Testing
@testable import Pinfocus

struct HexColorTests {
    @Test func parsesAndFormatsRoundTrip() throws {
        let color = try #require(NSColor(hex: "#FF8800"))
        #expect(color.hexString == "#FF8800")
        #expect(NSColor(hex: "ff8800")?.hexString == "#FF8800")
        #expect(NSColor(hex: " #007AFF ")?.hexString == "#007AFF")
        #expect(NSColor(hex: "#FFF") == nil)
        #expect(NSColor(hex: "#GGGGGG") == nil)
        #expect(NSColor(hex: "") == nil)
    }

    @Test func contrastRatioMatchesWCAG() throws {
        let white = NSColor.white
        let black = NSColor.black
        #expect(abs(white.contrastRatio(against: black) - 21) < 0.01)
        #expect(abs(white.contrastRatio(against: white) - 1) < 0.01)
        let blue = try #require(NSColor(hex: "#007AFF"))
        #expect(abs(blue.contrastRatio(against: white) - 4.0) < 0.1)
    }

    @Test func legibilityNeedsThreeToOneOnBothAppearances() {
        #expect(ThemeColorContrast.isLegible("#007AFF")) // 4.0 on white, 5.2 on black
        #expect(ThemeColorContrast.isLegible("#C0392B")) // 5.4 on white, 3.9 on black
        #expect(ThemeColorContrast.isLegible("#FF8800") == false) // 2.4 on white
        #expect(ThemeColorContrast.isLegible("#FFFF00") == false) // 1.1 on white
        #expect(ThemeColorContrast.isLegible("#000080") == false) // 1.3 on black
        #expect(ThemeColorContrast.isLegible("not a colour") == false)
    }

    @Test func everyOfferedSwatchIsLegible() {
        for hex in Cobalt.themeSwatches {
            #expect(ThemeColorContrast.isLegible(hex), "\(hex) reads on a light and a dark pin")
        }
    }
}
