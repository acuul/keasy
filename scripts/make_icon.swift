import AppKit
import CoreGraphics
import Foundation

// Abstract sculptural monochrome macOS app icon for keasy:
// - Deep obsidian squircle with subtle top rim sheen
// - Two diagonally sliced, offset opposing crescent arcs shaded in opposing
//   pearl-white -> graphite gradients around a crisp negative-space slash
// - One floating luminous monochrome sphere inside the tension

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

    // Deep subtle obsidian vertical gradient (near-black -> pure black)
    let bgGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 0.065, alpha: 1.0).cgColor,
            NSColor(white: 0.008, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    cg.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: cardRect.maxY), end: CGPoint(x: 512, y: cardRect.minY), options: [])

    // Subtle soft ambient monochrome halo behind center form
    let haloGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 1.0, alpha: 0.13).cgColor,
            NSColor(white: 1.0, alpha: 0.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    cg.drawRadialGradient(
        haloGrad,
        startCenter: CGPoint(x: 512, y: 512),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 512),
        endRadius: 370,
        options: [.drawsBeforeStartLocation]
    )

    // Sculptural centerpiece: sliced torus rotated diagonally into two pure offset arcs
    cg.saveGState()
    cg.translateBy(x: 512, y: 512)
    cg.rotate(by: -0.62) // crisp ~-35.5° diagonal tension

    let outerR: CGFloat = 286
    let innerR: CGFloat = 136

    // Build an annulus (ring) path
    func makeRingPath(center: CGPoint) -> CGPath {
        let p = CGMutablePath()
        p.addEllipse(in: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2))
        p.addEllipse(in: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2))
        return p
    }

    // Top arc (shifted right along the cut axis)
    cg.saveGState()
    cg.clip(to: CGRect(x: -440, y: 16, width: 880, height: 440))
    cg.addPath(makeRingPath(center: CGPoint(x: 34, y: 0)))
    cg.clip(using: .evenOdd)

    let topGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 1.0, alpha: 1.0).cgColor,
            NSColor(white: 0.78, alpha: 1.0).cgColor,
            NSColor(white: 0.14, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 0.48, 1.0]
    )!
    cg.drawLinearGradient(
        topGrad,
        start: CGPoint(x: -240, y: 290),
        end: CGPoint(x: 290, y: 16),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    cg.restoreGState()

    // Bottom arc (shifted left along the cut axis, opposing gradient polarity)
    cg.saveGState()
    cg.clip(to: CGRect(x: -440, y: -456, width: 880, height: 440))
    cg.addPath(makeRingPath(center: CGPoint(x: -34, y: 0)))
    cg.clip(using: .evenOdd)

    let botGrad = CGGradient(
        colorsSpace: rgb,
        colors: [
            NSColor(white: 1.0, alpha: 1.0).cgColor,
            NSColor(white: 0.66, alpha: 1.0).cgColor,
            NSColor(white: 0.10, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 0.48, 1.0]
    )!
    cg.drawLinearGradient(
        botGrad,
        start: CGPoint(x: 240, y: -290),
        end: CGPoint(x: -290, y: -16),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    cg.restoreGState()

    cg.restoreGState()

    // Crisp glass hairline border around squircle (matches T3 Code / Linear)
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
