import AppKit
import SwiftUI
import Testing
@testable import Pinfocus

/// Renders every SwiftUI surface in light and dark to PNG files for the appearance pass (#27).
///
/// Runs only when `PINFOCUS_SNAPSHOT_DIR` names a directory, so the normal suite stays fast. The test host
/// is the sandboxed app, so a relative value lands in its container's temporary directory
/// (`~/Library/Containers/app.pinfocus.mac/Data/tmp/<value>`):
///
///     TEST_RUNNER_PINFOCUS_SNAPSHOT_DIR=snapshots xcodebuild … test -only-testing:PinfocusTests/SurfaceSnapshotTests
///
/// Files are named `<surface>-<light|dark>.png`. Materials and Liquid Glass need a real window behind
/// them, so the glass pin renders on the window background colour with its text in the light-backdrop
/// colour whatever the appearance; judge its material and dark text in the app, and its colours from the
/// `-solid` (Reduce Transparency) variant here.
@MainActor
struct SurfaceSnapshotTests {
    nonisolated static let directory = ProcessInfo.processInfo.environment["PINFOCUS_SNAPSHOT_DIR"]

    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    @Test(.enabled(if: directory != nil)) func renderEverySurfaceInLightAndDark() throws {
        let outputDirectory = URL(fileURLWithPath: try #require(Self.directory), relativeTo: FileManager.default.temporaryDirectory)
        print("Snapshots: \(outputDirectory.path)")
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let settings = makeSettings()
        let engine = TimerEngine(tickSource: ManualTickSource())
        let player = SoundPlayer(engine: engine, settings: settings)
        let launchAtLogin = LaunchAtLoginController(settings: settings)
        let onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions())
        var count = 0

        func snap<V: View>(_ name: String, _ view: V) throws {
            for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let url = outputDirectory.appendingPathComponent("\(name)-\(suffix).png")
                try Self.render(view, appearance: appearance, to: url)
                count += 1
            }
        }

        // Pins: idle, running, paused, in all three sizes.
        try snap("pin-regular-idle", PinView(engine: engine, settings: settings, size: .regular))
        try snap("pin-compact-idle", PinView(engine: engine, settings: settings, size: .compact))
        try snap("pin-mini-idle", PinView(engine: engine, settings: settings, size: .mini))
        engine.start()
        try snap("pin-regular-running", PinView(engine: engine, settings: settings, size: .regular))
        engine.pause()
        try snap("pin-regular-paused", PinView(engine: engine, settings: settings, size: .regular))
        try snap("pin-compact-paused", PinView(engine: engine, settings: settings, size: .compact))
        try snap("pin-mini-paused", PinView(engine: engine, settings: settings, size: .mini))
        engine.reset()
        // Reduce Transparency: the solid surface. Also the one pin render whose text colours can be judged
        // here, since Liquid Glass tints its content from the backdrop and there is none offscreen.
        engine.start()
        try snap("pin-regular-running-solid", PinView(engine: engine, settings: settings, size: .regular, solidSurface: true))
        engine.reset()

        // Popover, idle and running.
        try snap("popover-idle", PopoverView(engine: engine, settings: settings))
        engine.start()
        try snap("popover-running", PopoverView(engine: engine, settings: settings))
        engine.reset()

        // Pointer countdown (#75): before a break, before the long break, as a break ends, and solid.
        let accent = Color(nsColor: settings.accentColor)
        let countdowns: [(String, PointerCountdown?)] = [
            ("break", PointerCountdown(remaining: 3, upcoming: .shortBreak)),
            ("long-break", PointerCountdown(remaining: 5, upcoming: .longBreak)),
            ("break-ends", PointerCountdown(remaining: 1, upcoming: .focus)),
            ("break-10", PointerCountdown(remaining: 10, upcoming: .shortBreak, length: .ten)),
        ]
        for (name, countdown) in countdowns {
            let countdown = try #require(countdown)
            try snap("pointer-countdown-\(name)", PointerCountdownView(countdown: countdown, accent: accent).padding(12))
        }
        let solid = try #require(PointerCountdown(remaining: 3, upcoming: .shortBreak))
        try snap("pointer-countdown-break-solid", PointerCountdownView(countdown: solid, accent: accent, solidSurface: true).padding(12))

        // Onboarding, all five steps, on a two-display Mac.
        let flow = OnboardingFlow(settings: makeSettings())
        for step in OnboardingStep.allCases {
            try snap("onboarding-\(step.rawValue + 1)-\(step)", OnboardingView(flow: flow, settings: settings, displayCount: 2))
            flow.goForward()
        }

        // Every Settings pane at the width it gets beside the sidebar. The sidebar itself is a glass list
        // that does not draw offscreen; `AppStoreScreenshotTests` shows its rows.
        for tab in SettingsTab.allCases {
            let view = SettingsPane(tab: tab)
                .frame(width: SettingsView.size.width - SettingsView.sidebarWidth)
                .environmentObject(settings).environmentObject(engine).environmentObject(player)
                .environmentObject(launchAtLogin).environmentObject(onboarding)
                .environmentObject(SoftwareUpdates.appStore { _ in })
            try snap("settings-\(tab.rawValue)", view)
        }

        #expect(count == 2 * (8 + 2 + 5 + 5 + 6))
    }

    /// Draws `view` at its fitting size on the window background in the given appearance and writes a PNG.
    private static func render<V: View>(_ view: V, appearance: NSAppearance.Name, to url: URL) throws {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        host.appearance = NSAppearance(named: appearance)
        let size = host.fittingSize
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: appearance)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
        window.contentView = nil
    }
}
