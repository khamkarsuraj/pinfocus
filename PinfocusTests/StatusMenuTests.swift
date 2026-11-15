import AppKit
import PinfocusCore
import Testing
@testable import Pinfocus

@MainActor
struct StatusMenuTests {
    private func titles(_ menu: NSMenu) -> [String] {
        menu.items.map { $0.isSeparatorItem ? "-" : $0.title }
    }

    @Test func itemsAreTheMinimalFallback() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let menu = StatusMenu(engine: engine).makeMenu()
        #expect(titles(menu) == ["Start focus", "Skip", "Restart", "-", "Settings…", "Quit Pinfocus"])
        #expect(menu.items.allSatisfy { $0.keyEquivalent.isEmpty })
    }

    @Test func directBuildAddsCheckForUpdatesAboveSettings() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        var checks = 0
        // Kept alive: menu items hold their target weakly.
        let statusMenu = StatusMenu(engine: engine, checkForUpdates: { checks += 1 })
        let menu = statusMenu.makeMenu()
        #expect(titles(menu) == ["Start focus", "Skip", "Restart", "-", "Check for Updates…", "Settings…", "Quit Pinfocus"])
        #expect(menu.items.allSatisfy { $0.keyEquivalent.isEmpty })

        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Check for Updates…"))
        #expect(checks == 1)
    }

    @Test func firstItemReflectsTheTimerState() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let statusMenu = StatusMenu(engine: engine)
        #expect(titles(statusMenu.makeMenu()).first == "Start focus")
        engine.start()
        #expect(titles(statusMenu.makeMenu()).first == "Pause")
        engine.pause()
        #expect(titles(statusMenu.makeMenu()).first == "Resume")
        engine.skip()
        #expect(engine.phase == .shortBreak)
        #expect(titles(statusMenu.makeMenu()).first == "Start break")
    }

    @Test func actionsDriveTheEngineAndOpenSettings() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        var settingsOpened = 0
        let statusMenu = StatusMenu(engine: engine, openSettings: { settingsOpened += 1 })

        var menu = statusMenu.makeMenu()
        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Start focus"))
        #expect(engine.state == .running)

        menu = statusMenu.makeMenu()
        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Pause"))
        #expect(engine.state == .paused)

        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Skip"))
        #expect(engine.phase == .shortBreak)
        #expect(engine.state == .idle)

        menu = statusMenu.makeMenu()
        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Start break"))
        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Restart"))
        #expect(engine.phase == .shortBreak)
        #expect(engine.state == .running)
        #expect(engine.remaining(at: engine.tickDate) == 5 * 60)

        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Settings…"))
        #expect(settingsOpened == 1)
    }
}
