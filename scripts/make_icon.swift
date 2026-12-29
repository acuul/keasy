import AppKit
import CoreGraphics
import Foundation

// Flat high-contrast macOS app icon for keasy (ZERO gradients) with personality:
// - Pure black squircle with subtle dot-matrix grid
// - Bold flat white diagonal key with crisp flat yellow-orange (#FCC224) offset layer
// - Crisp flat pure white dot in the top-right corner

let size: CGFloat = 1024
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconsetDir = root.appendingPathComponent("build/AppIcon.iconset")
let icnsURL = root.appendingPathComponent("Resources/AppIcon.icns")
let previewURL = root.appendingPathComponent("build/icon_preview.png")

func buildKeyPath(headCenterX: CGFloat = -162) -> (CGMutablePath, CGFloat, CGFloat) {
    let headRadius: CGFloat = 144
    let holeRadius: CGFloat = 58
    let shaftWidth: CGFloat = 78
    let shaftStartX: CGFloat = headCenterX + headRadius - 30
    let shaftEndX: CGFloat = 282

    let keyShape = CGMutablePath()
    keyShape.addEllipse(in: CGRect(
        x: headCenterX - headRadius,
        y: -headRadius,
        width: headRadius * 2,
        height: headRadius * 2
    ))
    keyShape.addRoundedRect(
        in: CGRect(x: shaftStartX, y: -shaftWidth / 2, width: shaftEndX - shaftStartX, height: shaftWidth),
        cornerWidth: 20,
        cornerHeight: 20
    )

    let toothW: CGFloat = 66
    let tooth1X: CGFloat = 112
    let tooth1H: CGFloat = 118
    keyShape.addRoundedRect(
        in: CGRect(x: tooth1X, y: -tooth1H, width: toothW, height: tooth1H + shaftWidth / 2 - 2),
        cornerWidth: 20,
        cornerHeight: 20
    )

    let tooth2X: CGFloat = shaftEndX - toothW
    let tooth2H: CGFloat = 148
    keyShape.addRoundedRect(
        in: CGRect(x: tooth2X, y: -tooth2H, width: toothW, height: tooth2H + shaftWidth / 2),
        cornerWidth: 20,
        cornerHeight: 20
    )

    return (keyShape, headCenterX, holeRadius)
}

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

    let cardRect = CGRect(x: 96, y: 96, width: 832, height: 832)
    let cornerRadius: CGFloat = 190
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // macOS standard outer silhouette drop shadow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: NSColor(white: 0, alpha: 0.42).cgColor)
    cg.addPath(cardPath)
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to pure black squircle (ZERO gradients)
    cg.saveGState()
    cg.addPath(cardPath)
    cg.clip()

    cg.setFillColor(NSColor.black.cgColor)
    cg.fill(cardRect)

    // Subtle flat developer dot-matrix grid for texture & personality
    cg.setFillColor(NSColor(white: 1.0, alpha: 0.085).cgColor)
    let spacing: CGFloat = 64
    let dotSize: CGFloat = 7
    var y: CGFloat = cardRect.minY + 48
    while y < cardRect.maxY - 24 {
        var x: CGFloat = cardRect.minX + 48
        while x < cardRect.maxX - 24 {
            cg.fillEllipse(in: CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize))
            x += spacing
        }
        y += spacing
    }

    // Crisp warm yellow-orange accent matching keasy's in-app CTA (#FCC224)
    let accent = NSColor(red: 0.99, green: 0.76, blue: 0.14, alpha: 1.0).cgColor

    let (keyShape, headCenterX, holeRadius) = buildKeyPath()

    // 1. Flat yellow-orange offset print shadow behind the key (zero gradient, instant flavour!)
    cg.saveGState()
    cg.translateBy(x: 526 - 24, y: 526 - 24)
    cg.rotate(by: -CGFloat.pi / 4.0)
    cg.addPath(keyShape)
    cg.setFillColor(accent)
    cg.fillPath(using: .winding)
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillEllipse(in: CGRect(
        x: headCenterX - holeRadius,
        y: -holeRadius,
        width: holeRadius * 2,
        height: holeRadius * 2
    ))
    cg.restoreGState()

    // 2. Thin black separation cut so the white key pops razor-clean over the accent layer
    cg.saveGState()
    cg.translateBy(x: 526, y: 526)
    cg.rotate(by: -CGFloat.pi / 4.0)
    cg.addPath(keyShape)
    cg.setStrokeColor(NSColor.black.cgColor)
    cg.setLineWidth(14)
    cg.setLineJoin(.round)
    cg.strokePath()

    // 3. Primary bold flat pure white key
    cg.addPath(keyShape)
    cg.setFillColor(NSColor.white.cgColor)
    cg.fillPath(using: .winding)

    // Crisp black keyhole
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillEllipse(in: CGRect(
        x: headCenterX - holeRadius,
        y: -holeRadius,
        width: holeRadius * 2,
        height: holeRadius * 2
    ))
    cg.restoreGState()

    // Crisp flat pure white dot in top-right corner
    cg.setFillColor(NSColor.white.cgColor)
    cg.fillEllipse(in: CGRect(x: 748, y: 748, width: 58, height: 58))

    // Hairline subtle border matching T3 Code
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
