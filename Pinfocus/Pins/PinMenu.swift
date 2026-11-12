import AppKit

/// The pin's right-click menu (Screens › Pin item 4) and the actions behind it.
///
/// The menu is built fresh every time it opens, so checkmarks always reflect the current settings.
/// None of the items activate the app except "Settings…", which needs a normal window in front.
@MainActor
final class PinMenu: NSObject {
    static let opacityChoices: [Double] = [0.4, 0.6, 0.8, 1.0]

    private let settings: SettingsStore

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let allDisplays = item("Show on all displays", #selector(toggleAllDisplays))
        allDisplays.state = settings.showOnAllDisplays ? .on : .off
        menu.addItem(allDisplays)

        menu.addItem(.separator())
        for size in PinSize.allCases {
            let sizeItem = item(size.menuTitle, #selector(selectSize(_:)))
            sizeItem.representedObject = size.rawValue
            sizeItem.state = settings.pinSize == size ? .on : .off
            menu.addItem(sizeItem)
        }

        let opacity = item("Opacity", nil)
        let choices = NSMenu(title: "Opacity")
        for value in Self.opacityChoices {
            let choice = item(Self.opacityTitle(value), #selector(selectOpacity(_:)))
            choice.representedObject = value
            choice.state = abs(settings.pinOpacity - value) < 0.001 ? .on : .off
            choices.addItem(choice)
        }
        opacity.submenu = choices
        menu.addItem(opacity)

        menu.addItem(.separator())
        menu.addItem(item("Hide pins", #selector(hidePins)))
        menu.addItem(item("Settings…", #selector(openSettings)))
        return menu
    }

    static func opacityTitle(_ value: Double) -> String {
        "\(Int((value * 100).rounded())) %"
    }

    private func item(_ title: String, _ action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    // MARK: Actions

    @objc private func toggleAllDisplays() {
        settings.showOnAllDisplays.toggle()
    }

    @objc private func selectSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let size = PinSize(rawValue: raw) else { return }
        settings.pinSize = size
    }

    @objc private func selectOpacity(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? Double else { return }
        settings.pinOpacity = value
    }

    @objc private func hidePins() {
        settings.pinsVisible = false
    }

    @objc private func openSettings() {
        Self.showSettingsWindow()
    }

    /// The one intentional activation: the Settings scene is a normal window and needs the app in front.
    /// `ActivationHelper` remembers the app the user came from and returns to it when Settings closes.
    ///
    /// SwiftUI can take a turn or two to put the window up, and the popover closing meanwhile used to hand
    /// activation back before it did, leaving Settings behind the user's app or not opened at all. So the
    /// helper is told to wait for the window, which is brought above every other app's windows as soon as
    /// it is there (macOS may refuse the activation, see `ActivationHelper.bringForward`), and asked for
    /// once more if it is still missing a moment later.
    static func showSettingsWindow() {
        ActivationHelper.shared.activate()
        ActivationHelper.shared.expectWindow()
        performSettingsAction()
        DispatchQueue.main.async(execute: bringSettingsForward)
        DispatchQueue.main.asyncAfter(deadline: .now() + settingsRetryDelay) {
            if ActivationHelper.frontWindow() == nil {
                performSettingsAction()
                DispatchQueue.main.async(execute: bringSettingsForward)
            } else {
                bringSettingsForward()
            }
        }
    }

    private static func bringSettingsForward() {
        ActivationHelper.frontWindow().map(ActivationHelper.bringForward)
    }

    /// How long the Settings window gets to appear before `showSettingsWindow` asks again.
    static let settingsRetryDelay: TimeInterval = 0.25

    /// Performs the app menu's "Settings…" item, which SwiftUI wires to its `Settings` scene: the one route
    /// that works on every macOS version. Sending the selector directly is the fallback. False when neither
    /// found a taker.
    @discardableResult
    static func performSettingsAction() -> Bool {
        if let item = settingsMenuItem(in: NSApp.mainMenu), let menu = item.menu {
            menu.performActionForItem(at: menu.index(of: item))
            return true
        }
        return settingsSelectorNames.contains { NSApp.sendAction(Selector($0), to: nil, from: nil) }
    }

    /// `showSettingsWindow:` on macOS 14 and later, `showPreferencesWindow:` on macOS 13.
    static let settingsSelectorNames = ["showSettingsWindow:", "showPreferencesWindow:"]

    /// The main menu's Settings… item. `MenuShortcuts` remembers it while stripping its ⌘,; before that,
    /// or in a menu it has not seen, the item is found by its key equivalent, its action or its title.
    static func settingsMenuItem(in menu: NSMenu?) -> NSMenuItem? {
        if let item = MenuShortcuts.settingsItem, menu?.contains(item) == true {
            return item
        }
        return firstItem(in: menu) { item in
            guard let action = item.action else { return false }
            return (item.keyEquivalent == "," && item.keyEquivalentModifierMask == .command)
                || settingsSelectorNames.contains(NSStringFromSelector(action))
                || settingsTitles.contains(item.title)
        }
    }

    /// What AppKit and SwiftUI call the item; the app is not localised.
    private static let settingsTitles = ["Settings…", "Preferences…"]

    private static func firstItem(in menu: NSMenu?, where matches: (NSMenuItem) -> Bool) -> NSMenuItem? {
        guard let menu else { return nil }
        for item in menu.items {
            if matches(item) {
                return item
            }
            if let found = firstItem(in: item.submenu, where: matches) {
                return found
            }
        }
        return nil
    }
}

private extension NSMenu {
    /// True when `item` sits in this menu or in any submenu below it.
    func contains(_ item: NSMenuItem) -> Bool {
        var menu = item.menu
        while let current = menu {
            if current === self { return true }
            menu = current.supermenu
        }
        return false
    }
}

extension PinSize {
    var menuTitle: String {
        switch self {
        case .mini: "Mini"
        case .compact: "Compact"
        case .regular: "Regular"
        }
    }
}
