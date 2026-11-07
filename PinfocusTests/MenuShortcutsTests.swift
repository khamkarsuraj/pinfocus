import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct MenuShortcutsTests {
    /// Mirrors what SwiftUI builds on macOS 26: Settings… carries a private action, so only ⌘, or the
    /// title identify it.
    private func sampleMenu() -> NSMenu {
        let main = NSMenu()
        let app = NSMenuItem(title: "Pinfocus", action: nil, keyEquivalent: "")
        app.submenu = NSMenu()
        let settings = NSMenuItem(title: "Settings…", action: NSSelectorFromString("menuAction:"), keyEquivalent: ",")
        settings.keyEquivalentModifierMask = .command
        let quit = NSMenuItem(title: "Quit Pinfocus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.keyEquivalentModifierMask = .command
        app.submenu?.addItem(settings)
        app.submenu?.addItem(quit)
        main.addItem(app)
        return main
    }

    private func items(_ menu: NSMenu) -> [NSMenuItem] {
        menu.items.flatMap { [$0] + ($0.submenu.map(items) ?? []) }
    }

    @Test func stripsEveryKeyEquivalentIncludingSubmenus() {
        let menu = sampleMenu()
        #expect(items(menu).contains { !$0.keyEquivalent.isEmpty })
        MenuShortcuts.removeAll(from: menu)
        #expect(items(menu).allSatisfy { $0.keyEquivalent.isEmpty && $0.keyEquivalentModifierMask.isEmpty })
    }

    @Test func settingsItemIsFoundBeforeAndAfterStripping() {
        let menu = sampleMenu()
        #expect(PinMenu.settingsMenuItem(in: menu)?.keyEquivalent == ",")
        MenuShortcuts.removeAll(from: menu)
        let found = PinMenu.settingsMenuItem(in: menu)
        #expect(found?.title == "Settings…")
        #expect(found?.keyEquivalent.isEmpty == true)
        #expect(found === MenuShortcuts.settingsItem)
    }

    @Test func settingsItemFallsBackToTheSelectorOrTitleAndNeedsAnAction() {
        let bySelector = NSMenu()
        bySelector.addItem(NSMenuItem(title: "Prefs", action: NSSelectorFromString("showPreferencesWindow:"), keyEquivalent: ""))
        #expect(PinMenu.settingsMenuItem(in: bySelector)?.title == "Prefs")

        let byTitle = NSMenu()
        byTitle.addItem(NSMenuItem(title: "Settings…", action: NSSelectorFromString("menuAction:"), keyEquivalent: ""))
        #expect(PinMenu.settingsMenuItem(in: byTitle)?.title == "Settings…")

        let inert = NSMenu()
        inert.addItem(NSMenuItem(title: "Settings…", action: nil, keyEquivalent: ""))
        #expect(PinMenu.settingsMenuItem(in: inert) == nil)
        #expect(PinMenu.settingsMenuItem(in: NSMenu()) == nil)
    }
}
