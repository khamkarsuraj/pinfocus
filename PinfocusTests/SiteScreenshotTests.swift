import AppKit
import SwiftUI
import Testing
@testable import Pinfocus

/// Composes the website's 22 screens from the real views, for the device mockups on the site.
///
/// Runs only when `PINFOCUS_SITE_SCREENSHOT_DIR` names a directory; like `AppStoreScreenshotTests`, a
/// relative value lands in the sandboxed test host's temporary directory. `Tools/site_screenshots.sh` runs
/// it, converts the PNGs to WebP and puts those in `site/assets/screens/`. Each scene is what a display
/// shows, with no caption, bezel or shadow outside it: the website draws the MacBook and iMac around it.
/// MacBook scenes (hero, Settings, the second display, the component tiles) are 1440×900 pt and iMac scenes
/// (popover, desk, the onboarding steps, the chip tile) 1440×810 pt, all captured
/// at 2× from a real window as the App Store screenshots are (`WindowCapture`). The scenes live in
/// `SiteScreenshotScenes.swift` and `AppStoreScreenshotScenes.swift`.
@MainActor
struct SiteScreenshotTests {
    nonisolated static let directory = ProcessInfo.processInfo.environment["PINFOCUS_SITE_SCREENSHOT_DIR"]
    static let macBook = CGSize(width: 1440, height: 900)
    static let iMac = CGSize(width: 1440, height: 810)

    /// One screen: its file name, the appearance its window is captured in, and the scene.
    private struct Frame {
        let name: String
        let appearance: NSAppearance.Name
        let view: AnyView

        init(name: String, appearance: NSAppearance.Name = .darkAqua, @ViewBuilder view: () -> some View) {
            self.name = name
            self.appearance = appearance
            self.view = AnyView(view())
        }
    }

    private let settings: SettingsStore
    private let engine: TimerEngine
    private let pausedEngine: TimerEngine
    private let player: SoundPlayer
    private let launchAtLogin: LaunchAtLoginController
    private let onboarding: OnboardingController
    private let updates: SoftwareUpdates

    /// A running 30-minute focus with 15:27 left, a second engine paused there, and the stores Settings needs.
    init() {
        let settings = Self.makeSettings()
        settings.pinsVisible = true
        settings.showOnAllDisplays = true
        settings.tickEnabled = true
        self.settings = settings
        engine = Self.makeEngine(configuration: settings.timerConfiguration)
        pausedEngine = Self.makeEngine(configuration: settings.timerConfiguration)
        pausedEngine.pause()
        player = SoundPlayer(engine: engine, settings: settings)
        launchAtLogin = LaunchAtLoginController(settings: settings)
        onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions())
        updates = SoftwareUpdates(
            channel: .direct,
            checksAutomatically: true,
            lastChecked: { Date().addingTimeInterval(-3 * 3600) },
            check: {}
        )
    }

    private static func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.site-screenshots.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    /// An engine 14:33 into a 30-minute focus, so the pin, chip and popover all show 15:27.
    private static func makeEngine(configuration: TimerConfiguration) -> TimerEngine {
        let clock = ManualClock()
        let ticks = ManualTickSource()
        let engine = TimerEngine(configuration: configuration, clock: clock, tickSource: ticks)
        engine.start()
        clock.advance(by: 14 * 60 + 33)
        ticks.tick()  // the pin and popover render at the last tick date
        return engine
    }

    @Test(.enabled(if: directory != nil)) func renderEveryScreen() throws {
        let outputDirectory = URL(fileURLWithPath: try #require(Self.directory), relativeTo: FileManager.default.temporaryDirectory)
        print("Site screenshots: \(outputDirectory.path)")
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        var count = 0
        func capture(_ frame: Frame, canvas: CGSize) throws {
            let url = outputDirectory.appendingPathComponent("\(frame.name).png")
            try WindowCapture.capture(frame.view, canvas: canvas, appearance: frame.appearance, to: url)
            count += 1
        }

        try capture(heroPinFullScreen, canvas: Self.macBook)
        for tab in SettingsTab.allCases {
            settings.lastSettingsTab = tab
            try capture(settingsPane(tab), canvas: Self.macBook)
        }
        try capture(displaySecond, canvas: Self.macBook)
        try capture(chipPopover, canvas: Self.iMac)
        try capture(deskCode, canvas: Self.iMac)
        let flow = OnboardingFlow(settings: Self.makeSettings())
        for step in OnboardingStep.allCases {
            try capture(onboardingStep(step, flow: flow), canvas: Self.iMac)
            flow.goForward()
        }
        for frame in tiles {
            try capture(frame, canvas: Self.macBook)
        }
        try capture(chipTile, canvas: Self.iMac)
        #expect(count == 22)
    }

    // MARK: - MacBook scenes

    /// The light full-screen writing app with the Regular pin top-right. No menu bar: a notched MacBook shows
    /// a black band of its height across the top of a full-screen app instead, with the notch in it.
    private var heroPinFullScreen: Frame {
        Frame(name: "hero-pin-fullscreen", appearance: .aqua) {
            Desktop(canvas: Self.macBook, zoom: 1.5) { _ in
                VStack(spacing: 0) {
                    Color.black.frame(height: MenuBarStrip.height)
                    WritingApp()
                        .overlay(alignment: .topTrailing) {
                            PinView(engine: engine, settings: settings).padding(.top, 30).padding(.trailing, 30)
                        }
                }
            }
        }
    }

    /// The Settings window on `tab`, centred below the menu bar.
    private func settingsPane(_ tab: SettingsTab) -> Frame {
        Frame(name: "settings-\(tab.rawValue)") {
            Desktop(canvas: Self.macBook, zoom: 1, engine: engine) { _ in
                CobaltWindowFrame(cornerRadius: 22) {
                    SettingsView()
                        .environmentObject(settings)
                        .environmentObject(engine)
                        .environmentObject(player)
                        .environmentObject(launchAtLogin)
                        .environmentObject(onboarding)
                        .environmentObject(updates)
                }
                .scaleEffect(1.15)
                .offset(y: MenuBarStrip.height / 2)
            }
        }
    }

    /// The second display of the two-display section: the Compact pin over the ember desktop.
    private var displaySecond: Frame {
        Frame(name: "display-second") {
            Desktop(canvas: Self.macBook, zoom: 1.5, palette: .ember, engine: engine) { _ in
                PinView(engine: engine, settings: settings, size: .compact)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, MenuBarStrip.height + 14)
                    .padding(.trailing, 14)
            }
        }
    }

    // MARK: - iMac scenes

    /// The popover open under the chip, its arrow on the chip and its body kept inside the display.
    private var chipPopover: Frame {
        Frame(name: "chip-popover") {
            Desktop(canvas: Self.iMac, zoom: 1.5, engine: engine) { layout in
                PopoverUnderChip(layout: layout) { PopoverView(engine: engine, settings: settings) }
            }
        }
    }

    /// The onboarding window on `step`, centred below the menu bar; ×1.4 keeps its shadow inside the 16:9 canvas.
    private func onboardingStep(_ step: OnboardingStep, flow: OnboardingFlow) -> Frame {
        Frame(name: "onboarding-\(step.rawValue + 1)") {
            Desktop(canvas: Self.iMac, zoom: 1, engine: engine) { _ in
                CobaltWindowFrame(cornerRadius: 16) {
                    OnboardingView(flow: flow, settings: settings, displayCount: 2)
                }
                .scaleEffect(1.4)
                .offset(y: MenuBarStrip.height / 2)
            }
        }
    }

    /// The code window bottom-left with the Regular pin top-right.
    private var deskCode: Frame {
        Frame(name: "desk-code") {
            Desktop(canvas: Self.iMac, zoom: 1.5, engine: engine) { _ in
                CodeWindow()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 28)
                    .padding(.bottom, 28)
                PinView(engine: engine, settings: settings)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, MenuBarStrip.height + 18)
                    .padding(.trailing, 18)
            }
        }
    }

    // MARK: - Component tiles

    /// The tiles' magnification: the Regular pin spans a third of the display, and every pin tile shares it
    /// so the three sizes still compare.
    private static let tileZoom: CGFloat = 2

    /// The pins in their three sizes, light and dark, paused, and the pointer countdown, each centred on a
    /// MacBook desktop under the menu bar.
    private var tiles: [Frame] {
        let accent = Color(nsColor: settings.accentColor)
        return [
            Frame(name: "tile-pin-regular-light", appearance: .aqua) {
                tile(palette: .daylight) { PinView(engine: engine, settings: settings) }
            },
            Frame(name: "tile-pin-regular-dark") {
                tile { PinView(engine: engine, settings: settings) }
            },
            Frame(name: "tile-pin-compact") {
                tile { PinView(engine: engine, settings: settings, size: .compact) }
            },
            Frame(name: "tile-pin-mini") {
                tile { PinView(engine: engine, settings: settings, size: .mini) }
            },
            Frame(name: "tile-pin-paused") {
                tile { PinView(engine: pausedEngine, settings: settings) }
            },
            Frame(name: "tile-pointer-countdown") {
                tile(zoom: 2.6) {  // the bubble is 30 pt tall: closer in, as far as the whole menu bar still fits
                    if let countdown = PointerCountdown(remaining: 3, upcoming: .shortBreak) {
                        PointerScene(countdown: countdown, accent: accent)
                    }
                }
            },
        ]
    }

    /// A MacBook desktop with `component` centred in the space under the menu bar.
    private func tile(
        palette: Wallpaper.Palette = .aurora,
        zoom: CGFloat = tileZoom,
        @ViewBuilder component: @escaping () -> some View
    ) -> some View {
        Desktop(canvas: Self.macBook, zoom: zoom, palette: palette, engine: engine) { _ in
            component().offset(y: MenuBarStrip.height / 2)
        }
    }

    /// The chip tile: an empty iMac desktop magnified so the chip reads large at the right end of the menu bar.
    /// At ×3 the display is 480 pt wide, too narrow for the Finder menus beside the status items, so they are left out.
    private var chipTile: Frame {
        Frame(name: "tile-chip") {
            Desktop(canvas: Self.iMac, zoom: 3, engine: engine, showsMenus: false) { _ in EmptyView() }
        }
    }
}
