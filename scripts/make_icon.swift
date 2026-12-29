import AppKit
import CoreGraphics
import Foundation

// Flat monochrome macOS app icon for keasy (ZERO gradients):
// - Pure black squircle matching T3 Code
// - Bold flat white key ring sitting upper-left
// - 3 larger flat white outlined keys fanned down-right (layered with black knockouts)
// - Crisp flat white dot in the top-right corner

let size: CGFloat = 1024
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconsetDir = root.appendingPathComponent("build/AppIcon.iconset")
let icnsURL = root.appendingPathComponent("Resources/AppIcon.icns")
let previewURL = root.appendingPathComponent("build/icon_preview.png")

/// Creates a stroked key path in canvas space pivoting around its head-circle center.
/// Local coordinates: head center at (0, 0), shaft extends straight along +X.
func strokeKey(
    cg: CGContext,
    headCenter: CGPoint,
    angleDegrees: CGFloat,
    headRadius: CGFloat,
    shaftLength: CGFloat,
    tooth1Pos: CGFloat,
    tooth1Len: CGFloat,
    tooth2Pos: CGFloat,
    tooth2Len: CGFloat,
    toothDir: CGFloat,
    lineWidth: CGFloat,
    cutoutWidth: CGFloat
) {
    let rad = angleDegrees * .pi / 180.0
    var xform = CGAffineTransform(translationX: headCenter.x, y: headCenter.y).rotated(by: rad)

    let path = CGMutablePath()
    // Key head ring (hollow circle, matching user's drawing)
    path.addEllipse(in: CGRect(x: -headRadius, y: -headRadius, width: headRadius * 2, height: headRadius * 2))

    // Shaft extending from right edge of key head
    let shaftStartX = headRadius
    let shaftEndX = headRadius + shaftLength
    path.move(to: CGPoint(x: shaftStartX, y: 0))
    path.addLine(to: CGPoint(x: shaftEndX, y: 0))

    // Tooth 1
    let t1x = headRadius + tooth1Pos
    path.move(to: CGPoint(x: t1x, y: 0))
    path.addLine(to: CGPoint(x: t1x, y: toothDir * tooth1Len))

    // Tooth 2 (at tip)
    let t2x = headRadius + tooth2Pos
    path.move(to: CGPoint(x: t2x, y: 0))
    path.addLine(to: CGPoint(x: t2x, y: toothDir * tooth2Len))

    guard let worldPath = path.copy(using: &xform) else { return }

    // Clean black knockout so overlapping keys and ring read sharply
    if cutoutWidth > 0 {
        cg.saveGState()
        cg.addPath(worldPath)
        cg.setStrokeColor(NSColor.black.cgColor)
        cg.setLineWidth(lineWidth + cutoutWidth)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.strokePath()
        cg.restoreGState()
    }

    // Crisp flat white stroke
    cg.saveGState()
    cg.addPath(worldPath)
    cg.setStrokeColor(NSColor.white.cgColor)
    cg.setLineWidth(lineWidth)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    cg.strokePath()
    cg.restoreGState()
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

    // macOS squircle matching T3 Code silhouette (flat pure black, zero gradients)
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

    // Composition directly from user's sketch:
    // Upper-left circular keyring + 3 LARGE keys fanned along bottom-right arc
    let ringCenter = CGPoint(x: 386, y: 614)
    let ringRadius: CGFloat = 154
    let ringLineWidth: CGFloat = 34
    let keyLineWidth: CGFloat = 32

    // Key ring (drawn first, then keys overlay cleanly, then front arc weave optional)
    let ringPath = CGMutablePath()
    ringPath.addEllipse(in: CGRect(
        x: ringCenter.x - ringRadius,
        y: ringCenter.y - ringRadius,
        width: ringRadius * 2,
        height: ringRadius * 2
    ))
    cg.saveGState()
    cg.addPath(ringPath)
    cg.setStrokeColor(NSColor.white.cgColor)
    cg.setLineWidth(ringLineWidth)
    cg.strokePath()
    cg.restoreGState()

    // Key head centers perched right along the bottom-right rim of the keyring
    // Larger keys relative to the ring, matching user's note!
    let ringShiftY: CGFloat = 16
    let bottomKeyCenter = CGPoint(x: 404, y: 422 + ringShiftY)
    let midKeyCenter = CGPoint(x: 512, y: 472 + ringShiftY)
    let topKeyCenter = CGPoint(x: 552, y: 570 + ringShiftY)

    // Draw top-right key first (back), then bottom, then middle on top for balanced overlap
    strokeKey(
        cg: cg,
        headCenter: topKeyCenter,
        angleDegrees: -12,
        headRadius: 68,
        shaftLength: 192,
        tooth1Pos: 118,
        tooth1Len: 60,
        tooth2Pos: 186,
        tooth2Len: 80,
        toothDir: -1,
        lineWidth: keyLineWidth,
        cutoutWidth: 26
    )

    strokeKey(
        cg: cg,
        headCenter: bottomKeyCenter,
        angleDegrees: -64,
        headRadius: 68,
        shaftLength: 180,
        tooth1Pos: 110,
        tooth1Len: 58,
        tooth2Pos: 174,
        tooth2Len: 78,
        toothDir: -1,
        lineWidth: keyLineWidth,
        cutoutWidth: 26
    )

    strokeKey(
        cg: cg,
        headCenter: midKeyCenter,
        angleDegrees: -32,
        headRadius: 72,
        shaftLength: 196,
        tooth1Pos: 120,
        tooth1Len: 62,
        tooth2Pos: 190,
        tooth2Len: 82,
        toothDir: -1,
        lineWidth: keyLineWidth,
        cutoutWidth: 28
    )

    // Flat pure white dot in top-right corner (zero glow, zero gradient)
    cg.saveGState()
    let dotRect = CGRect(x: 758, y: 758, width: 56, height: 56)
    cg.setFillColor(NSColor.white.cgColor)
    cg.fillEllipse(in: dotRect)
    cg.restoreGState()

    // Crisp hairline border around pure black squircle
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
