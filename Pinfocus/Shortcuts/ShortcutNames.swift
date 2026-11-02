import AppKit
import KeyboardShortcuts

/// Global shortcut identifiers and their defaults (PRD shortcuts table).
/// Defaults use Control+Option so they stay clear of common Command-key app shortcuts.
extension KeyboardShortcuts.Name {
    /// Start / pause (resume) the timer. ⌃⌥P
    static let toggleTimer = Self("toggleTimer", initial: .init(.p, modifiers: [.control, .option]))
    /// Skip to the next phase. ⌃⌥S
    static let skipPhase = Self("skipPhase", initial: .init(.s, modifiers: [.control, .option]))
    /// Show / hide pins. ⌃⌥H
    static let togglePins = Self("togglePins", initial: .init(.h, modifiers: [.control, .option]))
}
