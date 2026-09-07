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
/// The PNGs are opaque sRGB, as App Store Connect requires.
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
        settings.tickEnabled = true
        let clock = ManualClock()
        let ticks = ManualTickSource()
        let engine = TimerEngine(configuration: settings.timerConfiguration, clock: clock, tickSource: ticks)
        let player = SoundPlayer(engine: engine, settings: settings)
        let launchAtLogin = LaunchAtLoginController(settings: settings)
        let onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions())
        engine.start()
        clock.advance(by: 14 * 60 + 33)  // 15:27 left of a 30-minute focus
        ticks.tick()  // the pin and popover render at the last tick date

        let frames: [(String, NSAppearance.Name, AnyView)] = [
            ("1-pin-over-fullscreen", .aqua, AnyView(Screenshot(
                caption: "A timer that stays in view.",
                detail: "It floats over every app, full screen included, and never takes focus."
            ) {
                DisplayFrame(width: 1200, height: 760, zoom: 1.5) {
                    WritingApp()
                        .overlay(alignment: .topTrailing) {
                            PinView(engine: engine, settings: settings).padding(.top, 30).padding(.trailing, 30)
                        }
                }
            })),
            ("2-chip-and-popover", .darkAqua, AnyView(Screenshot(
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
            })),
            ("3-two-displays", .darkAqua, AnyView(Screenshot(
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
            })),
            ("4-settings-sounds", .darkAqua, AnyView(Screenshot(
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
            })),
            ("5-onboarding-result", .darkAqua, AnyView(Screenshot(
                caption: "See where the hours go.",
                detail: "Three questions at first launch suggest a rhythm to start with."
            ) {
                CobaltWindowFrame(cornerRadius: 16) {
                    OnboardingView(flow: resultFlow(), settings: settings, displayCount: 2)
                }
                .scaleEffect(1.5, anchor: .bottom)
                .padding(.bottom, 28)
            })),
        ]

        for (name, appearance, frame) in frames {
            let url = outputDirectory.appendingPathComponent("\(name).png")
            try Self.capture(frame, appearance: appearance, to: url)
        }
    }

    /// An onboarding flow advanced to the phone-time result step with the default answers.
    private func resultFlow() -> OnboardingFlow {
        let flow = OnboardingFlow(settings: makeSettings())
        while flow.step < .result { flow.goForward() }
        return flow
    }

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
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.interpolationQuality = .high
        context.draw(captured, in: CGRect(x: 0, y: 0, width: width, height: height))
        let rep = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
        rep.size = canvas
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
    }
}

// MARK: - Scene pieces

/// The 1440×900 canvas: a pale backdrop the cobalt windows stand out on, a caption with one line of
/// detail across the top, and the scene standing on the bottom edge.
private struct Screenshot<Content: View>: View {
    let caption: String
    let detail: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [Color(cobaltHex: 0xF4F8FF), Color(cobaltHex: 0xCFDDFF)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Cobalt.accent.opacity(0.55), Cobalt.accent.opacity(0)],
                center: UnitPoint(x: 0.12, y: 0.95), startRadius: 0, endRadius: 620
            )
            RadialGradient(
                colors: [Cobalt.cobalt.opacity(0.30), Cobalt.cobalt.opacity(0)],
                center: UnitPoint(x: 0.92, y: 0.75), startRadius: 0, endRadius: 560
            )
            content()
            VStack(spacing: 8) {
                Text(caption)
                    .font(Cobalt.headline(50))
                    .foregroundStyle(Cobalt.night)
                Text(detail)
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(Cobalt.night.opacity(0.66))
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 34)
        }
        .frame(width: AppStoreScreenshotTests.canvas.width, height: AppStoreScreenshotTests.canvas.height)
        .clipped()
    }
}

/// A display with a thin dark bezel. `content` is laid out at 1/`zoom` of the display and magnified, so
/// the pin and the popover read at App Store thumbnail size. A cropped display runs off the bottom edge.
private struct DisplayFrame<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    let zoom: CGFloat
    var cropsBottom = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 20, bottomLeadingRadius: cropsBottom ? 0 : 20,
            bottomTrailingRadius: cropsBottom ? 0 : 20, topTrailingRadius: 20, style: .continuous
        )
        content()
            .frame(width: width / zoom, height: height / zoom)
            .scaleEffect(zoom)
            .frame(width: width, height: height)
            .clipShape(shape)
            .padding(.top, 9)
            .padding(.horizontal, 9)
            .padding(.bottom, cropsBottom ? 0 : 9)
            .background(
                Color(cobaltHex: 0x0B0C12),
                in: UnevenRoundedRectangle(
                    topLeadingRadius: 28, bottomLeadingRadius: cropsBottom ? 0 : 28,
                    bottomTrailingRadius: cropsBottom ? 0 : 28, topTrailingRadius: 28, style: .continuous
                )
            )
            .shadow(color: Cobalt.night.opacity(0.35), radius: 36, y: 18)
            .offset(y: cropsBottom ? 60 : 0)
    }
}

/// A desktop picture: soft colour fields for the glass to pick up.
private struct Wallpaper: View {
    enum Palette { case aurora, ember }
    let palette: Palette

    var body: some View {
        GeometryReader { proxy in
            let side = max(proxy.size.width, proxy.size.height)
            ZStack {
                switch palette {
                case .aurora:
                    Color(cobaltHex: 0x0B1026)
                    blob(0x2F5BFF, x: 0.20, y: 0.25, radius: 0.60, side: side)
                    blob(0x9B5CFF, x: 0.85, y: 0.15, radius: 0.50, side: side)
                    blob(0x19C3B1, x: 0.70, y: 0.95, radius: 0.55, side: side)
                    blob(0xFF7A59, x: 0.05, y: 1.00, radius: 0.40, side: side)
                case .ember:
                    Color(cobaltHex: 0x1A0B22)
                    blob(0xFF6B4A, x: 0.15, y: 0.20, radius: 0.60, side: side)
                    blob(0xFFB347, x: 0.90, y: 0.90, radius: 0.55, side: side)
                    blob(0xC0398F, x: 0.80, y: 0.10, radius: 0.50, side: side)
                }
            }
        }
        .clipped()
    }

    private func blob(_ hex: UInt32, x: CGFloat, y: CGFloat, radius: CGFloat, side: CGFloat) -> some View {
        RadialGradient(
            colors: [Color(cobaltHex: hex).opacity(0.9), Color(cobaltHex: hex).opacity(0)],
            center: UnitPoint(x: x, y: y), startRadius: 0, endRadius: side * radius
        )
    }
}

/// A full-screen writing app, light: a document list and a page of text for the pin to float over.
private struct WritingApp: View {
    private static let documents = ["Launch notes", "Reading list", "Interview questions", "Weekly review", "Ideas"]
    private static let paragraphs = [
        "The plan for this week is simple: one thing at a time. Each morning starts with the hardest task, "
            + "while the day is still quiet, and nothing else gets a turn until the timer says so.",
        "Thirty minutes is long enough to get somewhere and short enough to begin without dread. "
            + "When the bell rings, stand up, look out of the window, and let the next step arrive on its own.",
        "Four rounds make a set. After the fourth, take the long break and mean it: walk, eat, call someone. "
            + "The work will still be there, and it will look smaller when you come back.",
    ]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Notes").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 6)
                ForEach(Self.documents, id: \.self) { title in
                    Text(title)
                        .font(.system(size: 13, weight: title == Self.documents[0] ? .semibold : .regular))
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                        .background(
                            title == Self.documents[0] ? Color.black.opacity(0.07) : .clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                }
                Spacer()
            }
            .padding(.top, 44)
            .padding(.horizontal, 12)
            .frame(width: 190)
            .background { Rectangle().fill(Color(cobaltHex: 0xF1F1F4)) }

            VStack(alignment: .leading, spacing: 0) {
                // The note's cover picture: something colourful for the pin's glass to sit over.
                Wallpaper(palette: .aurora).frame(height: 132)
                VStack(alignment: .leading, spacing: 14) {
                    Text("Launch notes").font(.system(size: 30, weight: .bold, design: .serif))
                    Text("Monday").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    ForEach(Self.paragraphs, id: \.self) { paragraph in
                        Text(paragraph).font(.system(size: 15, design: .serif)).lineSpacing(6)
                    }
                }
                .frame(width: 420, alignment: .leading)
                .padding(.top, 30)
                .padding(.leading, 48)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { Rectangle().fill(Color.white) }
        }
        .foregroundStyle(Color(cobaltHex: 0x1D1D1F))
        .environment(\.colorScheme, .light)
    }
}

/// A small dark editor window, so the larger display shows work in progress under its pin.
private struct CodeWindow: View {
    private static let lines: [(String, UInt32)] = [
        ("func nextPhase(after phase: Phase) -> Phase {", 0xC9D1FF),
        ("    switch phase {", 0xC9D1FF),
        ("    case .focus where round == roundsPerSet:", 0x8FE3FF),
        ("        return .longBreak", 0xFFB86B),
        ("    case .focus:", 0x8FE3FF),
        ("        return .shortBreak", 0xFFB86B),
        ("    case .shortBreak, .longBreak:", 0x8FE3FF),
        ("        return .focus", 0xFFB86B),
        ("    }", 0xC9D1FF),
        ("}", 0xC9D1FF),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                TrafficLights().padding(.leading, 12)
                Spacer()
                Text("TimerEngine.swift").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Color.clear.frame(width: 60, height: 1)
            }
            .frame(height: 30)
            .background(Color.white.opacity(0.06))
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Self.lines, id: \.0) { line in
                    Text(line.0)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Color(cobaltHex: line.1))
                }
            }
            .padding(16)
        }
        .frame(width: 380, alignment: .leading)
        .background(Color(cobaltHex: 0x14162B))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
    }
}

/// The top of a desktop: the menu bar with the chip (as the running status item) on the right.
private struct MenuBarStrip: View {
    @ObservedObject var engine: TimerEngine

    var body: some View {
        let content = ChipContent.make(phase: engine.phase, state: engine.state, remaining: engine.remaining())
        HStack(spacing: 18) {
            Image(systemName: "apple.logo").font(.system(size: 14))
            Text("Finder").bold()
            Text("File"); Text("Edit"); Text("View"); Text("Go")
            Spacer()
            Image(nsImage: ChipImage.make(content)).renderingMode(.template)
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("Mon 9:41")
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 26)
        .background(.ultraThinMaterial)
        .environment(\.colorScheme, .dark)
    }
}

/// A popover body with the arrow pointing up at the chip: the popover's night tint over a blur of the desktop.
private struct PopoverCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content()
            .background(Color(nsColor: PopoverView.tint))
            .background(.ultraThinMaterial)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.14)))
            .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
            .environment(\.colorScheme, .dark)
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

/// A Cobalt window, Settings or onboarding: the real view with the traffic lights over its clear title bar.
private struct CobaltWindowFrame<Content: View>: View {
    let cornerRadius: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .overlay(alignment: .topLeading) {
                TrafficLights()
                    .padding(.leading, 14)
                    .frame(height: 38)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.18)))
            .shadow(color: Cobalt.night.opacity(0.45), radius: 36, y: 18)
    }
}
