import AppKit
import Testing
@testable import Pinfocus

struct SettingsSidebarTests {
    @Test func everyPaneAppearsOnceInTheSidebar() {
        let listed = SettingsSection.sidebar.flatMap(\.tabs)
        #expect(listed.count == SettingsTab.allCases.count)
        #expect(Set(listed) == Set(SettingsTab.allCases))
        #expect(listed.first == .general, "General comes first, as in System Settings")
        #expect(listed.last == .about, "About comes last")
        #expect(Set(SettingsSection.sidebar.map(\.id)).count == SettingsSection.sidebar.count, "Section ids are unique")
    }

    @Test(arguments: SettingsTab.allCases) func everyPaneHasATitleAndARealSymbol(tab: SettingsTab) {
        #expect(!tab.title.isEmpty)
        #expect(NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil) != nil, "\(tab.symbol) exists")
    }

    @Test func syncHasItsOwnDevicesGroupBeforeApp() {
        let titles = SettingsSection.sidebar.map(\.title)
        #expect(titles == [nil, "Focus", "On screen", "Devices", "App"])
        #expect(SettingsSection.sidebar[3].tabs == [.sync])
    }

    @Test func paneTitlesAreDistinct() {
        #expect(Set(SettingsTab.allCases.map(\.title)).count == SettingsTab.allCases.count)
    }

    @Test func backAndForwardRetraceTheVisitedPanes() {
        var history = SettingsHistory()
        #expect(!history.canGoBack && !history.canGoForward)
        #expect(history.goBack(from: .general) == nil)

        history.visit(.timer, from: .general)
        history.visit(.sounds, from: .timer)
        #expect(history.goBack(from: .sounds) == .timer)
        #expect(history.goBack(from: .timer) == .general)
        #expect(!history.canGoBack)
        #expect(history.goForward(from: .general) == .timer)
        #expect(history.goForward(from: .timer) == .sounds)
        #expect(!history.canGoForward)
    }

    @Test func goingSomewhereNewClearsForward() {
        var history = SettingsHistory()
        history.visit(.pins, from: .general)
        _ = history.goBack(from: .pins)
        #expect(history.canGoForward)
        history.visit(.appearance, from: .general)
        #expect(!history.canGoForward)
        #expect(history.back == [.general])
    }

    @Test func choosingTheCurrentPaneIsNotAMove() {
        var history = SettingsHistory()
        history.visit(.general, from: .general)
        #expect(history == SettingsHistory())
    }
}
