#!/usr/bin/env swift
// Draws the Pinfocus app icon (a pin with a progress ring) and the idle menu bar template icon from
// scratch with Core Graphics, so the icon has no binary source file: this script is the source (#29).
//
//     swift Tools/generate_app_icon.swift Pinfocus/Resources/Assets.xcassets
//
// Writes AppIcon.appiconset/icon_<size>.png for every macOS slot (16 to 512 pt at 1x and 2x; the 512@2x
// file is the 1024 master) and MenuBarIdle.imageset/idle.png and idle@2x.png (18 pt, alpha only, used
// as a template image so it takes the menu bar's label colour).
//
// The app icon follows the macOS 11+ grid: an 824 pt rounded square on a 1024 canvas with a soft drop
// shadow. A blue gradient (the system accent family) carries a white ring, three quarters full from
// 12 o'clock with round caps, and a white dot in the centre: the pin head. The same mark, in black on a
// clear background, is the menu bar idle icon.

import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: generate_app_icon.swift <Assets.xcassets>\n".utf8))
    exit(64)
}
let assets = URL(fileURLWithPath: arguments[1])
let appIconSet = assets.appendingPathComponent("AppIcon.appiconset")
let menuBarSet = assets.appendingPathComponent("MenuBarIdle.imageset")
try FileManager.default.createDirectory(at: appIconSet, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: menuBarSet, withIntermediateDirectories: true)

// MARK: - Drawing

/// Draws the icon into a `pixels`×`pixels` context; everything is laid out on a 1024-unit canvas.
func drawAppIcon(pixels: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    context.setAllowsAntialiasing(true)
    context.interpolationQuality = .high

    // The rounded square (macOS grid: 824 of 1024, 22.37 % corner radius) with a soft shadow.
    let square = CGRect(x: 100, y: 100, width: 824, height: 824)
    let radius: CGFloat = 824 * 0.2237
    let squircle = CGPath(roundedRect: square, cornerWidth: radius, cornerHeight: radius, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3))
    context.addPath(squircle)
    context.setFillColor(CGColor(srgbRed: 0.1, green: 0.5, blue: 0.95, alpha: 1))
    context.fillPath()
    context.restoreGState()

    // Gradient: lighter at the top, deeper at the bottom, the way system icons are lit.
    context.saveGState()
    context.addPath(squircle)
    context.clip()
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(srgbRed: 0.36, green: 0.65, blue: 1.0, alpha: 1),
            CGColor(srgbRed: 0.0, green: 0.42, blue: 0.92, alpha: 1),
        ] as CFArray,
        locations: [0, 1]
    )!
    context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    context.restoreGState()

    drawMark(in: context, center: CGPoint(x: 512, y: 512), ringRadius: 286, ringWidth: 74, dotRadius: 98, ink: .white)
    return context.makeImage()!
}

/// The ring and the dot. `ringRadius` is to the stroke's centre line.
func drawMark(in context: CGContext, center: CGPoint, ringRadius: CGFloat, ringWidth: CGFloat, dotRadius: CGFloat, ink: NSColor) {
    let inkColor = ink.cgColor
    // Track: the full circle at a quarter opacity.
    context.setStrokeColor(inkColor.copy(alpha: 0.28)!)
    context.setLineWidth(ringWidth)
    context.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()
    // Progress: three quarters, from 12 o'clock going clockwise, round caps.
    context.setStrokeColor(inkColor)
    context.setLineCap(.round)
    context.addArc(center: center, radius: ringRadius, startAngle: .pi / 2, endAngle: -.pi, clockwise: true)
    context.strokePath()
    // The pin head.
    context.setFillColor(inkColor)
    context.fillEllipse(in: CGRect(x: center.x - dotRadius, y: center.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2))
}

/// The idle menu bar icon: the mark alone, black on clear, 18 pt.
func drawMenuBarIdle(scale: Int) -> CGImage {
    let pixels = 18 * scale
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    context.setAllowsAntialiasing(true)
    drawMark(in: context, center: CGPoint(x: 9, y: 9), ringRadius: 6.25, ringWidth: 1.6, dotRadius: 2.1, ink: .black)
    return context.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

// MARK: - App icon set

var appIconImages: [[String: String]] = []
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
        try writePNG(drawAppIcon(pixels: size * scale), to: appIconSet.appendingPathComponent(name))
        appIconImages.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(size)x\(size)"])
    }
}
let appIconContents: [String: Any] = ["images": appIconImages, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: appIconContents, options: [.prettyPrinted, .sortedKeys])
    .write(to: appIconSet.appendingPathComponent("Contents.json"))

// MARK: - Menu bar idle image set

for scale in [1, 2] {
    let name = scale == 1 ? "idle.png" : "idle@2x.png"
    try writePNG(drawMenuBarIdle(scale: scale), to: menuBarSet.appendingPathComponent(name))
}
let menuBarContents: [String: Any] = [
    "images": [
        ["filename": "idle.png", "idiom": "universal", "scale": "1x"],
        ["filename": "idle@2x.png", "idiom": "universal", "scale": "2x"],
        ["idiom": "universal", "scale": "3x"],
    ],
    "info": ["author": "xcode", "version": 1],
    "properties": ["template-rendering-intent": "template"],
]
try JSONSerialization.data(withJSONObject: menuBarContents, options: [.prettyPrinted, .sortedKeys])
    .write(to: menuBarSet.appendingPathComponent("Contents.json"))

print("Wrote \(appIconImages.count) app icon files and 2 menu bar files into \(assets.path)")
