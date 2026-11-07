import AppKit
import Combine

/// Pinfocus has no keyboard shortcuts: not in the popover, not in the fallback menu and not in the
/// main menu either. SwiftUI builds the main menu with the standard key equivalents (⌘Q, ⌘, and so on),
/// installs it after `applicationDidFinishLaunching` and rebuilds parts of it on activation, so this
/// strips the key equivalents now, whenever the main menu is replaced and whenever an item is added or
/// changed.
@MainActor
enum MenuShortcuts {
    private static var cancellables = Set<AnyCancellable>()
    private static var mainMenuObservation: NSKeyValueObservation?

    /// The main menu's Settings… item, remembered when its ⌘, is stripped: SwiftUI gives it a private
    /// action (`menuAction:` on macOS 26), so the key equivalent was the one reliable way to find it.
    private(set) static weak var settingsItem: NSMenuItem?

    /// Removes the main menu's key equivalents and keeps them removed.
    static func keepMainMenuBare() {
        removeAll(from: NSApp.mainMenu)
        mainMenuObservation = NSApp.observe(\.mainMenu) { _, _ in
            // KVO fires on the setter's thread, and AppKit sets the main menu on the main thread.
            MainActor.assumeIsolated { removeAll(from: NSApp.mainMenu) }
        }
        // Items SwiftUI adds or edits in place.
        for name in [NSMenu.didAddItemNotification, NSMenu.didChangeItemNotification] {
            NotificationCenter.default.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { note in
                    guard let menu = note.object as? NSMenu,
                          let index = note.userInfo?["NSMenuItemIndex"] as? Int, menu.items.indices.contains(index)
                    else { return }
                    strip(menu.items[index])
                }
                .store(in: &cancellables)
        }
        // AppKit fills the Window menu (Close All, tiling) without those notifications: on activation,
        // when a window becomes key and just before a menu opens.
        for name in [NSApplication.didBecomeActiveNotification, NSWindow.didBecomeKeyNotification] {
            NotificationCenter.default.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { _ in removeAll(from: NSApp.mainMenu) }
                .store(in: &cancellables)
        }
        NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            .receive(on: DispatchQueue.main)
            .sink { note in removeAll(from: note.object as? NSMenu) }
            .store(in: &cancellables)
    }

    /// Clears the key equivalent of every item in `menu` and its submenus.
    static func removeAll(from menu: NSMenu?) {
        guard let menu else { return }
        for item in menu.items {
            strip(item)
            removeAll(from: item.submenu)
        }
    }

    private static func strip(_ item: NSMenuItem) {
        if item.keyEquivalent == ",", item.keyEquivalentModifierMask == .command, item.action != nil {
            settingsItem = item
        }
        // Only write when needed: each write posts `didChangeItemNotification`, which lands back here.
        if !item.keyEquivalent.isEmpty { item.keyEquivalent = "" }
        if !item.keyEquivalentModifierMask.isEmpty { item.keyEquivalentModifierMask = [] }
    }
}
