import AppKit
import Testing
@testable import Pinfocus

/// The pin and the pointer countdown drop their window shadow in the dark appearance, where it reads as
/// a black border around the glass, and keep it in light.
@MainActor
struct LightOnlyShadowTests {
    @Test func panelDropsItsShadowInDarkModeOnly() {
        let panel = PinPanel(size: .regular)
        panel.appearance = NSAppearance(named: .aqua)
        #expect(panel.hasShadow)
        panel.appearance = NSAppearance(named: .darkAqua)
        #expect(!panel.hasShadow)
        panel.appearance = NSAppearance(named: .aqua)
        #expect(panel.hasShadow)

        let countdown = PointerCountdownPanel()
        countdown.appearance = NSAppearance(named: .darkAqua)
        #expect(!countdown.hasShadow)
    }
}
