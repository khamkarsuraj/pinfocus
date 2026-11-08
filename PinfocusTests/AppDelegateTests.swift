import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct AppDelegateTests {
    @Test func dockIconClickOpensSettingsWhenNoWindowIsUp() {
        let delegate = AppDelegate()
        var opened = 0
        delegate.frontWindow = { nil }
        delegate.openSettings = { opened += 1 }

        // The pins make AppKit report visible windows, so the flag is ignored either way.
        #expect(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true) == false)
        #expect(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false) == false)
        #expect(opened == 2)
    }

    @Test func dockIconClickBringsForwardTheWindowThatIsUp() {
        let delegate = AppDelegate()
        var opened = 0
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        delegate.frontWindow = { window }
        delegate.openSettings = { opened += 1 }

        #expect(!window.isVisible)
        #expect(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true) == false)
        #expect(opened == 0)
        #expect(window.isVisible, "The window that is up is brought forward instead")
    }

    @Test func theAppDelegateAnswersTheDockClick() {
        let reopen = #selector(NSApplicationDelegate.applicationShouldHandleReopen(_:hasVisibleWindows:))
        #expect(AppDelegate().responds(to: reopen))
        // SwiftUI's own delegate forwards to the adaptor delegate when it responds.
        #expect(NSApp.delegate?.responds(to: reopen) == true)
    }
}
