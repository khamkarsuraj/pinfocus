import AppKit
import SwiftUI
import Testing
@testable import Pinfocus

/// Composes the five App Store screenshots (#34) from the real views at 2880×1800 (1440×900 pt at 2×).
///
/// Runs only when `PINFOCUS_SCREENSHOT_DIR` names a directory; like `SurfaceSnapshotTests`, a relative
/// value lands in the sandboxed test host's temporary directory. `Tools/appstore_screenshots.sh` runs it
/// and copies the files out. Each frame is shown in a real window on a Retina display (behind everything
/// else) and captured from the window server, so Liquid Glass and materials render as they do in the app.
/// The PNGs are opaque sRGB, as App Store Connect requires. The scenes live in `AppStoreScreenshotScenes.swift`
/// and the capture in `WindowCapture.swift`, which `SiteScreenshotTests` shares.
@MainActor
struct AppStoreScreenshotTests {
    nonisolated static let directory = ProcessInfo.processInfo.environment["PINFOCUS_SCREENSHOT_DIR"]
    static let canvas = CGSize(width: 1440, height: 900)

    /// One screenshot: its file name, the appearance its window is captured in, and the scene.
    private struct Frame {
        let name: String
        let appearance: NSAppearance.Name
        let view: AnyView

        init(name: String, appearance: NSAppearance.Name, @ViewBuilder view: () -> some View) {
            self.name = name
            self.appearance = appearance
            self.view = AnyView(view())
        }
    }

    private let settings: SettingsStore
    private let engine: TimerEngine
    private let player: SoundPlayer
    private let launchAtLogin: LaunchAtLoginController
    private let onboarding: OnboardingController

    /// A running 30-minute focus with 15:27 left, and the stores the Settings scene needs.
    init() {
        let settings = Self.makeSettings()
        settings.lastSettingsTab = .sounds
        settings.pinsVisible = true
        settings.showOnAllDisplays = true
        settings.tickEnabled = true
        let clock = ManualClock()
        let ticks = ManualTickSource()
        let engine = TimerEngine(configuration: settings.timerConfiguration, clock: clock, tickSource: ticks)
        engine.start()
        clock.advance(by: 14 * 60 + 33)  // 15:27 left of a 30-minute focus
        ticks.tick()  // the pin and popover render at the last tick date

        self.settings = settings
        self.engine = engine
        player = SoundPlayer(engine: engine, settings: settings)
        launchAtLogin = LaunchAtLoginController(settings: settings)
        onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions())
    }

    private static func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.screenshots.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    @Test(.enabled(if: directory != nil)) func renderFiveScreenshots() throws {
        let outputDirectory = URL(fileURLWithPath: try #require(Self.directory), relativeTo: FileManager.default.temporaryDirectory)
        print("Screenshots: \(outputDirectory.path)")
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        for frame in [pinOverFullScreen, chipAndPopover, twoDisplays, settingsSounds, onboardingResult] {
            let url = outputDirectory.appendingPathComponent("\(frame.name).png")
            try WindowCapture.capture(frame.view, canvas: Self.canvas, appearance: frame.appearance, to: url)
        }
    }

    // MARK: - Frames

    private var pinOverFullScreen: Frame {
        Frame(name: "1-pin-over-fullscreen", appearance: .aqua) {
            Screenshot(
                caption: "A timer that stays in view.",
                detail: "It floats over every app, full screen included, and never takes focus."
            ) {
                DisplayFrame(width: 1200, height: 760, zoom: 1.5) {
                    WritingApp()
                        .overlay(alignment: .topTrailing) {
                            PinView(engine: engine, settings: settings).padding(.top, 30).padding(.trailing, 30)
                        }
                }
            }
        }
    }

    private var chipAndPopover: Frame {
        Frame(name: "2-chip-and-popover", appearance: .darkAqua) {
            Screenshot(
                caption: "Or keep it in the menu bar.",
                detail: "Start, pause and skip from the chip. The pins are optional."
            ) {
                DisplayFrame(width: 1200, height: 760, zoom: 1.5) {
                    Wallpaper(palette: .aurora)
                        .overlay(alignment: .top) { MenuBarStrip(engine: engine) }
                        .overlay(alignment: .topTrailing) {
                            PopoverCard { PopoverView(engine: engine, settings: settings) }
                                .padding(.top, 26)
                                .padding(.trailing, 52)
                        }
                }
            }
        }
    }

    private var twoDisplays: Frame {
        Frame(name: "3-two-displays", appearance: .darkAqua) {
            Screenshot(
                caption: "One pin on every display.",
                detail: "Each display keeps its own pin, right where you left it."
            ) {
                HStack(alignment: .bottom, spacing: 40) {
                    DisplayFrame(width: 780, height: 488, zoom: 1.3, cropsBottom: false) {
                        Wallpaper(palette: .aurora)
                            .overlay(alignment: .bottomLeading) { CodeWindow().padding(.leading, 28).padding(.bottom, 28) }
                            .overlay(alignment: .topTrailing) {
                                PinView(engine: engine, settings: settings).padding(18)
                            }
                    }
                    DisplayFrame(width: 500, height: 312, zoom: 1.3, cropsBottom: false) {
                        Wallpaper(palette: .ember)
                            .overlay(alignment: .topTrailing) {
                                PinView(engine: engine, settings: settings, size: .compact).padding(14)
                            }
                    }
                }
                .padding(.bottom, 96)
            }
        }
    }

    private var settingsSounds: Frame {
        Frame(name: "4-settings-sounds", appearance: .darkAqua) {
            Screenshot(
                caption: "Three gentle sounds.",
                detail: "A bell, a chime or a singing bowl, and a soft tick as a phase ends."
            ) {
                CobaltWindowFrame(cornerRadius: 22) {
                    SettingsView()
                        .environmentObject(settings)
                        .environmentObject(engine)
                        .environmentObject(player)
                        .environmentObject(launchAtLogin)
                        .environmentObject(onboarding)
                }
                .scaleEffect(1.08, anchor: .bottom)
                .padding(.bottom, 28)
            }
        }
    }

    private var onboardingResult: Frame {
        Frame(name: "5-onboarding-result", appearance: .darkAqua) {
            Screenshot(
                caption: "See where the hours go.",
                detail: "Three questions at first launch suggest a rhythm to start with."
            ) {
                CobaltWindowFrame(cornerRadius: 16) {
                    OnboardingView(flow: resultFlow(), settings: settings, displayCount: 2)
                }
                .scaleEffect(1.5, anchor: .bottom)
                .padding(.bottom, 28)
            }
        }
    }

    /// An onboarding flow advanced to the phone-time result step with the default answers.
    private func resultFlow() -> OnboardingFlow {
        let flow = OnboardingFlow(settings: Self.makeSettings())
        while flow.step < .result { flow.goForward() }
        return flow
    }
}
