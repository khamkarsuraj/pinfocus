import Testing
@testable import Pinfocus

struct SettingsTabBarTests {
    @Test func tabsRunFromGeneralToAbout() {
        #expect(SettingsTab.allCases == [.general, .timer, .sounds, .pins, .appearance, .about])
    }

    @Test func paneTitlesAreDistinct() {
        #expect(SettingsTab.allCases.allSatisfy { !$0.title.isEmpty })
        #expect(Set(SettingsTab.allCases.map(\.title)).count == SettingsTab.allCases.count)
    }
}
