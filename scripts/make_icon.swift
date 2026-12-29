import AppKit
import CoreGraphics
import Foundation

// Generates a crisp 1024x1024 macOS squircle app icon for keasy,
// plus builds Resources/AppIcon.icns via iconutil.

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

    cg.clear(CGRect(x: 0, y: 0, width: s, height: s))
    cg.scaleBy(x: s / size, y: s / size)

    // macOS standard icon inset (~100px padding on 1024 canvas for clean Dock grid shadow)
    let cardRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cornerRadius: CGFloat = 185

    // Subtle soft drop shadow beneath card
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -20), blur: 36, color: NSColor(white: 0, alpha: 0.42).cgColor)
    let shadowPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    cg.addPath(shadowPath)
    cg.setFillColor(NSColor(red: 0.08, green: 0.085, blue: 0.10, alpha: 1.0).cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to squircle rounded rect
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    cg.saveGState()
    cg.addPath(cardPath)
    cg.clip()

    // Rich dark obsidian-graphite vertical gradient
    let bgColors = [
        NSColor(red: 0.16, green: 0.165, blue: 0.19, alpha: 1.0).cgColor,
        NSColor(red: 0.075, green: 0.078, blue: 0.095, alpha: 1.0).cgColor
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // Subtle ambient warm glow centered behind the key
    let glowColors = [
        NSColor(red: 1.0, green: 0.62, blue: 0.14, alpha: 0.24).cgColor,
        NSColor(red: 1.0, green: 0.56, blue: 0.08, alpha: 0.0).cgColor
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0.0, 1.0])!
    cg.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: 495, y: 520),
        startRadius: 20,
        endCenter: CGPoint(x: 495, y: 520),
        endRadius: 360,
        options: []
    )

    // Subtle crisp inner top edge sheen
    let sheenRect = CGRect(x: 100, y: 560, width: 824, height: 364)
    let sheenColors = [
        NSColor(white: 1.0, alpha: 0.075).cgColor,
        NSColor(white: 1.0, alpha: 0.0).cgColor
    ] as CFArray
    let sheenGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sheenColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(sheenGrad, start: CGPoint(x: 512, y: sheenRect.maxY), end: CGPoint(x: 512, y: sheenRect.minY), options: [])

    // Draw crisp geometric horizontal key glyph matching keasy's menu bar icon
    let keyPath = CGMutablePath()
    let lineW: CGFloat = 54

    // Ring (key head)
    let ringCenter = CGPoint(x: 356, y: 512)
    let ringRadius: CGFloat = 108
    keyPath.addEllipse(in: CGRect(
        x: ringCenter.x - ringRadius,
        y: ringCenter.y - ringRadius,
        width: ringRadius * 2,
        height: ringRadius * 2
    ))

    // Shaft
    let shaftStartX = ringCenter.x + ringRadius
    let shaftEndX: CGFloat = 768
    let shaftY: CGFloat = 512
    keyPath.move(to: CGPoint(x: shaftStartX, y: shaftY))
    keyPath.addLine(to: CGPoint(x: shaftEndX, y: shaftY))

    // Tooth 1 (inner, slightly shorter)
    keyPath.move(to: CGPoint(x: 640, y: shaftY))
    keyPath.addLine(to: CGPoint(x: 640, y: shaftY - 102))

    // Tooth 2 (outer, slightly longer)
    keyPath.move(to: CGPoint(x: 752, y: shaftY))
    keyPath.addLine(to: CGPoint(x: 752, y: shaftY - 122))

    // Convert stroke to filled outline so we can gradient-fill it with warm amber-gold
    let strokedKey = keyPath.copy(
        strokingWithWidth: lineW,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 4
    )

    // Soft key drop shadow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: NSColor(red: 1.0, green: 0.55, blue: 0.05, alpha: 0.28).cgColor)
    cg.addPath(strokedKey)
    cg.setFillColor(NSColor(red: 1.0, green: 0.68, blue: 0.2, alpha: 1.0).cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Gradient fill across the key glyph (luminous gold -> rich amber)
    cg.saveGState()
    cg.addPath(strokedKey)
    cg.clip()
    let keyColors = [
        NSColor(red: 1.0, green: 0.88, blue: 0.56, alpha: 1.0).cgColor,
        NSColor(red: 1.0, green: 0.66, blue: 0.18, alpha: 1.0).cgColor,
        NSColor(red: 0.96, green: 0.50, blue: 0.08, alpha: 1.0).cgColor
    ] as CFArray
    let keyGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: keyColors, locations: [0.0, 0.5, 1.0])!
    cg.drawLinearGradient(
        keyGrad,
        start: CGPoint(x: 240, y: 660),
        end: CGPoint(x: 780, y: 370),
        options: []
    )
    cg.restoreGState()

    // Crisp tiny status dot hint inside top-right corner (signature keasy accent)
    cg.saveGState()
    let dotRect = CGRect(x: 750, y: 742, width: 62, height: 62)
    cg.setShadow(offset: .zero, blur: 18, color: NSColor(red: 1.0, green: 0.62, blue: 0.1, alpha: 0.65).cgColor)
    cg.setFillColor(NSColor(red: 1.0, green: 0.62, blue: 0.10, alpha: 1.0).cgColor)
    cg.fillEllipse(in: dotRect)
    cg.restoreGState()

    // Hairline glass border around squircle
    cg.addPath(cardPath)
    cg.setStrokeColor(NSColor(white: 1.0, alpha: 0.14).cgColor)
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
