import AppKit
import PinfocusCore
import Testing
@testable import Pinfocus

@MainActor
struct ChipImageTests {
    @Test func contentFollowsTheEngineState() {
        #expect(ChipContent.make(phase: .focus, state: .idle, remaining: 1500) == .idle)
        #expect(ChipContent.make(phase: .shortBreak, state: .idle, remaining: 300) == .idle)
        #expect(ChipContent.make(phase: .focus, state: .running, remaining: 1453) == ChipContent(style: .focus, time: "24:13"))
        #expect(ChipContent.make(phase: .shortBreak, state: .running, remaining: 210) == ChipContent(style: .breakOutlined, time: "03:30"))
        #expect(ChipContent.make(phase: .longBreak, state: .running, remaining: 900) == ChipContent(style: .breakOutlined, time: "15:00"))
        #expect(ChipContent.make(phase: .focus, state: .paused, remaining: 1122) == ChipContent(style: .paused, time: "18:42"))
    }

    @Test func accessibilityValueSpeaksTimeAndPhase() {
        #expect(ChipContent.accessibilityValue(phase: .focus, state: .running, remaining: 1453) == "24 minutes 13 seconds remaining, Focus")
        #expect(ChipContent.accessibilityValue(phase: .shortBreak, state: .running, remaining: 60) == "1 minute remaining, Short break")
        #expect(ChipContent.accessibilityValue(phase: .focus, state: .paused, remaining: 1122) == "18 minutes 42 seconds remaining, paused")
        #expect(ChipContent.accessibilityValue(phase: .focus, state: .idle, remaining: 1500) == "Idle")
    }

    @Test func chipsAreTemplateImagesTwentyPointsTall() {
        for content in [
            ChipContent(style: .focus, time: "24:13"),
            ChipContent(style: .breakOutlined, time: "03:30"),
            ChipContent(style: .paused, time: "18:42"),
        ] {
            let image = ChipImage.make(content)
            #expect(image.isTemplate)
            #expect(image.size.height == ChipImage.height)
            #expect(image.size.width > 30)
        }
    }

    @Test func widthDependsOnlyOnTheDigitCount() {
        #expect(ChipImage.size(for: "24:13") == ChipImage.size(for: "00:00"))
        #expect(ChipImage.size(for: "11:11") == ChipImage.size(for: "88:88"))
        #expect(ChipImage.size(for: "120:00").width > ChipImage.size(for: "25:00").width)
    }

    @Test func idleIsAnIconWithNoDigits() {
        let image = ChipImage.make(.idle)
        #expect(image.isTemplate)
        #expect(image.size.width < ChipImage.size(for: "00:00").width)
    }

    @Test func idleIsTheRingAndDotTemplateFromTheAssetCatalog() {
        let image = ChipImage.make(.idle)
        #expect(image.name() == ChipImage.idleImageName, "The bundled 18 pt template, not the SF Symbol fallback")
        #expect(image.size == NSSize(width: 18, height: 18))
        #expect(image.isTemplate)
    }

    @Test func focusKnocksTheDigitsOutOfTheFill() throws {
        let image = ChipImage.make(ChipContent(style: .focus, time: "88:88"))
        let bitmap = try #require(render(image))
        // A corner inside the fill is opaque ink; the middle of a "8" stroke is knocked out.
        let edge = bitmap.colorAt(x: 3, y: Int(ChipImage.height / 2))
        #expect((edge?.alphaComponent ?? 0) > 0.9)
        let alphas = (0..<bitmap.pixelsWide).compactMap { x in bitmap.colorAt(x: x, y: Int(ChipImage.height / 2))?.alphaComponent }
        #expect(alphas.contains { $0 < 0.1 })
    }

    @Test func outlineLeavesTheCentreClear() throws {
        let image = ChipImage.make(ChipContent(style: .breakOutlined, time: "00:00"))
        let bitmap = try #require(render(image))
        let edge = bitmap.colorAt(x: Int(ChipImage.size(for: "00:00").width / 2), y: 0)
        #expect((edge?.alphaComponent ?? 0) > 0.5)
        let inside = bitmap.colorAt(x: 2, y: Int(ChipImage.height / 2))
        #expect((inside?.alphaComponent ?? 1) < 0.1)
    }

    private func render(_ image: NSImage) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(image.size.width),
            pixelsHigh: Int(image.size.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }
}
