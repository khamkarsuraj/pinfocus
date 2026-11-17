import ManagedSettings
import ManagedSettingsUI
import PinfocusCore
import UIKit

/// The panel iOS shows over the open app once a reminder is due (#117): the phase and time left, the Mac
/// it runs on, and "Not now". Every app is shielded by category, so the category variants are the ones
/// iOS calls; the others answer the same way in case a build ever shields by token. A shield found out of
/// date (the phase ended without a push) is lifted here, and the panel says the focus is over.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        Self.current()
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        Self.current()
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        Self.current()
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        Self.current()
    }

    static func current(now: Date = Date()) -> ShieldConfiguration {
        guard let state = ShieldStateStore.load(), let snapshot = state.snapshot, FocusShield.shouldShield(state, now: now) else {
            ShieldSystem.setShield(false)
            return panel(
                title: FocusShield.overTitle,
                subtitle: FocusShield.overSubtitle,
                button: FocusShield.continueButton,
                accent: AccentColor.uiColor(nil)
            )
        }
        return panel(
            title: FocusShield.title(for: snapshot, at: now),
            subtitle: FocusShield.subtitle(for: snapshot),
            button: FocusShield.notNow,
            accent: AccentColor.uiColor(snapshot.accentHex)
        )
    }

    /// Frosted glass over the app, the Pinfocus ring in the Mac's colour, and one button in that colour.
    private static func panel(title: String, subtitle: String, button: String, accent: UIColor) -> ShieldConfiguration {
        let symbol = UIImage.SymbolConfiguration(pointSize: 56, weight: .regular)
        let icon = UIImage(systemName: "timer", withConfiguration: symbol)?
            .withTintColor(accent, renderingMode: .alwaysOriginal)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterial,
            backgroundColor: nil,
            icon: icon,
            title: ShieldConfiguration.Label(text: title, color: .label),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: .secondaryLabel),
            primaryButtonLabel: ShieldConfiguration.Label(text: button, color: .white),
            primaryButtonBackgroundColor: accent,
            secondaryButtonLabel: nil
        )
    }
}
