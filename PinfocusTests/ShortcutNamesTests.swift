import AppKit
import KeyboardShortcuts
import Testing
@testable import Pinfocus

struct ShortcutNamesTests {
    @Test func defaultsMatchThePRDTable() {
        #expect(KeyboardShortcuts.Name.toggleTimer.initialShortcut == .init(.p, modifiers: [.control, .option]))
        #expect(KeyboardShortcuts.Name.skipPhase.initialShortcut == .init(.s, modifiers: [.control, .option]))
        #expect(KeyboardShortcuts.Name.togglePins.initialShortcut == .init(.h, modifiers: [.control, .option]))
    }

    @Test func namesAreDistinct() {
        let names: Set<String> = [
            KeyboardShortcuts.Name.toggleTimer.rawValue,
            KeyboardShortcuts.Name.skipPhase.rawValue,
            KeyboardShortcuts.Name.togglePins.rawValue,
        ]
        #expect(names.count == 3)
    }
}
