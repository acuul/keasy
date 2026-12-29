import AppKit
import CoreGraphics
import Foundation

// Sculptural monochrome macOS app icon for keasy:
// - Deep obsidian squircle with hairline glass rim & subtle center halo
// - Bold geometric lowercase/uppercase `k` split into three crisp planes
//   with opposing pearl-white -> obsidian gradients and negative-space tension

let size: CGFloat = 1024
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconsetDir = root.appendingPathComponent("build/AppIcon.iconset")
let icnsURL = root.appendingPathComponent("Resources/AppIcon.icns")
let previewURL = root.appendingPathComponent("build/icon_preview.png")

func renderIcon(pixelSize: Int) -> NSBitmapImageRep {
    let s = CGFloat(pixelSize)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    let rgb = CGColorSpaceCreateDeviceRGB()

    cg.clear(CGRect(x: 0, y: 0, width: s, height: s))
    cg.scaleBy(x: s / size, y: s / size)

    let cardRect = CGRect(x: 96, y: 96, width: 832, height: 832)
    let cornerRadius: CGFloat = 190
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // macOS standard outer silhouette drop shadow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 34, color: NSColor(white: 0, alpha: 0.45).cgColor)
    cg.addPath(cardPath)
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to obsidian squircle
    cg.saveGState()
    cg.addPath(cardPath)
    cg.clip()

    // Deep obsidian vertical gradient
    let bgGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 0.065, alpha: 1.0).cgColor,
            NSColor(white: 0.008, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    cg.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: cardRect.maxY), end: CGPoint(x: 512, y: cardRect.minY), options: [])

    // Subtle soft ambient monochrome halo behind center mark (no center pinhole!)
    let haloGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 1.0, alpha: 0.12).cgColor,
            NSColor(white: 1.0, alpha: 0.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    cg.drawRadialGradient(
        haloGrad,
        startCenter: CGPoint(x: 512, y: 512),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 512),
        endRadius: 360,
        options: [.drawsBeforeStartLocation]
    )

    // Architectural geometric `k` composed of 3 razor-sharp planes with opposing B&W gradients
    // Center bounding span roughly x: [298 .. 738], y: [256 .. 768]

    // 1. Left vertical stem (tall bold slab, crisp white top -> dark graphite bottom)
    let stemRect = CGRect(x: 300, y: 258, width: 122, height: 508)
    let stemPath = CGPath(roundedRect: stemRect, cornerWidth: 16, cornerHeight: 16, transform: nil)
    cg.saveGState()
    cg.addPath(stemPath)
    cg.clip()
    let stemGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 1.0, alpha: 1.0).cgColor,
            NSColor(white: 0.78, alpha: 1.0).cgColor,
            NSColor(white: 0.16, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 0.45, 1.0]
    )!
    cg.drawLinearGradient(
        stemGrad,
        start: CGPoint(x: stemRect.midX, y: stemRect.maxY),
        end: CGPoint(x: stemRect.midX, y: stemRect.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    cg.restoreGState()

    // 2. Upper diagonal arm (clean sliced parallelogram separated by a crisp ~30px gap from stem)
    let arm = CGMutablePath()
    arm.move(to: CGPoint(x: 454, y: 492))      // inner-bottom corner (offset from stem!)
    arm.addLine(to: CGPoint(x: 610, y: 766))   // top-left edge
    arm.addLine(to: CGPoint(x: 742, y: 766))   // top-right edge
    arm.addLine(to: CGPoint(x: 566, y: 492))   // outer-bottom edge (creates sharp diagonal notch)
    arm.closeSubpath()

    cg.saveGState()
    cg.addPath(arm)
    cg.clip()
    let armGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 1.0, alpha: 1.0).cgColor,
            NSColor(white: 0.68, alpha: 1.0).cgColor,
            NSColor(white: 0.14, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 0.50, 1.0]
    )!
    cg.drawLinearGradient(
        armGrad,
        start: CGPoint(x: 730, y: 766),
        end: CGPoint(x: 454, y: 492),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    cg.restoreGState()

    // 3. Lower diagonal leg (opposing bright bottom-right -> deep obsidian top-left!)
    let leg = CGMutablePath()
    leg.move(to: CGPoint(x: 472, y: 458))      // inner-top corner (clean horizontal cut gap below arm!)
    leg.addLine(to: CGPoint(x: 586, y: 458))   // outer-top corner
    leg.addLine(to: CGPoint(x: 744, y: 258))   // bottom-right corner
    leg.addLine(to: CGPoint(x: 608, y: 258))   // bottom-left corner
    leg.closeSubpath()

    cg.saveGState()
    cg.addPath(leg)
    cg.clip()
    let legGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 1.0, alpha: 1.0).cgColor,
            NSColor(white: 0.72, alpha: 1.0).cgColor,
            NSColor(white: 0.12, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 0.45, 1.0]
    )!
    cg.drawLinearGradient(
        legGrad,
        start: CGPoint(x: 720, y: 258),
        end: CGPoint(x: 472, y: 458),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    cg.restoreGState()

    // Crisp hairline glass border around squircle (matches T3 Code / Linear)
    cg.addPath(cardPath)
    cg.setStrokeColor(NSColor(white: 1.0, alpha: 0.16).cgColor)
    cg.setLineWidth(3.0)
    cg.strokePath()

    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let fm = FileManager.default
try? fm.removeItem(at: iconsetDir)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
try fm.createDirectory(at: icnsURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    let rep = renderIcon(pixelSize: px)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: iconsetDir.appendingPathComponent(name))
    if px == 1024 {
        try data.write(to: previewURL)
    }
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("iconutil failed\n", stderr)
    exit(1)
}
print("Generated: \(icnsURL.path)")
