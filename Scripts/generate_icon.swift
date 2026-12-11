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
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    let cs = CGColorSpaceCreateDeviceRGB()

    // macOS squircle inset
    let margin = size * 0.092
    let cardRect = CGRect(x: margin, y: margin, width: size - margin * 2, height: size - margin * 2)
    let cr = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cr, cornerHeight: cr, transform: nil)

    // Soft outer drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.018), blur: size * 0.04, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(red: 0.027, green: 0.043, blue: 0.071, alpha: 1))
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
            CGColor(red: 0.055, green: 0.088, blue: 0.155, alpha: 1),
            CGColor(red: 0.032, green: 0.050, blue: 0.090, alpha: 1),
            CGColor(red: 0.020, green: 0.030, blue: 0.055, alpha: 1)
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
            CGColor(red: 0.247, green: 0.949, blue: 1.0, alpha: 0.36),
            CGColor(red: 0.247, green: 0.949, blue: 1.0, alpha: 0.06),
            CGColor(red: 0, green: 0, blue: 0, alpha: 0)
        ] as CFArray,
        locations: [0, 0.55, 1]
    ) {
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: size * 0.44, options: [])
    }

    // Precision Horology Outer Ring + 24 Ticks
    let ringR = size * 0.295
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
    ctx.setLineWidth(max(1.0, size * 0.008))
    ctx.strokeEllipse(in: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2))

    for i in 0..<24 {
        let ang = (CGFloat(i) / 24.0) * .pi * 2.0
        let major = i % 6 == 0
        let r1 = ringR + size * 0.015
        let r2 = r1 + size * (major ? 0.032 : 0.016)
        ctx.setStrokeColor(CGColor(red: 0.247, green: 0.949, blue: 1.0, alpha: major ? 0.85 : 0.30))
        ctx.setLineWidth(max(1.0, size * (major ? 0.009 : 0.005)))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: center.x + cos(ang) * r1, y: center.y + sin(ang) * r1))
        ctx.addLine(to: CGPoint(x: center.x + cos(ang) * r2, y: center.y + sin(ang) * r2))
        ctx.strokePath()
    }

    // Luminous Sweep Arc (270°)
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 0.247, green: 0.949, blue: 1.0, alpha: 0.92))
    ctx.setLineWidth(max(1.5, size * 0.022))
    ctx.setLineCap(.round)
    ctx.setShadow(offset: .zero, blur: size * 0.035, color: CGColor(red: 0.247, green: 0.949, blue: 1.0, alpha: 0.85))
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
    ctx.setShadow(offset: .zero, blur: size * 0.045, color: CGColor(red: 0.247, green: 0.949, blue: 1.0, alpha: 0.78))
    ctx.addPath(starPath)
    ctx.clip()
    if let starGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.96, green: 0.99, blue: 1.0, alpha: 1.0),
            CGColor(red: 0.247, green: 0.949, blue: 1.0, alpha: 1.0),
            CGColor(red: 1.0, green: 0.706, blue: 0.369, alpha: 1.0)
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
    ctx.setShadow(offset: .zero, blur: size * 0.03, color: CGColor(red: 1.0, green: 0.706, blue: 0.369, alpha: 0.95))
    ctx.setFillColor(CGColor(red: 1.0, green: 0.86, blue: 0.62, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2))
    ctx.restoreGState()

    // Specular Glass Rim
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.24))
    ctx.setLineWidth(max(1.0, size * 0.008))
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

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
