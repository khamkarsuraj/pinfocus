import AppKit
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
        #expect(titles(menu) == ["Start focus", "Skip", "-", "Settings…", "Quit Pinfocus"])
        #expect(menu.items.first { $0.title == "Settings…" }?.keyEquivalent == ",")
        #expect(menu.items.first { $0.title == "Quit Pinfocus" }?.keyEquivalent == "q")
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

        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Settings…"))
        #expect(settingsOpened == 1)
    }
}
