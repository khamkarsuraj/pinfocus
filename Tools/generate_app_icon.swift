#!/usr/bin/env swift
// Draws the Pinfocus app icon (a pin with a progress ring) and the idle menu bar template icon from
// scratch, so neither has a binary source file: this script is the source (#29, #81).
//
//     swift Tools/generate_app_icon.swift Pinfocus/Resources
//
// Writes into that folder:
//
// - AppIcon.icon, an Icon Composer document: icon.json plus one SVG per layer (the dot, the ring and the
//   ring's faint track). macOS 26 renders it in the Default, Dark, Clear and Tinted looks and switches
//   with the system appearance on its own. For macOS 13 to 15, Xcode flattens the Default look into
//   AppIcon.icns and the asset catalog, so no separate PNG icon set is kept.
// - Assets.xcassets/MenuBarIdle.imageset/idle.png and idle@2x.png (18 pt, alpha only, used as a template
//   image so it takes the menu bar's label colour).
//
// The mark is a white ring, three quarters full from 12 o'clock with round caps, over a faint full track,
// and a white dot in the centre: the pin head. Default puts it on a blue gradient (the system accent
// family). Dark makes the background near-black and the mark blue, the way Apple's own white-on-colour
// icons go dark. Clear and Tinted are derived by the system from the layers. The same mark, in black on a
// clear background, is the menu bar idle icon.
//
// Check every look after a change with Icon Composer's renderer (renditions: Default, Dark, TintedLight,
// TintedDark, ClearLight, ClearDark):
//
//     "$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" \
//         Pinfocus/Resources/AppIcon.icon --export-image --output-file dark.png \
//         --platform macOS --rendition Dark --width 512 --height 512 --scale 1

import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: generate_app_icon.swift <Resources folder>\n".utf8))
    exit(64)
}
let resources = URL(fileURLWithPath: arguments[1])
let appIcon = resources.appendingPathComponent("AppIcon.icon")
let appIconAssets = appIcon.appendingPathComponent("Assets")
let menuBarSet = resources.appendingPathComponent("Assets.xcassets/MenuBarIdle.imageset")
try FileManager.default.createDirectory(at: appIconAssets, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: menuBarSet, withIntermediateDirectories: true)

// MARK: - App icon layers

/// Icon Composer lays the layers on a 1024 pt canvas that the system masks to the icon shape and insets
/// on the macOS grid itself. The mark keeps the proportions of the #29 icon, which drew it inside an
/// 824 pt rounded square, so every measure is scaled by 1024 / 824.
let grid = 1024.0 / 824.0
let centre = 512.0
let ringRadius = 286 * grid // to the stroke's centre line
let ringWidth = 74 * grid
let dotRadius = 98 * grid
let outer = ringRadius + ringWidth / 2
let inner = ringRadius - ringWidth / 2
let cap = ringWidth / 2

/// Coordinates for SVG path data (y grows downwards).
func n(_ value: Double) -> String { String(format: "%.2f", value) }

/// A white shape on the 1024 canvas. Icon Composer recolours it per appearance.
func layerSVG(_ shape: String) -> String {
    """
    <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
      \(shape)
    </svg>

    """
}

// The ring and track are closed, filled outlines rather than open strokes: the renderer that flattens
// the icon for older macOS draws a hairline across an open arc's ends.

/// The full circle between `outer` and `inner`.
let track = layerSVG("""
<path fill="#FFFFFF" fill-rule="evenodd" d="M \(n(centre - outer)) \(n(centre)) \
A \(n(outer)) \(n(outer)) 0 1 0 \(n(centre + outer)) \(n(centre)) \
A \(n(outer)) \(n(outer)) 0 1 0 \(n(centre - outer)) \(n(centre)) Z \
M \(n(centre - inner)) \(n(centre)) \
A \(n(inner)) \(n(inner)) 0 1 0 \(n(centre + inner)) \(n(centre)) \
A \(n(inner)) \(n(inner)) 0 1 0 \(n(centre - inner)) \(n(centre)) Z"/>
""")

/// Three quarters, clockwise from 12 o'clock to 9 o'clock, with round caps: the outer edge, the cap at
/// 9 o'clock, the inner edge back, then the cap at 12 o'clock.
let ring = layerSVG("""
<path fill="#FFFFFF" d="M \(n(centre)) \(n(centre - outer)) \
A \(n(outer)) \(n(outer)) 0 1 1 \(n(centre - outer)) \(n(centre)) \
A \(n(cap)) \(n(cap)) 0 0 1 \(n(centre - inner)) \(n(centre)) \
A \(n(inner)) \(n(inner)) 0 1 0 \(n(centre)) \(n(centre - inner)) \
A \(n(cap)) \(n(cap)) 0 0 1 \(n(centre)) \(n(centre - outer)) Z"/>
""")

/// The pin head.
let dot = layerSVG("""
<circle fill="#FFFFFF" cx="\(n(centre))" cy="\(n(centre))" r="\(n(dotRadius))"/>
""")

for (name, svg) in [("track.svg", track), ("ring.svg", ring), ("dot.svg", dot)] {
    try Data(svg.utf8).write(to: appIconAssets.appendingPathComponent(name))
}

// MARK: - App icon document

/// An Icon Composer colour: sRGB components with five decimals.
func srgb(_ red: Double, _ green: Double, _ blue: Double) -> String {
    "srgb:" + [red, green, blue, 1].map { String(format: "%.5f", $0) }.joined(separator: ",")
}

/// Lighter at the top, deeper at the bottom, the way system icons are lit.
func topToBottom(_ top: String, _ bottom: String) -> [String: Any] {
    ["linear-gradient": [top, bottom], "orientation": ["start": ["x": 0.5, "y": 0], "stop": ["x": 0.5, "y": 1]]]
}

let darkMark = ["appearance": "dark", "value": ["solid": srgb(0.2, 0.55, 1)]] as [String: Any]

/// Fractions are written as decimals so icon.json reads 0.28, not 0.28000000000000003.
func fraction(_ text: String) -> Decimal { Decimal(string: text)! }

/// A layer drawn as its SVG in white, except in Dark, where it turns blue.
func layer(_ name: String, opacity: Decimal? = nil) -> [String: Any] {
    var layer: [String: Any] = ["name": name, "image-name": "\(name).svg", "glass": true, "fill-specializations": [darkMark]]
    layer["opacity"] = opacity
    return layer
}

let document: [String: Any] = [
    "fill-specializations": [
        ["value": topToBottom(srgb(0.36, 0.65, 1), srgb(0, 0.42, 0.92))],
        ["appearance": "dark", "value": topToBottom(srgb(0.2, 0.2, 0.22), srgb(0.07, 0.07, 0.08))],
    ],
    // The first layer is drawn on top. A low translucency keeps the white mark solid, as in the #29 icon.
    "groups": [[
        "layers": [layer("dot"), layer("ring"), layer("track", opacity: fraction("0.28"))],
        "shadow": ["kind": "neutral", "opacity": fraction("0.5")],
        "translucency": ["enabled": true, "value": fraction("0.2")],
    ]],
    "supported-platforms": ["squares": ["macOS"]],
]
try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys])
    .write(to: appIcon.appendingPathComponent("icon.json"))

// MARK: - Menu bar idle image set

/// The ring and the dot in `ink`. `ringRadius` is to the stroke's centre line.
func drawMark(in context: CGContext, center: CGPoint, ringRadius: CGFloat, ringWidth: CGFloat, dotRadius: CGFloat, ink: NSColor) {
    let inkColor = ink.cgColor
    // Track: the full circle, faint.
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

print("Wrote AppIcon.icon (3 layers) and 2 menu bar files into \(resources.path)")
