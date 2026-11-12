import AppKit
import Testing
@testable import Pinfocus

/// The three pin sizes (FR-10, #88): Mini, Compact and Regular, each larger than the last.
struct PinSizeTests {
    @Test func sizesGrowFromMiniToRegular() {
        #expect(PinSize.allCases == [.mini, .compact, .regular])
        let dimensions = PinSize.allCases.map(\.dimensions)
        let widthsAscend = zip(dimensions, dimensions.dropFirst()).allSatisfy { $0.width < $1.width }
        let heightsAscend = zip(dimensions, dimensions.dropFirst()).allSatisfy { $0.height < $1.height }
        #expect(widthsAscend)
        #expect(heightsAscend)
    }

    @Test func onlyMiniIsACapsule() {
        #expect(PinSize.mini.cornerRadius == PinSize.mini.dimensions.height / 2)
        #expect(PinSize.compact.cornerRadius == nil)
        #expect(PinSize.regular.cornerRadius == nil)
    }

    @Test func menuTitlesAndRawValuesAreStable() {
        #expect(PinSize.allCases.map(\.menuTitle) == ["Mini", "Compact", "Regular"])
        #expect(PinSize(rawValue: "mini") == .mini)
        #expect(PinSize(rawValue: "compact") == .compact)
    }
}
