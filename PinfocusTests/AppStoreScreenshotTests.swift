import AppKit
import SwiftUI
import Testing
@testable import Pinfocus

/// Composes the five App Store screenshots (#34) from the real views at 2880×1800 (1440×900 pt at 2×).
///
/// Runs only when `PINFOCUS_SCREENSHOT_DIR` names a directory; like `SurfaceSnapshotTests`, a relative
/// value lands in the sandboxed test host's temporary directory. `Tools/appstore_screenshots.sh` runs it
/// and copies the files out. Materials do not render offscreen, so the pin and popover use their solid
/// surfaces here.
@MainActor
struct AppStoreScreenshotTests {
    nonisolated static let directory = ProcessInfo.processInfo.environment["PINFOCUS_SCREENSHOT_DIR"]
    static let canvas = CGSize(width: 1440, height: 900)

    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.screenshots.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    @Test(.enabled(if: directory != nil)) func renderFiveScreenshots() throws {
        let outputDirectory = URL(fileURLWithPath: try #require(Self.directory), relativeTo: FileManager.default.temporaryDirectory)
        print("Screenshots: \(outputDirectory.path)")
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let settings = makeSettings()
        settings.lastSettingsTab = .sounds
        settings.pinsVisible = true
        settings.showOnAllDisplays = true
        let clock = ManualClock()
        let ticks = ManualTickSource()
        let engine = TimerEngine(configuration: settings.timerConfiguration, clock: clock, tickSource: ticks)
        let player = SoundPlayer(engine: engine, settings: settings)
        let launchAtLogin = LaunchAtLoginController(settings: settings)
        let onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions())
        engine.start()
        clock.advance(by: 14 * 60 + 33)  // 15:27 left of a 30-minute focus
        ticks.tick()  // the pin and popover render at the last tick date

        let frames: [(String, AnyView)] = [
            ("1-pin-over-fullscreen", AnyView(Screenshot(caption: "A timer that stays in view.", wallpaper: .warm) {
                FullScreenEditor()
                    .overlay(alignment: .topTrailing) { pin(engine, settings).padding(.top, 200).padding(.trailing, 56) }
            })),
            ("2-chip-and-popover", AnyView(Screenshot(caption: "Or keep it in the menu bar.", wallpaper: .cool) {
                MenuBarStrip(engine: engine)
                    .overlay(alignment: .topTrailing) {
                        PopoverCard { PopoverView(engine: engine, settings: settings) }
                            .padding(.top, 34)
                            .padding(.trailing, 232)
                    }
            })),
            ("3-two-displays", AnyView(Screenshot(caption: "One pin on every display.", wallpaper: .cool) {
                HStack(alignment: .bottom, spacing: 48) {
                    DisplayFrame(wallpaper: .warm, width: 760) { pin(engine, settings) }
                    DisplayFrame(wallpaper: .dusk, width: 480) { pin(engine, settings, .compact) }
                }
                .padding(.top, 150)
            })),
            ("4-settings-sounds", AnyView(Screenshot(caption: "Three gentle sounds.", wallpaper: .warm) {
                SettingsWindowFrame(selected: .sounds) {
                    SoundsSettingsView()
                        .environmentObject(settings)
                        .environmentObject(engine)
                        .environmentObject(player)
                        .environmentObject(launchAtLogin)
                        .environmentObject(onboarding)
                }
                .padding(.top, 140)
            })),
            ("5-onboarding-result", AnyView(Screenshot(caption: "See where the hours go.", wallpaper: .dusk) {
                WindowFrame(title: nil) {
                    OnboardingView(flow: resultFlow(), settings: settings, displayCount: 2)
                        .frame(width: OnboardingView.size.width, height: OnboardingView.size.height)
                }
                .padding(.top, 150)
            })),
        ]

        for (name, frame) in frames {
            let url = outputDirectory.appendingPathComponent("\(name).png")
            try Self.render(frame, to: url)
        }
    }

    /// The pin on its solid surface with a window shadow.
    private func pin(_ engine: TimerEngine, _ settings: SettingsStore, _ size: PinSize = .regular) -> some View {
        PinView(engine: engine, settings: settings, size: size, solidSurface: true)
            .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
    }

    /// An onboarding flow advanced to the phone-time result step with the default answers.
    private func resultFlow() -> OnboardingFlow {
        let flow = OnboardingFlow(settings: makeSettings())
        while flow.step < .result { flow.goForward() }
        return flow
    }

    /// Draws `view` at 1440×900 pt into a 2880×1800 px PNG in the light appearance.
    private static func render<V: View>(_ view: V, to url: URL) throws {
        let host = NSHostingView(rootView: view.frame(width: canvas.width, height: canvas.height))
        host.appearance = NSAppearance(named: .aqua)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: canvas),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .aqua)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: canvas)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(canvas.width) * 2,
            pixelsHigh: Int(canvas.height) * 2,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        rep.size = canvas
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
        window.contentView = nil
    }
}

// MARK: - Scene pieces

private enum Wallpaper {
    case warm, cool, dusk

    var gradient: LinearGradient {
        let colors: [Color] = switch self {
        case .warm: [Color(red: 0.99, green: 0.76, blue: 0.56), Color(red: 0.93, green: 0.42, blue: 0.36)]
        case .cool: [Color(red: 0.55, green: 0.76, blue: 0.98), Color(red: 0.34, green: 0.40, blue: 0.80)]
        case .dusk: [Color(red: 0.42, green: 0.32, blue: 0.62), Color(red: 0.95, green: 0.55, blue: 0.45)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The 1440×900 canvas: wallpaper, a caption across the top, and the scene below it.
private struct Screenshot<Content: View>: View {
    let caption: String
    let wallpaper: Wallpaper
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack(alignment: .top) {
            wallpaper.gradient
            content()
            Text(caption)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 3)
                .padding(.top, 64)
        }
        .frame(width: AppStoreScreenshotTests.canvas.width, height: AppStoreScreenshotTests.canvas.height)
        .clipped()
    }
}

/// A full-screen writing app: a title and paragraphs of text-like bars, so the pin has something to float over.
private struct FullScreenEditor: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.75)).frame(width: 420, height: 26)
            ForEach(0..<14, id: \.self) { row in
                RoundedRectangle(cornerRadius: 5)
                    .fill(.primary.opacity(row % 5 == 4 ? 0.0 : 0.16))
                    .frame(width: row % 5 == 3 ? 520 : 760, height: 14)
            }
            Spacer()
        }
        .padding(.top, 150)
        .padding(.leading, 180)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .textBackgroundColor))
        .padding(.top, 160)
    }
}

/// The top of a desktop: a translucent menu bar with the chip (as the running status item) on the right.
private struct MenuBarStrip: View {
    @ObservedObject var engine: TimerEngine

    var body: some View {
        let content = ChipContent.make(phase: engine.phase, state: engine.state, remaining: engine.remaining())
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Image(systemName: "apple.logo").font(.system(size: 15))
                Text("Finder").bold()
                Text("File"); Text("Edit"); Text("View"); Text("Go"); Text("Window"); Text("Help")
                Spacer()
                Image(nsImage: ChipImage.make(content)).renderingMode(.template)
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text("Fri 7 Nov  14:32")
            }
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(height: 24)
            .background(.black.opacity(0.28))
            .padding(.top, 150)
            Spacer()
        }
    }
}

/// A popover body with the arrow pointing up at the chip.
private struct PopoverCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: -1) {
            Triangle().fill(Color(nsColor: .windowBackgroundColor)).frame(width: 24, height: 12)
            content()
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .shadow(color: .black.opacity(0.3), radius: 24, y: 10)
        .padding(.top, 150)
    }

    nonisolated private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}

/// A display, 16:10, with its own wallpaper and a pin in the top-right corner.
private struct DisplayFrame<Content: View>: View {
    let wallpaper: Wallpaper
    let width: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(wallpaper.gradient)
            .frame(width: width, height: width * 10 / 16)
            .overlay(alignment: .topTrailing) { content().padding(22) }
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.black.opacity(0.55), lineWidth: 8))
            .shadow(color: .black.opacity(0.35), radius: 30, y: 16)
    }
}

/// A titled macOS window around a view: traffic lights, an optional centred title, window background and
/// shadow.
private struct WindowFrame<Content: View>: View {
    let title: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                TrafficLights()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 14)
                if let title {
                    Text(title).font(.system(size: 13, weight: .semibold))
                }
            }
            .frame(height: 38)
            .background(Color(nsColor: .windowBackgroundColor))
            Divider()
            content()
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .fixedSize()
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 30, y: 16)
        .padding(.top, 150)
    }
}

/// The close, minimise and zoom buttons.
private struct TrafficLights: View {
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Color(red: 1, green: 0.37, blue: 0.34))
            Circle().fill(Color(red: 1, green: 0.74, blue: 0.18))
            Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25))
        }
        .frame(height: 12)
    }
}

/// The Settings window as macOS 26 draws it: the floating sidebar with the traffic lights on it, the
/// toolbar's back and forward arrows and the pane title, and the pane below. The sidebar rows are the real
/// ones (`SettingsSection.sidebar`, `SettingsIcon`); the glass is drawn as a light panel, since materials
/// do not render offscreen.
private struct SettingsWindowFrame<Content: View>: View {
    let selected: SettingsTab
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: SettingsView.sidebarWidth)
                .frame(maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 1)
                )
                .padding(8)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    HStack(spacing: 18) {
                        Image(systemName: "chevron.left")
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Capsule().fill(Color(nsColor: .controlBackgroundColor)))
                    .overlay(Capsule().strokeBorder(.black.opacity(0.08)))
                    Text(selected.title).font(.system(size: 15, weight: .semibold))
                }
                .frame(height: 52)
                .padding(.leading, 8)
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: SettingsView.size.width, height: SettingsView.size.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 30, y: 16)
        .padding(.top, 150)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            TrafficLights()
                .padding(.leading, 10)
                .frame(height: 38)
            ForEach(SettingsSection.sidebar) { section in
                if let title = section.title {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.top, 12)
                        .padding(.bottom, 2)
                }
                ForEach(section.tabs, id: \.self) { tab in
                    HStack(spacing: 8) {
                        SettingsIcon(tab: tab)
                        Text(tab.title).font(.system(size: 13))
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .background(
                        tab == selected ? Color.primary.opacity(0.1) : .clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
    }
}
