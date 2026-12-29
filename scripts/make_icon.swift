import AppKit
import CoreGraphics
import Foundation

// Generates keasy's macOS squircle app icon matching the T3 Code monochrome theme:
// - Pure jet-black squircle with subtle top bevel sheen
// - Bold white-to-silver gradient key ring with 3 fanned keys
// - Crisp white dot accent in the top-right corner

let size: CGFloat = 1024
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconsetDir = root.appendingPathComponent("build/AppIcon.iconset")
let icnsURL = root.appendingPathComponent("Resources/AppIcon.icns")
let previewURL = root.appendingPathComponent("build/icon_preview.png")

func drawKeyShape(
    ringCenter: CGPoint,
    angleRadians: CGFloat,
    shaftLength: CGFloat,
    shaftWidth: CGFloat,
    headOuterRadius: CGFloat,
    headHoleRadius: CGFloat,
    tooth1Offset: CGFloat,
    tooth1Len: CGFloat,
    tooth2Offset: CGFloat,
    tooth2Len: CGFloat,
    toothWidth: CGFloat,
    toothSide: CGFloat
) -> CGMutablePath {
    // Local space: key pivots from (0, 0) at the center of the hole in its head, hanging straight down (-Y).
    let local = CGMutablePath()

    // Shaft body (with rounded end tip)
    let shaftRect = CGRect(
        x: -shaftWidth / 2,
        y: -headOuterRadius - shaftLength,
        width: shaftWidth,
        height: shaftLength + headOuterRadius * 0.45
    )
    local.addRoundedRect(in: shaftRect, cornerWidth: shaftWidth / 2, cornerHeight: shaftWidth / 2)

    // Key teeth protruding cleanly to one side (+X or -X via toothSide)
    let t1x: CGFloat = toothSide > 0 ? 0 : -(shaftWidth / 2 + tooth1Len)
    local.addRoundedRect(
        in: CGRect(x: t1x, y: -headOuterRadius - tooth1Offset, width: shaftWidth / 2 + tooth1Len, height: toothWidth),
        cornerWidth: toothWidth / 2,
        cornerHeight: toothWidth / 2
    )

    let t2x: CGFloat = toothSide > 0 ? 0 : -(shaftWidth / 2 + tooth2Len)
    local.addRoundedRect(
        in: CGRect(x: t2x, y: -headOuterRadius - tooth2Offset, width: shaftWidth / 2 + tooth2Len, height: toothWidth),
        cornerWidth: toothWidth / 2,
        cornerHeight: toothWidth / 2
    )

    // Key head disc (slightly elongated rounded shield/oval look)
    local.addEllipse(in: CGRect(
        x: -headOuterRadius,
        y: -headOuterRadius,
        width: headOuterRadius * 2,
        height: headOuterRadius * 2
    ))

    // Transform into canvas space
    var xform = CGAffineTransform(translationX: ringCenter.x, y: ringCenter.y)
    xform = xform.rotated(by: angleRadians)
    let transformed = CGMutablePath()
    transformed.addPath(local, transform: xform)
    return transformed
}

func makeKeyHolePath(ringCenter: CGPoint, angleRadians: CGFloat, holeRadius: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.addEllipse(in: CGRect(x: -holeRadius, y: -holeRadius, width: holeRadius * 2, height: holeRadius * 2))
    var xform = CGAffineTransform(translationX: ringCenter.x, y: ringCenter.y).rotated(by: angleRadians)
    return p.copy(using: &xform)!
}

func drawMetallicFill(cg: CGContext, path: CGPath, topY: CGFloat, bottomY: CGFloat) {
    cg.saveGState()
    cg.addPath(path)
    cg.clip(using: .winding)
    let colors = [
        NSColor(white: 1.0, alpha: 1.0).cgColor,
        NSColor(white: 0.90, alpha: 1.0).cgColor,
        NSColor(white: 0.64, alpha: 1.0).cgColor
    ] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.42, 1.0])!
    cg.drawLinearGradient(
        grad,
        start: CGPoint(x: 512, y: topY),
        end: CGPoint(x: 512, y: bottomY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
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

    // macOS squircle bounds matching T3 Code's exact silhouette
    let cardRect = CGRect(x: 96, y: 96, width: 832, height: 832)
    let cornerRadius: CGFloat = 190
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft outer shadow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 34, color: NSColor(white: 0, alpha: 0.45).cgColor)
    cg.addPath(cardPath)
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to pure black squircle
    cg.saveGState()
    cg.addPath(cardPath)
    cg.clip()

    // Pure jet-black T3 Code base with very faint top-to-bottom depth
    let bgColors = [
        NSColor(white: 0.035, alpha: 1.0).cgColor,
        NSColor(white: 0.0, alpha: 1.0).cgColor
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: cardRect.maxY), end: CGPoint(x: 512, y: cardRect.minY), options: [])

    // Ultra-subtle top rim highlight (matches T3 Code's glass edge)
    let sheenColors = [
        NSColor(white: 1.0, alpha: 0.16).cgColor,
        NSColor(white: 1.0, alpha: 0.0).cgColor
    ] as CFArray
    let sheenGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sheenColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(sheenGrad, start: CGPoint(x: 512, y: cardRect.maxY), end: CGPoint(x: 512, y: cardRect.maxY - 90), options: [])

    // Key ring geometry (3 keys fanned cleanly from a crisp circular keyring)
    let ringCenter = CGPoint(x: 512, y: 696)
    let ringRadius: CGFloat = 108
    let ringThickness: CGFloat = 34

    // 3 bold fanned keys hanging neatly from the bottom arc of the ring
    let leftAnchor = CGPoint(x: ringCenter.x - 66, y: ringCenter.y - ringRadius + 10)
    let rightAnchor = CGPoint(x: ringCenter.x + 66, y: ringCenter.y - ringRadius + 10)
    let centerAnchor = CGPoint(x: ringCenter.x, y: ringCenter.y - ringRadius - 10)

    let leftKey = drawKeyShape(
        ringCenter: leftAnchor,
        angleRadians: -0.60,
        shaftLength: 276,
        shaftWidth: 46,
        headOuterRadius: 62,
        headHoleRadius: 22,
        tooth1Offset: 162,
        tooth1Len: 48,
        tooth2Offset: 236,
        tooth2Len: 64,
        toothWidth: 36,
        toothSide: -1
    )
    let rightKey = drawKeyShape(
        ringCenter: rightAnchor,
        angleRadians: 0.60,
        shaftLength: 276,
        shaftWidth: 46,
        headOuterRadius: 62,
        headHoleRadius: 22,
        tooth1Offset: 162,
        tooth1Len: 48,
        tooth2Offset: 236,
        tooth2Len: 64,
        toothWidth: 36,
        toothSide: 1
    )
    let centerKey = drawKeyShape(
        ringCenter: centerAnchor,
        angleRadians: 0.0,
        shaftLength: 310,
        shaftWidth: 50,
        headOuterRadius: 66,
        headHoleRadius: 24,
        tooth1Offset: 188,
        tooth1Len: 54,
        tooth2Offset: 266,
        tooth2Len: 72,
        toothWidth: 38,
        toothSide: 1
    )

    // Draw side keys first (slightly dimmer silver for layered depth)
    for (kPath, holeAnchor, angle) in [(leftKey, leftAnchor, CGFloat(-0.60)), (rightKey, rightAnchor, CGFloat(0.60))] {
        cg.saveGState()
        cg.addPath(kPath)
        cg.clip(using: .winding)
        let sideColors = [
            NSColor(white: 0.90, alpha: 1.0).cgColor,
            NSColor(white: 0.56, alpha: 1.0).cgColor
        ] as CFArray
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sideColors, locations: [0.0, 1.0])!
        cg.drawLinearGradient(grad, start: CGPoint(x: 512, y: 650), end: CGPoint(x: 512, y: 190), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        cg.restoreGState()

        // Punched dark hole in key head
        cg.saveGState()
        cg.addPath(makeKeyHolePath(ringCenter: holeAnchor, angleRadians: angle, holeRadius: 22))
        cg.setFillColor(NSColor.black.cgColor)
        cg.fillPath()
        cg.restoreGState()
    }

    // Center key with crisp black cutout outline so it cleanly separates over the side keys
    cg.saveGState()
    cg.addPath(centerKey)
    cg.setStrokeColor(NSColor.black.cgColor)
    cg.setLineWidth(24)
    cg.setLineJoin(.round)
    cg.strokePath()
    cg.restoreGState()

    drawMetallicFill(cg: cg, path: centerKey, topY: 740, bottomY: 180)
    cg.saveGState()
    cg.addPath(makeKeyHolePath(ringCenter: centerAnchor, angleRadians: 0, holeRadius: 24))
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Key ring itself (stroked circle with clean black halo where it passes over keys)
    let ringPath = CGMutablePath()
    ringPath.addEllipse(in: CGRect(
        x: ringCenter.x - ringRadius,
        y: ringCenter.y - ringRadius,
        width: ringRadius * 2,
        height: ringRadius * 2
    ))
    let haloRing = ringPath.copy(strokingWithWidth: ringThickness + 22, lineCap: .round, lineJoin: .round, miterLimit: 4)
    cg.saveGState()
    cg.addPath(haloRing)
    cg.setFillColor(NSColor.black.cgColor)
    cg.fillPath()
    cg.restoreGState()

    let strokedRing = ringPath.copy(strokingWithWidth: ringThickness, lineCap: .round, lineJoin: .round, miterLimit: 4)
    cg.saveGState()
    cg.addPath(strokedRing)
    cg.clip(using: .evenOdd)
    let ringColors = [
        NSColor(white: 1.0, alpha: 1.0).cgColor,
        NSColor(white: 0.90, alpha: 1.0).cgColor,
        NSColor(white: 0.68, alpha: 1.0).cgColor
    ] as CFArray
    let ringGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: ringColors, locations: [0.0, 0.45, 1.0])!
    cg.drawLinearGradient(
        ringGrad,
        start: CGPoint(x: 512, y: ringCenter.y + ringRadius + ringThickness / 2),
        end: CGPoint(x: 512, y: ringCenter.y - ringRadius - ringThickness / 2),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    cg.restoreGState()

    // Crisp pure white dot (replaces the yellow dot)
    cg.saveGState()
    let dotRect = CGRect(x: 758, y: 758, width: 54, height: 54)
    cg.setShadow(offset: .zero, blur: 14, color: NSColor(white: 1.0, alpha: 0.35).cgColor)
    cg.setFillColor(NSColor.white.cgColor)
    cg.fillEllipse(in: dotRect)
    cg.restoreGState()

    // Subtle crisp glass border around squircle (matching T3 Code)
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
