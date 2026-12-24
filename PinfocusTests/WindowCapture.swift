import AppKit
import SwiftUI
import Testing

/// Captures a SwiftUI scene from a real window, so Liquid Glass and materials render as they do in the app.
/// `AppStoreScreenshotTests` and `SiteScreenshotTests` share it.
@MainActor
enum WindowCapture {
    /// Shows `view` at `canvas` points in a borderless window behind everything else on a Retina display,
    /// captures that window alone at 2× and writes an opaque sRGB PNG of twice `canvas` in pixels.
    static func capture<V: View>(_ view: V, canvas: CGSize, appearance: NSAppearance.Name, to url: URL) throws {
        let screen = try #require(
            NSScreen.screens.first { $0.backingScaleFactor == 2 && $0.frame.width >= canvas.width && $0.frame.height >= canvas.height },
            "The screenshots need a Retina display of at least \(Int(canvas.width))×\(Int(canvas.height)) pt."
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
