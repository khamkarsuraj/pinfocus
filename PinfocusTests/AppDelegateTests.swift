import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct AppDelegateTests {
    @Test func dockIconClickOpensSettingsWhenNoWindowIsUp() {
        let delegate = AppDelegate()
        var opened = 0
        delegate.openSettings = { opened += 1 }

        // The pins make AppKit report visible windows, so the flag is ignored either way.
        #expect(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true) == false)
        #expect(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false) == false)
        #expect(opened == 2)
    }

    @Test func theAppDelegateAnswersTheDockClick() {
        let reopen = #selector(NSApplicationDelegate.applicationShouldHandleReopen(_:hasVisibleWindows:))
        #expect(AppDelegate().responds(to: reopen))
        // SwiftUI's own delegate forwards to the adaptor delegate when it responds.
        #expect(NSApp.delegate?.responds(to: reopen) == true)
    }
}
