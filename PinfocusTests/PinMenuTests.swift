import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct PinMenuTests {
    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    private func titles(_ menu: NSMenu) -> [String] {
        menu.items.map { $0.isSeparatorItem ? "-" : $0.title }
    }

    private func item(_ menu: NSMenu, _ title: String) -> NSMenuItem? {
        menu.items.first { $0.title == title }
    }

    @Test func itemsFollowTheScreensSpec() {
        let menu = PinMenu(settings: makeSettings()).makeMenu()
        #expect(titles(menu) == ["Mini", "Compact", "Regular", "-", "Opacity"])
        let opacity = item(menu, "Opacity")?.submenu
        #expect(opacity.map(titles) == ["40 %", "60 %", "80 %", "100 %"])
        let allEnabled = menu.items.filter { !$0.isSeparatorItem }.allSatisfy { $0.isEnabled }
        #expect(allEnabled)
    }

    @Test func checkmarksReflectTheCurrentSettings() {
        let settings = makeSettings()
        let pinMenu = PinMenu(settings: settings)

        var menu = pinMenu.makeMenu()
        #expect(item(menu, "Regular")?.state == .on)
        #expect(item(menu, "Compact")?.state == .off)
        #expect(item(menu, "Mini")?.state == .off)
        #expect(item(menu, "Opacity")?.submenu.flatMap { item($0, "100 %") }?.state == .on)

        settings.pinSize = .compact
        settings.pinOpacity = 0.6
        menu = pinMenu.makeMenu()
        #expect(item(menu, "Compact")?.state == .on)
        #expect(item(menu, "Regular")?.state == .off)
        #expect(item(menu, "Opacity")?.submenu.flatMap { item($0, "60 %") }?.state == .on)
        #expect(item(menu, "Opacity")?.submenu.flatMap { item($0, "100 %") }?.state == .off)
    }

    @Test func actionsWriteToTheSettingsStore() throws {
        let settings = makeSettings()
        let pinMenu = PinMenu(settings: settings)
        let menu = pinMenu.makeMenu()

        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Compact"))
        #expect(settings.pinSize == .compact)
        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Mini"))
        #expect(settings.pinSize == .mini)

        let opacity = try #require(item(menu, "Opacity")?.submenu)
        opacity.performActionForItem(at: opacity.indexOfItem(withTitle: "40 %"))
        #expect(settings.pinOpacity == 0.4)
    }

    /// The pin's menu is about the pin alone (#13 as trimmed): showing, hiding and Settings live in the popover.
    @Test func menuNeverTouchesVisibilityDisplaysOrSettings() {
        let settings = makeSettings()
        let menu = PinMenu(settings: settings).makeMenu()
        for index in 0..<menu.numberOfItems where menu.item(at: index)?.action != nil {
            menu.performActionForItem(at: index)
        }
        #expect(settings.pinsVisible)
        #expect(settings.showOnAllDisplays)
        #expect(!titles(menu).contains { $0.hasPrefix("Settings") || $0.hasPrefix("Hide") || $0.hasPrefix("Show") })
    }

    /// Runs in the app host, so the real app menu is there: the action must find a taker and the window
    /// must come up, now or within a turn or two. The limit is generous because other main-actor tests
    /// can hold the main queue for seconds on the CI runner; the loop ends as soon as the window is up.
    @Test func settingsActionFindsATakerAndPutsTheWindowUp() async throws {
        #expect(PinMenu.performSettingsAction())
        let immediately = ActivationHelper.frontWindow() != nil
        let deadline = Date().addingTimeInterval(10)
        while ActivationHelper.frontWindow() == nil, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let window = try #require(ActivationHelper.frontWindow())
        print("Settings window up immediately: \(immediately); title: \(window.title)")
        window.close()
        #expect(PinMenu.settingsRetryDelay > 0)
    }

    @Test func opacityTitlesAreWholePercentages() {
        #expect(PinMenu.opacityTitle(0.4) == "40 %")
        #expect(PinMenu.opacityTitle(1.0) == "100 %")
    }
}
