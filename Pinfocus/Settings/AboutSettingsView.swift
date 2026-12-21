import SwiftUI

/// Software updates, onboarding again, and the version in the headline: the app's housekeeping (#94).
struct AboutSettingsView: View {
    @EnvironmentObject private var onboarding: OnboardingController
    @EnvironmentObject private var updates: SoftwareUpdates

    var body: some View {
        CobaltPane(title: "Pinfocus \(Self.version)", subtitle: "No analytics. Everything stays on this Mac.") {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 76, height: 76)
                .shadow(color: Color(cobaltHex: 0x04083C).opacity(0.5), radius: 20, y: 16)
                .modifier(CobaltFloat())
                .accessibilityHidden(true)
        } rows: {
            // One row in both builds. The App Store build opens the App Store; the direct build checks
            // through Sparkle and can turn its daily background check off.
            CobaltRow(symbol: "arrow.down.to.line", title: "Software updates", subtitle: updatesSubtitle) {
                Button("Check for Updates", action: updates.check)
                    .buttonStyle(CobaltPillButtonStyle())
                    .accessibilityHint(
                        updates.channel == .appStore
                            ? "Opens the Updates page in the App Store"
                            : "Checks the Pinfocus website for a newer version"
                    )
            }
            if updates.channel == .direct {
                CobaltToggleRow(
                    symbol: "clock.arrow.circlepath",
                    title: "Check automatically",
                    subtitle: "Once a day, in the background. You choose whether to install.",
                    isOn: $updates.checksAutomatically,
                    hint: "Turns the daily update check off or on"
                )
            }
            CobaltRow(symbol: "flag", title: "Onboarding", subtitle: "Redo the phone-time questions and suggested lengths.") {
                Button("Run again", action: onboarding.present)
                    .buttonStyle(CobaltPillButtonStyle())
                    .accessibilityHint("Opens the onboarding window with your previous answers")
            }
        }
        .onAppear(perform: updates.refresh)
    }

    private var updatesSubtitle: String {
        switch updates.channel {
        case .appStore:
            "Delivered by the Mac App Store."
        case .direct:
            if let date = updates.lastChecked {
                "Last checked \(date.formatted(.relative(presentation: .named)))."
            } else {
                "Not checked yet."
            }
        }
    }

    static let version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
}
