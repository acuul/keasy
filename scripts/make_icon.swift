import AppKit
import CoreGraphics
import Foundation

// Iconic flat monochrome macOS app icon for keasy (ZERO gradients):
// - Pure black squircle matching T3 Code's silhouette & hairline border
// - Single bold geometric white key angled diagonally at 45°
// - Crisp flat white dot in the top-right corner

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

    // macOS squircle matching T3 Code silhouette (pure flat black, zero gradients)
    let cardRect = CGRect(x: 96, y: 96, width: 832, height: 832)
    let cornerRadius: CGFloat = 190
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft outer app-icon drop shadow (macOS standard silhouette shadow)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: NSColor(white: 0, alpha: 0.40).cgColor)
    cg.addPath(cardPath)
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to pure black squircle
    cg.saveGState()
    cg.addPath(cardPath)
    cg.clip()

    cg.setFillColor(NSColor.black.cgColor)
    cg.fill(cardRect)

    // Single bold geometric key centered in canvas, angled -45° (head upper-left, blade lower-right)
    cg.saveGState()
    cg.translateBy(x: 522, y: 516)
    cg.rotate(by: -CGFloat.pi / 4.0)

    let headRadius: CGFloat = 148
    let holeRadius: CGFloat = 62
    let headCenterX: CGFloat = -168
    let shaftWidth: CGFloat = 80
    let shaftStartX: CGFloat = headCenterX + headRadius - 32
    let shaftEndX: CGFloat = 286

    let keyShape = CGMutablePath()
    // Solid head circle
    keyShape.addEllipse(in: CGRect(
        x: headCenterX - headRadius,
        y: -headRadius,
        width: headRadius * 2,
        height: headRadius * 2
    ))
    // Bold shaft with clean rounded outer-top corner flush with outer tooth
    keyShape.addRoundedRect(
        in: CGRect(x: shaftStartX, y: -shaftWidth / 2, width: shaftEndX - shaftStartX, height: shaftWidth),
        cornerWidth: 22,
        cornerHeight: 22
    )
    // Inner tooth
    let toothW: CGFloat = 68
    let tooth1X: CGFloat = 114
    let tooth1H: CGFloat = 118
    keyShape.addRoundedRect(
        in: CGRect(x: tooth1X, y: -tooth1H, width: toothW, height: tooth1H + shaftWidth / 2 - 2),
        cornerWidth: 22,
        cornerHeight: 22
    )
    // Outer tooth flush with shaftEndX (114+68... 218+68 = 286)
    let tooth2X: CGFloat = shaftEndX - toothW
    let tooth2H: CGFloat = 148
    keyShape.addRoundedRect(
        in: CGRect(x: tooth2X, y: -tooth2H, width: toothW, height: tooth2H + shaftWidth / 2),
        cornerWidth: 22,
        cornerHeight: 22
    )

    // Solid flat white fill (non-zero winding so overlapping shapes fuse seamlessly)
    cg.addPath(keyShape)
    cg.setFillColor(NSColor.white.cgColor)
    cg.fillPath(using: .winding)

    // Clean punched keyhole inside head
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillEllipse(in: CGRect(
        x: headCenterX - holeRadius,
        y: -holeRadius,
        width: holeRadius * 2,
        height: holeRadius * 2
    ))

    cg.restoreGState()

    // Crisp flat pure white dot in top-right corner
    cg.saveGState()
    let dotRect = CGRect(x: 752, y: 752, width: 58, height: 58)
    cg.setFillColor(NSColor.white.cgColor)
    cg.fillEllipse(in: dotRect)
    cg.restoreGState()

    // Hairline glass border around pure black squircle (matching T3 Code)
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
