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
/// The PNGs are opaque sRGB, as App Store Connect requires. The scenes live in `AppStoreScreenshotScenes.swift`.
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
            try Self.capture(frame.view, appearance: frame.appearance, to: url)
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

    // MARK: - Capture

    /// Shows `view` at 1440×900 pt in a borderless window behind everything else on a Retina display, captures
    /// that window alone at 2× and writes an opaque 2880×1800 sRGB PNG.
    private static func capture<V: View>(_ view: V, appearance: NSAppearance.Name, to url: URL) throws {
        let screen = try #require(
            NSScreen.screens.first { $0.backingScaleFactor == 2 && $0.frame.width >= canvas.width && $0.frame.height >= canvas.height },
            "The screenshots need a Retina display of at least 1440×900 pt."
        )
        let origin = CGPoint(x: screen.frame.midX - canvas.width / 2, y: screen.frame.minY)
        let window = NSWindow(contentRect: NSRect(origin: origin, size: canvas), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.isReleasedWhenClosed = false
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.stationary, .ignoresCycle]
        window.contentView = NSHostingView(rootView: view.frame(width: canvas.width, height: canvas.height))
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
        }
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))  // glass and materials settle

        // `CGWindowListCreateImage` is unavailable to Swift; an app may still capture its own window with it,
        // and "including window" alone needs no Screen Recording permission.
        typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let symbol = try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"))
        let createImage = unsafeBitCast(symbol, to: CreateImage.self)
        let includingWindow: UInt32 = 1 << 3
        let boundsIgnoreFramingAndBestResolution: UInt32 = 1 | 8
        let captured = try #require(
            createImage(.null, includingWindow, UInt32(window.windowNumber), boundsIgnoreFramingAndBestResolution)?.takeRetainedValue()
        )
        let width = Int(canvas.width) * 2, height = Int(canvas.height) * 2
        #expect(captured.width == width && captured.height == height)

        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.interpolationQuality = .high
        context.draw(captured, in: CGRect(x: 0, y: 0, width: width, height: height))
        let rep = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
        rep.size = canvas
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
    }
}
