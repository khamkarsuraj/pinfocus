import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct ActivationHelperTests {
    @Test func expectingAWindowHoldsTheYieldForAMoment() {
        let helper = ActivationHelper.shared
        helper.expectWindow(within: 0.5)
        let until = helper.windowExpectedUntil
        #expect(until > Date())
        #expect(until <= Date().addingTimeInterval(0.5))

        // A shorter expectation never cuts an existing one short.
        helper.expectWindow(within: 0.1)
        #expect(helper.windowExpectedUntil == until)
        helper.yieldIfIdle()
    }

    @Test func frontWindowIsATitledVisibleOne() {
        let hidden = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        hidden.isReleasedWhenClosed = false
        #expect(ActivationHelper.frontWindow() !== hidden, "A window that was never shown does not count")
        let pin = PinPanel(size: .regular)
        #expect(!pin.styleMask.contains(.titled) || !pin.canBecomeKey, "Pins never count as the front window")
    }
}
