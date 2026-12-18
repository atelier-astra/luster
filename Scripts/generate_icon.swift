import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: swift generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func fourPointStarPath(center: CGPoint, outerR: CGFloat, innerRatio: CGFloat = 0.27) -> CGPath {
    let p = CGMutablePath()
    let c = outerR * innerRatio
    let top = CGPoint(x: center.x, y: center.y + outerR)
    let right = CGPoint(x: center.x + outerR, y: center.y)
    let bottom = CGPoint(x: center.x, y: center.y - outerR)
    let left = CGPoint(x: center.x - outerR, y: center.y)

    p.move(to: top)
    p.addQuadCurve(to: right, control: CGPoint(x: center.x + c * 0.44, y: center.y + c * 0.44))
    p.addQuadCurve(to: bottom, control: CGPoint(x: center.x + c * 0.44, y: center.y - c * 0.44))
    p.addQuadCurve(to: left, control: CGPoint(x: center.x - c * 0.44, y: center.y - c * 0.44))
    p.addQuadCurve(to: top, control: CGPoint(x: center.x - c * 0.44, y: center.y + c * 0.44))
    p.closeSubpath()
    return p
}

func renderIcon(pixelSize: Int) -> Data? {
    let size = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }

    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: cs, components: [r, g, b, a]) ?? CGColor(red: r, green: g, blue: b, alpha: a)
    }

    // Standard macOS Big Sur / Sequoia / Tahoe squircle inset
    let margin = size * 0.092
    let cardRect = CGRect(x: margin, y: margin, width: size - margin * 2, height: size - margin * 2)
    let side = cardRect.width
    let cr = side * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cr, cornerHeight: cr, transform: nil)

    // Soft outer Dock drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.038,
        color: srgb(0, 0, 0, 0.42)
    )
    ctx.addPath(cardPath)
    ctx.setFillColor(srgb(0.094, 0.106, 0.102))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // Matte Mineral Blackboard vertical light falloff (#202423 -> #181B1A -> #121514)
    if let slateGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            srgb(0.125, 0.141, 0.137),
            srgb(0.094, 0.106, 0.102),
            srgb(0.072, 0.082, 0.079)
        ] as CFArray,
        locations: [0, 0.52, 1]
    ) {
        ctx.drawLinearGradient(
            slateGrad,
            start: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.minY),
            options: []
        )
    }

    // Subtle procedural matte chalkboard grain (skipped on tiny 16-32px icons to stay ultra-crisp)
    if pixelSize >= 64 {
        var state: UInt64 = 0x517C_C1B7_2722_0A95
        func nextRand() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) & 0xFFFF) / 65535.0
        }
        let grainCount = Int(min(9_000, side * 11))
        for _ in 0..<grainCount {
            let x = cardRect.minX + nextRand() * side
            let y = cardRect.minY + nextRand() * side
            let bright = nextRand() > 0.5
            ctx.setFillColor(bright ? srgb(0.96, 0.94, 0.90, 0.028) : srgb(0.04, 0.05, 0.04, 0.042))
            let d: CGFloat = (side >= 256 && nextRand() > 0.86) ? 1.8 : 1.1
            ctx.fill(CGRect(x: x, y: y, width: d, height: d))
        }
    }

    // M2 — Minimal Open Storage Ring (warm chalk #F1EDE4) + 4-Point Luster Gleam (ochre chalk #E6B668)
    let markR = side * 0.275
    let strokeScale: CGFloat = pixelSize <= 32 ? 0.092 : 0.068
    let strokeW = max(1.4, side * strokeScale)
    let optCenter = CGPoint(x: cardRect.midX - markR * 0.04, y: cardRect.midY - markR * 0.04)

    // Smooth open 3/4 circle arc (104° -> -16° counter-clockwise = 240° sweep)
    ctx.saveGState()
    if pixelSize >= 128 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -strokeW * 0.14),
            blur: strokeW * 0.32,
            color: srgb(0, 0, 0, 0.42)
        )
    }
    ctx.setStrokeColor(srgb(0.945, 0.929, 0.894))
    ctx.setLineWidth(strokeW)
    ctx.setLineCap(.round)
    ctx.addArc(
        center: optCenter,
        radius: markR,
        startAngle: 104 * .pi / 180,
        endAngle: -16 * .pi / 180,
        clockwise: false
    )
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp 4-point Luster gleam in muted warm ochre chalk nestled in the cleared 44° upper-right gap
    let starAngle: CGFloat = 44 * .pi / 180
    let starCenter = CGPoint(
        x: optCenter.x + cos(starAngle) * (markR * 1.02),
        y: optCenter.y + sin(starAngle) * (markR * 1.02)
    )
    ctx.saveGState()
    if pixelSize >= 128 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -strokeW * 0.14),
            blur: strokeW * 0.34,
            color: srgb(0, 0, 0, 0.44)
        )
    }
    ctx.addPath(fourPointStarPath(center: starCenter, outerR: markR * 0.45, innerRatio: 0.27))
    ctx.setFillColor(srgb(0.902, 0.714, 0.408))
    ctx.fillPath()
    ctx.restoreGState()

    // Subtle matte specular squircle catchlight rim
    ctx.addPath(cardPath)
    ctx.setStrokeColor(srgb(0.96, 0.94, 0.90, 0.12))
    ctx.setLineWidth(max(1.0, side * 0.006))
    ctx.strokePath()

    ctx.restoreGState()

    return rep.representation(using: .png, properties: [:])
}

let sizes: [(String, Int)] = [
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

for (name, px) in sizes {
    if let data = renderIcon(pixelSize: px) {
        try data.write(to: outputDir.appendingPathComponent(name))
    }
}
print("Generated Luster iconset in \(outputDir.path)")
