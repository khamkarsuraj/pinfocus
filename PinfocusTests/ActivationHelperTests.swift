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

    @Test func bringingForwardPutsTheWindowInFrontOfTheOthers() throws {
        let windows = (0..<2).map { _ in
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 80, height: 60),
                styleMask: [.titled],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            return window
        }
        defer { windows.forEach { $0.close() } }
        let (settings, other) = (windows[0], windows[1])
        ActivationHelper.bringForward(other)
        ActivationHelper.bringForward(settings)
        #expect(settings.isVisible && other.isVisible)
        #expect(try isInFront(settings, of: other), "The window brought forward last is in front")

        ActivationHelper.bringForward(other)
        #expect(try isInFront(other, of: settings))
    }

    private func isInFront(_ window: NSWindow, of other: NSWindow) throws -> Bool {
        let order = NSApp.orderedWindows
        return try #require(order.firstIndex(of: window)) < #require(order.firstIndex(of: other))
    }

    @Test func frontWindowIsATitledVisibleOne() {
        let hidden = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        hidden.isReleasedWhenClosed = false
        #expect(ActivationHelper.frontWindow() !== hidden, "A window that was never shown does not count")
        let pin = PinPanel(size: .regular)
        #expect(!pin.styleMask.contains(.titled) || !pin.canBecomeKey, "Pins never count as the front window")
    }
}
