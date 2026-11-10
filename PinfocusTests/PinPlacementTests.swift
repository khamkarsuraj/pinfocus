import CoreGraphics
import Testing
@testable import Pinfocus

struct PinPlacementTests {
    private let size = CGSize(width: 240, height: 72)
    private let laptop = CGRect(x: 0, y: 65, width: 1512, height: 884)
    private let external = CGRect(x: 1512, y: -98, width: 1920, height: 1050)

    @Test func cornersMapToUnitFractions() {
        let bottomLeft = PinPlacement.fraction(of: laptop.origin, size: size, in: laptop)
        #expect(bottomLeft == CGPoint(x: 0, y: 0))

        let topRight = CGPoint(x: laptop.maxX - size.width, y: laptop.maxY - size.height)
        #expect(PinPlacement.fraction(of: topRight, size: size, in: laptop) == CGPoint(x: 1, y: 1))
    }

    @Test func fractionRoundTripsThroughOrigin() {
        let origin = CGPoint(x: 300, y: 400)
        let fraction = PinPlacement.fraction(of: origin, size: size, in: laptop)
        let back = PinPlacement.origin(fraction: fraction, size: size, in: laptop)
        #expect(abs(back.x - origin.x) < 0.001 && abs(back.y - origin.y) < 0.001)
    }

    @Test func sameCornerAfterResolutionChange() {
        let topRight = CGPoint(x: laptop.maxX - size.width - 12, y: laptop.maxY - size.height - 12)
        let fraction = PinPlacement.fraction(of: topRight, size: size, in: laptop)
        let moved = PinPlacement.origin(fraction: fraction, size: size, in: external)
        // Still inside the external display, and hugging its top-right corner.
        #expect(external.contains(CGRect(origin: moved, size: size)))
        #expect(external.maxX - (moved.x + size.width) < 20)
        #expect(external.maxY - (moved.y + size.height) < 20)
    }

    @Test func outOfRangeFractionsStayOnScreen() {
        let origin = PinPlacement.origin(fraction: CGPoint(x: 5, y: -3), size: size, in: external)
        #expect(origin == CGPoint(x: external.maxX - size.width, y: external.minY))
        // Non-finite values are treated as unset and land at the frame's origin.
        let junk = PinPlacement.origin(fraction: CGPoint(x: CGFloat.nan, y: CGFloat.infinity), size: size, in: external)
        #expect(junk == external.origin)
    }

    @Test func clampedKeepsTheWholePinInside() {
        let offScreen = CGPoint(x: laptop.maxX - 10, y: laptop.minY - 50)
        let clamped = PinPlacement.clamped(offScreen, size: size, in: laptop)
        #expect(clamped == CGPoint(x: laptop.maxX - size.width, y: laptop.minY))
        #expect(laptop.contains(CGRect(origin: clamped, size: size)))

        let inside = CGPoint(x: 500, y: 300)
        #expect(PinPlacement.clamped(inside, size: size, in: laptop) == inside)
    }

    @Test func aDroppedPinLandsOnTheDisplayUnderItsCentre() {
        let frames = [laptop, external]
        let onExternal = CGRect(origin: CGPoint(x: external.minX + 100, y: external.minY + 100), size: size)
        #expect(PinPlacement.landingIndex(of: onExternal, in: frames) == 1)

        // Straddling the seam: the centre decides.
        let mostlyOnLaptop = CGRect(origin: CGPoint(x: laptop.maxX - 200, y: 300), size: size)
        #expect(PinPlacement.landingIndex(of: mostlyOnLaptop, in: frames) == 0)
        let mostlyOnExternal = CGRect(origin: CGPoint(x: laptop.maxX - 40, y: 300), size: size)
        #expect(PinPlacement.landingIndex(of: mostlyOnExternal, in: frames) == 1)
    }

    @Test func aPinWhoseCentreIsOffEveryDisplayLandsOnTheOneItOverlapsMost() {
        let frames = [laptop, external]
        // Centre below the laptop's bottom edge, top strip still over the laptop.
        let hanging = CGRect(origin: CGPoint(x: 300, y: laptop.minY - 60), size: size)
        #expect(PinPlacement.landingIndex(of: hanging, in: frames) == 0)

        let nowhere = CGRect(origin: CGPoint(x: -5000, y: -5000), size: size)
        #expect(PinPlacement.landingIndex(of: nowhere, in: frames) == nil)
        #expect(PinPlacement.landingIndex(of: hanging, in: []) == nil)
    }

    @Test func pinLargerThanTheDisplayAnchorsAtTheOrigin() {
        let tiny = CGRect(x: 0, y: 0, width: 100, height: 50)
        #expect(PinPlacement.clamped(CGPoint(x: 30, y: 30), size: size, in: tiny) == tiny.origin)
        #expect(PinPlacement.origin(fraction: CGPoint(x: 1, y: 1), size: size, in: tiny) == CGPoint(x: 1, y: 1))
    }
}
