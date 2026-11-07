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
    static func showSettingsWindow() {
        ActivationHelper.shared.activate()
        // The app menu's "Settings…" item (⌘,) is what SwiftUI wires to its `Settings` scene; performing
        // it is the one route that works on every macOS version. The selector names are the fallback.
        if let item = settingsMenuItem(in: NSApp.mainMenu), let menu = item.menu {
            menu.performActionForItem(at: menu.index(of: item))
            return
        }
        for name in ["showSettingsWindow:", "showPreferencesWindow:"]
        where NSApp.sendAction(Selector(name), to: nil, from: nil) {
            return
        }
    }

    /// The first enabled menu item bound to ⌘, anywhere in `menu`.
    static func settingsMenuItem(in menu: NSMenu?) -> NSMenuItem? {
        guard let menu else { return nil }
        for item in menu.items {
            if item.keyEquivalent == ",", item.keyEquivalentModifierMask == .command, item.action != nil {
                return item
            }
            if let found = settingsMenuItem(in: item.submenu) {
                return found
            }
        }
        return nil
    }
}

extension PinSize {
    var menuTitle: String {
        switch self {
        case .compact: "Compact"
        case .regular: "Regular"
        }
    }
}
