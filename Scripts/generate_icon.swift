import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: swift generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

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
    let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: cs, components: [r, g, b, a]) ?? CGColor(red: r, green: g, blue: b, alpha: a)
    }

    // macOS squircle inset
    let margin = size * 0.092
    let cardRect = CGRect(x: margin, y: margin, width: size - margin * 2, height: size - margin * 2)
    let cr = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cr, cornerHeight: cr, transform: nil)

    // Soft outer drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.018), blur: size * 0.04, color: srgb(0, 0, 0, 0.45))
    ctx.addPath(cardPath)
    ctx.setFillColor(srgb(0.027, 0.043, 0.071, 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to card
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // Deep Atelier Astra Night gradient
    if let bg = CGGradient(
        colorsSpace: cs,
        colors: [
            srgb(0.055, 0.088, 0.155, 1),
            srgb(0.032, 0.050, 0.090, 1),
            srgb(0.020, 0.030, 0.055, 1)
        ] as CFArray,
        locations: [0, 0.55, 1]
    ) {
        ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])
    }

    let center = CGPoint(x: size * 0.5, y: size * 0.5)

    // Holo Cyan + Studio Lamp ambient glow
    if let glow = CGGradient(
        colorsSpace: cs,
        colors: [
            srgb(0.247, 0.949, 1.0, 0.36),
            srgb(0.247, 0.949, 1.0, 0.06),
            srgb(0, 0, 0, 0)
        ] as CFArray,
        locations: [0, 0.55, 1]
    ) {
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: size * 0.44, options: [])
    }

    // Precision Horology Outer Ring + 24 Ticks
    let ringR = size * 0.295
    ctx.setStrokeColor(srgb(1, 1, 1, 0.16))
    ctx.setLineWidth(max(1.0, size * 0.008))
    ctx.strokeEllipse(in: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2))

    for i in 0..<24 {
        let ang = (CGFloat(i) / 24.0) * .pi * 2.0
        let major = i % 6 == 0
        let r1 = ringR + size * 0.015
        let r2 = r1 + size * (major ? 0.032 : 0.016)
        ctx.setStrokeColor(srgb(0.247, 0.949, 1.0, major ? 0.85 : 0.30))
        ctx.setLineWidth(max(1.0, size * (major ? 0.009 : 0.005)))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: center.x + cos(ang) * r1, y: center.y + sin(ang) * r1))
        ctx.addLine(to: CGPoint(x: center.x + cos(ang) * r2, y: center.y + sin(ang) * r2))
        ctx.strokePath()
    }

    // Luminous Sweep Arc (270°)
    ctx.saveGState()
    ctx.setStrokeColor(srgb(0.247, 0.949, 1.0, 0.92))
    ctx.setLineWidth(max(1.5, size * 0.022))
    ctx.setLineCap(.round)
    ctx.setShadow(offset: .zero, blur: size * 0.035, color: srgb(0.247, 0.949, 1.0, 0.85))
    ctx.addArc(center: center, radius: ringR, startAngle: .pi * 0.5, endAngle: -.pi * 0.95, clockwise: true)
    ctx.strokePath()
    ctx.restoreGState()

    // Central Four-Point Diamond Luster Star (Holo Cyan -> White -> Studio Lamp)
    let starR = size * 0.205
    let innerR = size * 0.056
    let starPath = CGMutablePath()
    starPath.move(to: CGPoint(x: center.x, y: center.y + starR))
    starPath.addQuadCurve(to: CGPoint(x: center.x + starR, y: center.y), control: CGPoint(x: center.x + innerR, y: center.y + innerR))
    starPath.addQuadCurve(to: CGPoint(x: center.x, y: center.y - starR), control: CGPoint(x: center.x + innerR, y: center.y - innerR))
    starPath.addQuadCurve(to: CGPoint(x: center.x - starR, y: center.y), control: CGPoint(x: center.x - innerR, y: center.y - innerR))
    starPath.addQuadCurve(to: CGPoint(x: center.x, y: center.y + starR), control: CGPoint(x: center.x - innerR, y: center.y + innerR))
    starPath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: size * 0.045, color: srgb(0.247, 0.949, 1.0, 0.78))
    ctx.addPath(starPath)
    ctx.clip()
    if let starGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            srgb(0.96, 0.99, 1.0, 1.0),
            srgb(0.247, 0.949, 1.0, 1.0),
            srgb(1.0, 0.706, 0.369, 1.0)
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    ) {
        ctx.drawLinearGradient(
            starGrad,
            start: CGPoint(x: center.x - starR, y: center.y + starR),
            end: CGPoint(x: center.x + starR, y: center.y - starR),
            options: []
        )
    }
    ctx.restoreGState()

    // Orbiting Studio Lamp Pearl on the Arc Tip
    let pearlAng: CGFloat = -.pi * 0.95
    let px = center.x + cos(pearlAng) * ringR
    let py = center.y + sin(pearlAng) * ringR
    let pr = size * 0.032
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: size * 0.03, color: srgb(1.0, 0.706, 0.369, 0.95))
    ctx.setFillColor(srgb(1.0, 0.86, 0.62, 1))
    ctx.fillEllipse(in: CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2))
    ctx.restoreGState()

    // Specular Glass Rim
    ctx.addPath(cardPath)
    ctx.setStrokeColor(srgb(1, 1, 1, 0.24))
    ctx.setLineWidth(max(1.0, size * 0.008))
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
