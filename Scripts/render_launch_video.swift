import AppKit
import AVFoundation
import CoreGraphics
import CoreImage
import CoreText
import Foundation
import Metal

// MARK: - Luster 2.0 Studio Launch Video Renderer (1920x1080 @ 60fps + 48kHz Stereo Soundscape)
// Renders a 30-second Apple-keynote / Swiss Horology launch film from Luster's Retina screenshots,
// native CoreText typography (New York Serif + SF Pro), live-animated 60-tick Horology dial &
// LusterMark, CoreImage 3D perspective window stage, optical glass glints, and synthesized stereo audio.

let W = 1920
let H = 1080
let Wf = CGFloat(W)
let Hf = CGFloat(H)
let FPS: Int32 = 60
let DURATION: Double = 30.0
let TOTAL_FRAMES = Int(DURATION * Double(FPS))

guard CommandLine.arguments.count >= 4 else {
    fputs("Usage: render_launch_video <screenshots_dir> <output_video_mp4> <output_audio_wav>\n", stderr)
    exit(1)
}

let screenshotsDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let outputVideoURL = URL(fileURLWithPath: CommandLine.arguments[2])
let outputAudioURL = URL(fileURLWithPath: CommandLine.arguments[3])

let sRGB = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

@inline(__always)
func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: sRGB, components: [r, g, b, max(0, min(1, a))]) ?? CGColor(red: r, green: g, blue: b, alpha: a)
}

// Atelier Astra Official Palette
let colObsidianTop = rgba(0.032, 0.056, 0.088)
let colObsidianMid = rgba(0.052, 0.086, 0.118)
let colObsidianBot = rgba(0.024, 0.040, 0.064)
let colCyan = rgba(0.32, 0.91, 0.88)       // Calm Atelier Astra Cyan-Mint
let colBrightCyan = rgba(0.45, 0.96, 0.94)
let colAmber = rgba(1.0, 0.74, 0.36)       // Studio Lamp Amber
let colEmerald = rgba(0.35, 0.90, 0.65)
let colIndigo = rgba(0.44, 0.49, 0.86)
let colWhite = rgba(1.0, 1.0, 1.0)

// MARK: - Easing & Math Helpers

@inline(__always)
func clamp01(_ x: Double) -> Double { max(0.0, min(1.0, x)) }

@inline(__always)
func progress(_ t: Double, _ start: Double, _ end: Double) -> Double {
    guard end > start else { return t >= end ? 1.0 : 0.0 }
    return clamp01((t - start) / (end - start))
}

@inline(__always)
func easeOutCubic(_ x: Double) -> Double {
    let t = clamp01(x)
    return 1.0 - pow(1.0 - t, 3.0)
}

@inline(__always)
func easeInOutCubic(_ x: Double) -> Double {
    let t = clamp01(x)
    return t < 0.5 ? 4.0 * t * t * t : 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0
}

@inline(__always)
func easeOutQuint(_ x: Double) -> Double {
    let t = clamp01(x)
    return 1.0 - pow(1.0 - t, 5.0)
}

@inline(__always)
func easeOutBack(_ x: Double) -> Double {
    let t = clamp01(x)
    let c1 = 1.15
    let c3 = c1 + 1.0
    return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
}

@inline(__always)
func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

@inline(__always)
func windowPresence(_ t: Double, inStart: Double, inEnd: Double, outStart: Double, outEnd: Double) -> Double {
    let fadeIn = easeOutCubic(progress(t, inStart, inEnd))
    let fadeOut = 1.0 - easeInOutCubic(progress(t, outStart, outEnd))
    return fadeIn * fadeOut
}

// MARK: - Typography Helpers (Native macOS New York Serif & SF Pro)

enum TextAlign { case left, center, right }

func makeFont(size: CGFloat, weight: NSFont.Weight = .regular, design: NSFontDescriptor.SystemDesign = .default, italic: Bool = false) -> CTFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    var desc = base.fontDescriptor.withDesign(design) ?? base.fontDescriptor
    if italic {
        desc = desc.withSymbolicTraits(desc.symbolicTraits.union(.italic))
    }
    return (NSFont(descriptor: desc, size: size) ?? base) as CTFont
}

let fontHeroSerif = makeFont(size: 74, weight: .regular, design: .serif)
let fontTitleSerif = makeFont(size: 56, weight: .regular, design: .serif)
let fontSectionSerif = makeFont(size: 46, weight: .regular, design: .serif)
let fontSubtitleItalic = makeFont(size: 26, weight: .regular, design: .serif, italic: true)
let fontEyebrow = makeFont(size: 14.5, weight: .semibold, design: .rounded)
let fontBody = makeFont(size: 20, weight: .regular, design: .default)
let fontChip = makeFont(size: 15, weight: .medium, design: .default)
let fontMetricBig = makeFont(size: 76, weight: .light, design: .default)
let fontMetricLabel = makeFont(size: 22, weight: .medium, design: .default)
let fontMetricSub = makeFont(size: 15.5, weight: .regular, design: .default)
let fontMono = makeFont(size: 16.5, weight: .medium, design: .monospaced)
let fontCTA = makeFont(size: 19, weight: .semibold, design: .default)

func measureText(_ text: String, font: CTFont, tracking: CGFloat = 0) -> (width: CGFloat, ascent: CGFloat, descent: CGFloat) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .kern: tracking
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    var ascent: CGFloat = 0
    var descent: CGFloat = 0
    var leading: CGFloat = 0
    let w = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
    return (w, ascent, descent)
}

func drawText(
    _ ctx: CGContext,
    _ text: String,
    x: CGFloat,
    topY: CGFloat,
    font: CTFont,
    color: CGColor,
    tracking: CGFloat = 0,
    align: TextAlign = .left
) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .kern: tracking
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    var ascent: CGFloat = 0
    var descent: CGFloat = 0
    var leading: CGFloat = 0
    let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

    var drawX = x
    switch align {
    case .left: break
    case .center: drawX = x - width * 0.5
    case .right: drawX = x - width
    }
    let baselineY = Hf - topY - ascent

    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: drawX, y: baselineY)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func drawPill(
    _ ctx: CGContext,
    text: String,
    centerX: CGFloat,
    topY: CGFloat,
    font: CTFont = fontChip,
    accent: CGColor,
    alpha: CGFloat,
    fillAlpha: CGFloat = 0.14,
    paddingX: CGFloat = 18,
    height: CGFloat = 38,
    dotColor: CGColor? = nil
) {
    guard alpha > 0.005 else { return }
    let m = measureText(text, font: font, tracking: 0.3)
    let dotSpace: CGFloat = dotColor != nil ? 15 : 0
    let pillW = m.width + paddingX * 2 + dotSpace
    let rect = CGRect(x: centerX - pillW * 0.5, y: Hf - topY - height, width: pillW, height: height)
    let path = CGPath(roundedRect: rect, cornerWidth: height * 0.5, cornerHeight: height * 0.5, transform: nil)

    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.addPath(path)
    ctx.setFillColor(rgba(1, 1, 1, 0.055))
    ctx.fillPath()

    ctx.addPath(path)
    ctx.setFillColor(accent.copy(alpha: fillAlpha) ?? accent)
    ctx.fillPath()

    ctx.addPath(path)
    ctx.setStrokeColor(accent.copy(alpha: 0.36) ?? accent)
    ctx.setLineWidth(1.1)
    ctx.strokePath()

    if let dotColor {
        let dr: CGFloat = 3.6
        let dx = rect.minX + paddingX + dr
        let dy = rect.midY
        ctx.setFillColor(dotColor)
        ctx.fillEllipse(in: CGRect(x: dx - dr, y: dy - dr, width: dr * 2, height: dr * 2))
    }

    let textTopY = topY + (height - (m.ascent + m.descent)) * 0.5
    drawText(
        ctx,
        text,
        x: rect.minX + paddingX + dotSpace,
        topY: textTopY,
        font: font,
        color: rgba(1, 1, 1, 0.90),
        tracking: 0.3,
        align: .left
    )
    ctx.restoreGState()
}

func drawLeftPill(
    _ ctx: CGContext,
    text: String,
    leftX: CGFloat,
    topY: CGFloat,
    accent: CGColor,
    alpha: CGFloat,
    dotColor: CGColor? = nil
) {
    let m = measureText(text, font: fontChip, tracking: 0.3)
    let dotSpace: CGFloat = dotColor != nil ? 15 : 0
    let pillW = m.width + 34 + dotSpace
    drawPill(ctx, text: text, centerX: leftX + pillW * 0.5, topY: topY, accent: accent, alpha: alpha, fillAlpha: 0.11, paddingX: 17, height: 36, dotColor: dotColor)
}

// MARK: - Pre-Baked Rounded Liquid Glass Screenshots

let ciContext: CIContext = {
    if let device = MTLCreateSystemDefaultDevice() {
        return CIContext(mtlDevice: device, options: [.workingColorSpace: sRGB, .outputColorSpace: sRGB])
    }
    return CIContext(options: [.workingColorSpace: sRGB, .outputColorSpace: sRGB])
}()

func loadWindowImage(_ filename: String) -> CIImage {
    let url = screenshotsDir.appendingPathComponent(filename)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let cg = CGImageSourceCreateImageAtIndex(src, 0, nil)
    else {
        fatalError("Could not load screenshot: \(url.path)")
    }

    // Bake crisp rounded corners + top-lit optical specular glass rim into a clean transparent frame
    let pw = cg.width
    let ph = cg.height
    let pad = 6
    let cw = pw + pad * 2
    let ch = ph + pad * 2
    let cr: CGFloat = 34.0

    guard let ctx = CGContext(
        data: nil,
        width: cw,
        height: ch,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    ) else { fatalError("Failed to create window bake context") }

    ctx.interpolationQuality = .high
    let frameRect = CGRect(x: CGFloat(pad), y: CGFloat(pad), width: CGFloat(pw), height: CGFloat(ph))
    let clipPath = CGPath(roundedRect: frameRect, cornerWidth: cr, cornerHeight: cr, transform: nil)

    ctx.saveGState()
    ctx.addPath(clipPath)
    ctx.clip()
    ctx.draw(cg, in: frameRect)

    // Subtle top optical glass sheen highlight
    if let topGloss = CGGradient(
        colorsSpace: sRGB,
        colors: [rgba(1, 1, 1, 0.11), rgba(1, 1, 1, 0.0)] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawLinearGradient(
            topGloss,
            start: CGPoint(x: frameRect.midX, y: frameRect.maxY),
            end: CGPoint(x: frameRect.midX, y: frameRect.maxY - 90),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp specular bezel border
    ctx.saveGState()
    ctx.addPath(clipPath)
    ctx.setStrokeColor(rgba(1, 1, 1, 0.24))
    ctx.setLineWidth(2.2)
    ctx.strokePath()
    ctx.restoreGState()

    guard let baked = ctx.makeImage() else { fatalError("Failed to bake image") }
    return CIImage(cgImage: baked)
}

print("▸ Loading 6 Retina screenshots…")
let imgSmartCare = loadWindowImage("luster-smartcare.png")
let imgSpaceLens = loadWindowImage("luster-spacelens.png")
let imgTreemap = loadWindowImage("luster-treemap.png")
let imgDevJunk = loadWindowImage("luster-devjunk.png")
let imgApps = loadWindowImage("luster-apps.png")
let imgMonitor = loadWindowImage("luster-monitor.png")

// MARK: - 3D Perspective Floating Window Drawer

func drawFloatingWindow(
    _ ctx: CGContext,
    image: CIImage,
    centerX: CGFloat,
    centerTopY: CGFloat,
    width: CGFloat,
    yawDeg: Double = 0,
    pitchDeg: Double = 0,
    alpha: CGFloat = 1.0,
    sheenProgress: Double = -1.0,
    shadowStrength: CGFloat = 1.0
) {
    guard alpha > 0.004 else { return }
    let aspect = image.extent.height / image.extent.width
    let height = width * aspect
    let cy = Hf - centerTopY

    // Project 4 corners with clean 3D pinhole camera
    let focal: Double = 2400.0
    let yaw = yawDeg * .pi / 180.0
    let pitch = pitchDeg * .pi / 180.0
    let hw = Double(width) * 0.5
    let hh = Double(height) * 0.5

    func project(_ lx: Double, _ ly: Double) -> CGPoint {
        // Rotate Y (yaw)
        let x1 = lx * cos(yaw)
        let z1 = -lx * sin(yaw)
        // Rotate X (pitch)
        let y2 = ly * cos(pitch) - z1 * sin(pitch)
        let z2 = ly * sin(pitch) + z1 * cos(pitch)
        let scale = focal / (focal + z2)
        return CGPoint(x: Double(centerX) + x1 * scale, y: Double(cy) + y2 * scale)
    }

    let tl = project(-hw, hh)
    let tr = project(hw, hh)
    let br = project(hw, -hh)
    let bl = project(-hw, -hh)

    // 1. Soft multi-layered floating contact + ambient shadow
    ctx.saveGState()
    ctx.setAlpha(alpha * shadowStrength)
    let shadowPath = CGMutablePath()
    let sOffY: CGFloat = -22
    shadowPath.move(to: CGPoint(x: tl.x + 14, y: tl.y + sOffY - 6))
    shadowPath.addLine(to: CGPoint(x: tr.x - 14, y: tr.y + sOffY - 6))
    shadowPath.addLine(to: CGPoint(x: br.x - 10, y: br.y + sOffY))
    shadowPath.addLine(to: CGPoint(x: bl.x + 10, y: bl.y + sOffY))
    shadowPath.closeSubpath()

    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 64, color: rgba(0, 0, 0, 0.72))
    ctx.addPath(shadowPath)
    ctx.setFillColor(rgba(0, 0, 0, 0.55))
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Hardware-accelerated CoreImage Perspective Transform
    let filter = CIFilter(name: "CIPerspectiveTransform")!
    filter.setValue(image, forKey: kCIInputImageKey)
    filter.setValue(CIVector(cgPoint: tl), forKey: "inputTopLeft")
    filter.setValue(CIVector(cgPoint: tr), forKey: "inputTopRight")
    filter.setValue(CIVector(cgPoint: br), forKey: "inputBottomRight")
    filter.setValue(CIVector(cgPoint: bl), forKey: "inputBottomLeft")

    guard let warped = filter.outputImage else { return }
    let cropRect = warped.extent.intersection(CGRect(x: -40, y: -40, width: Wf + 80, height: Hf + 80))
    guard !cropRect.isNull, cropRect.width >= 2, cropRect.height >= 2,
          let cgWarped = ciContext.createCGImage(warped, from: cropRect)
    else { return }

    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.interpolationQuality = .high
    ctx.draw(cgWarped, in: cropRect)

    // 3. Optional diagonal optical glass glint sweep clipped to projected quad
    if sheenProgress > 0.0 && sheenProgress < 1.0 {
        let quad = CGMutablePath()
        quad.move(to: tl)
        quad.addLine(to: tr)
        quad.addLine(to: br)
        quad.addLine(to: bl)
        quad.closeSubpath()
        ctx.addPath(quad)
        ctx.clip()

        let sweepX = lerp(Double(tl.x - width * 0.45), Double(tr.x + width * 0.45), sheenProgress)
        let bandW: CGFloat = width * 0.28
        if let glint = CGGradient(
            colorsSpace: sRGB,
            colors: [rgba(1, 1, 1, 0), rgba(1, 1, 1, 0.14), rgba(0.45, 0.96, 0.94, 0.08), rgba(1, 1, 1, 0)] as CFArray,
            locations: [0.0, 0.48, 0.62, 1.0]
        ) {
            ctx.drawLinearGradient(
                glint,
                start: CGPoint(x: CGFloat(sweepX) - bandW, y: cy + height * 0.55),
                end: CGPoint(x: CGFloat(sweepX) + bandW, y: cy - height * 0.55),
                options: []
            )
        }
    }
    ctx.restoreGState()
}

// MARK: - Living Atelier Astra Liquid Glass Backdrop

func drawBackdrop(_ ctx: CGContext, t: Double) {
    // Base obsidian vertical-diagonal gradient
    if let bg = CGGradient(
        colorsSpace: sRGB,
        colors: [colObsidianTop, colObsidianMid, colObsidianBot] as CFArray,
        locations: [0.0, 0.52, 1.0]
    ) {
        ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: Hf), end: CGPoint(x: Wf, y: 0), options: [])
    }

    // Orb 1: Breathing Holo Cyan ambient bloom
    let o1x = Wf * (0.20 + 0.08 * CGFloat(sin(t * 0.34)))
    let o1y = Hf * (0.80 + 0.06 * CGFloat(cos(t * 0.27)))
    if let g1 = CGGradient(colorsSpace: sRGB, colors: [rgba(0.28, 0.88, 0.86, 0.17), rgba(0.28, 0.88, 0.86, 0.0)] as CFArray, locations: [0, 1]) {
        ctx.drawRadialGradient(g1, startCenter: CGPoint(x: o1x, y: o1y), startRadius: 0, endCenter: CGPoint(x: o1x, y: o1y), endRadius: 720, options: [.drawsBeforeStartLocation])
    }

    // Orb 2: Warm Studio Lamp Amber glow
    let o2x = Wf * (0.82 + 0.06 * CGFloat(cos(t * 0.29)))
    let o2y = Hf * (0.22 + 0.08 * CGFloat(sin(t * 0.31)))
    if let g2 = CGGradient(colorsSpace: sRGB, colors: [rgba(1.0, 0.72, 0.36, 0.11), rgba(1.0, 0.72, 0.36, 0.0)] as CFArray, locations: [0, 1]) {
        ctx.drawRadialGradient(g2, startCenter: CGPoint(x: o2x, y: o2y), startRadius: 0, endCenter: CGPoint(x: o2x, y: o2y), endRadius: 640, options: [.drawsBeforeStartLocation])
    }

    // Orb 3: Deep Indigo depth haze
    let o3x = Wf * (0.54 + 0.07 * CGFloat(sin(t * 0.22 + 1.4)))
    let o3y = Hf * (0.48 + 0.05 * CGFloat(cos(t * 0.19)))
    if let g3 = CGGradient(colorsSpace: sRGB, colors: [rgba(0.42, 0.46, 0.84, 0.09), rgba(0.42, 0.46, 0.84, 0.0)] as CFArray, locations: [0, 1]) {
        ctx.drawRadialGradient(g3, startCenter: CGPoint(x: o3x, y: o3y), startRadius: 0, endCenter: CGPoint(x: o3x, y: o3y), endRadius: 680, options: [.drawsBeforeStartLocation])
    }

    // Ultra-subtle architectural dot matrix (parallax drift)
    ctx.saveGState()
    ctx.setFillColor(rgba(1, 1, 1, 0.032))
    let spacing: CGFloat = 56
    let driftX = CGFloat((t * 6.0).truncatingRemainder(dividingBy: Double(spacing)))
    let driftY = CGFloat((t * 3.0).truncatingRemainder(dividingBy: Double(spacing)))
    var x: CGFloat = -spacing + driftX
    while x < Wf + spacing {
        var y: CGFloat = -spacing + driftY
        while y < Hf + spacing {
            ctx.fill(CGRect(x: x, y: y, width: 1.5, height: 1.5))
            y += spacing
        }
        x += spacing
    }
    ctx.restoreGState()

    // Subtle cinematic vignette
    if let vig = CGGradient(colorsSpace: sRGB, colors: [rgba(0, 0, 0, 0), rgba(0, 0, 0, 0.42)] as CFArray, locations: [0.45, 1.0]) {
        ctx.drawRadialGradient(vig, startCenter: CGPoint(x: Wf * 0.5, y: Hf * 0.5), startRadius: 360, endCenter: CGPoint(x: Wf * 0.5, y: Hf * 0.5), endRadius: 1180, options: [.drawsAfterEndLocation])
    }
}

// MARK: - Settled Horological LusterMark & Animated 60-Tick Dial

func drawHorologyHeroMark(
    _ ctx: CGContext,
    centerX: CGFloat,
    centerTopY: CGFloat,
    radius: CGFloat,
    ringDraw: Double,
    starScale: Double,
    alpha: CGFloat,
    tickCount: Int = 60,
    showOrbitPearl: Bool = true
) {
    guard alpha > 0.005 else { return }
    let cy = Hf - centerTopY
    let center = CGPoint(x: centerX, y: cy)

    ctx.saveGState()
    ctx.setAlpha(alpha)

    // Soft radiant halo behind the mark
    if let halo = CGGradient(colorsSpace: sRGB, colors: [rgba(0.32, 0.91, 0.88, 0.20), rgba(0.32, 0.91, 0.88, 0.0)] as CFArray, locations: [0, 1]) {
        ctx.drawRadialGradient(halo, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius * 2.1, options: [.drawsBeforeStartLocation])
    }

    // 60 precision horology ticks appearing clockwise
    let revealedTicks = Int(Double(tickCount) * clamp01(ringDraw))
    for i in 0..<revealedTicks {
        let frac = CGFloat(i) / CGFloat(tickCount)
        let ang = CGFloat.pi * 0.5 - frac * CGFloat.pi * 2.0
        let isMajor = (i % (tickCount / 12)) == 0
        let outerR = radius + radius * 0.16
        let innerR = outerR - radius * (isMajor ? 0.11 : 0.052)
        ctx.setStrokeColor(rgba(1, 1, 1, isMajor ? 0.42 : 0.15))
        ctx.setLineWidth(isMajor ? max(1.2, radius * 0.018) : max(0.8, radius * 0.010))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: center.x + cos(ang) * innerR, y: center.y + sin(ang) * innerR))
        ctx.addLine(to: CGPoint(x: center.x + cos(ang) * outerR, y: center.y + sin(ang) * outerR))
        ctx.strokePath()
    }

    // Base hairline bezel circle
    ctx.setStrokeColor(rgba(1, 1, 1, 0.14))
    ctx.setLineWidth(max(1.2, radius * 0.022))
    ctx.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))

    // Luminous cyan sweep arc
    let sweepFrac = min(0.76, ringDraw * 0.76)
    if sweepFrac > 0.01 {
        let startAng = CGFloat.pi * 0.5
        let endAng = startAng - CGFloat(sweepFrac) * CGFloat.pi * 2.0
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: radius * 0.24, color: rgba(0.32, 0.91, 0.88, 0.85))
        ctx.setStrokeColor(colBrightCyan)
        ctx.setLineWidth(max(2.2, radius * 0.045))
        ctx.setLineCap(.round)
        ctx.addArc(center: center, radius: radius, startAngle: startAng, endAngle: endAng, clockwise: true)
        ctx.strokePath()

        // Orbiting starlight pearl at arc tip
        if showOrbitPearl {
            let px = center.x + cos(endAng) * radius
            let py = center.y + sin(endAng) * radius
            let pr = max(3.5, radius * 0.055)
            ctx.setShadow(offset: .zero, blur: radius * 0.18, color: rgba(1, 0.84, 0.56, 0.95))
            ctx.setFillColor(colWhite)
            ctx.fillEllipse(in: CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2))
        }
        ctx.restoreGState()
    }

    // Central delicate four-point Luster diamond star
    if starScale > 0.01 {
        let starR = radius * 0.54 * CGFloat(starScale)
        let innerR = radius * 0.135 * CGFloat(starScale)
        let star = CGMutablePath()
        star.move(to: CGPoint(x: center.x, y: center.y + starR))
        star.addQuadCurve(to: CGPoint(x: center.x + starR, y: center.y), control: CGPoint(x: center.x + innerR, y: center.y + innerR))
        star.addQuadCurve(to: CGPoint(x: center.x, y: center.y - starR), control: CGPoint(x: center.x + innerR, y: center.y - innerR))
        star.addQuadCurve(to: CGPoint(x: center.x - starR, y: center.y), control: CGPoint(x: center.x - innerR, y: center.y - innerR))
        star.addQuadCurve(to: CGPoint(x: center.x, y: center.y + starR), control: CGPoint(x: center.x - innerR, y: center.y + innerR))
        star.closeSubpath()

        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: radius * 0.25, color: rgba(0.32, 0.91, 0.88, 0.65))
        ctx.addPath(star)
        ctx.clip()
        if let sg = CGGradient(colorsSpace: sRGB, colors: [colWhite, colBrightCyan, rgba(0.70, 0.95, 0.95, 0.95)] as CFArray, locations: [0, 0.58, 1]) {
            ctx.drawLinearGradient(sg, start: CGPoint(x: center.x, y: center.y + starR), end: CGPoint(x: center.x, y: center.y - starR), options: [])
        }
        ctx.restoreGState()
    }

    ctx.restoreGState()
}

// MARK: - Liquid Glass Metric Card (Beat 5 Benchmarks)

func drawMetricCard(
    _ ctx: CGContext,
    rectTopLeft: CGRect,
    bigValue: String,
    title: String,
    subtitle1: String,
    subtitle2: String,
    accent: CGColor,
    alpha: CGFloat,
    slideY: CGFloat
) {
    guard alpha > 0.005 else { return }
    let r = CGRect(x: rectTopLeft.minX, y: Hf - (rectTopLeft.minY + slideY) - rectTopLeft.height, width: rectTopLeft.width, height: rectTopLeft.height)
    let cr: CGFloat = 28
    let path = CGPath(roundedRect: r, cornerWidth: cr, cornerHeight: cr, transform: nil)

    ctx.saveGState()
    ctx.setAlpha(alpha)

    // Elevation shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 38, color: rgba(0, 0, 0, 0.48))
    ctx.addPath(path)
    ctx.setFillColor(rgba(0.06, 0.09, 0.13, 0.78))
    ctx.fillPath()
    ctx.restoreGState()

    // Frosted top-lit gradient fill
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    if let fillGrad = CGGradient(
        colorsSpace: sRGB,
        colors: [rgba(1, 1, 1, 0.10), rgba(1, 1, 1, 0.03), rgba(0, 0, 0, 0.28)] as CFArray,
        locations: [0, 0.25, 1]
    ) {
        ctx.drawLinearGradient(fillGrad, start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [])
    }
    // Subtle corner accent bloom
    if let cornerGlow = CGGradient(colorsSpace: sRGB, colors: [accent.copy(alpha: 0.20) ?? accent, rgba(0, 0, 0, 0)] as CFArray, locations: [0, 1]) {
        ctx.drawRadialGradient(cornerGlow, startCenter: CGPoint(x: r.midX, y: r.maxY), startRadius: 0, endCenter: CGPoint(x: r.midX, y: r.maxY), endRadius: 280, options: [.drawsBeforeStartLocation])
    }
    ctx.restoreGState()

    // Specular rim
    ctx.addPath(path)
    ctx.setStrokeColor(accent.copy(alpha: 0.34) ?? accent)
    ctx.setLineWidth(1.3)
    ctx.strokePath()

    // Accent top micro-bar
    let barRect = CGRect(x: r.midX - 28, y: r.maxY - 22, width: 56, height: 3.5)
    let barPath = CGPath(roundedRect: barRect, cornerWidth: 1.75, cornerHeight: 1.75, transform: nil)
    ctx.addPath(barPath)
    ctx.setFillColor(accent)
    ctx.fillPath()

    // Card Text
    let topBase = rectTopLeft.minY + slideY
    drawText(ctx, bigValue, x: rectTopLeft.midX, topY: topBase + 56, font: fontMetricBig, color: accent, tracking: -1.5, align: .center)
    drawText(ctx, title, x: rectTopLeft.midX, topY: topBase + 162, font: fontMetricLabel, color: rgba(1, 1, 1, 0.95), align: .center)
    drawText(ctx, subtitle1, x: rectTopLeft.midX, topY: topBase + 206, font: fontMetricSub, color: rgba(1, 1, 1, 0.62), align: .center)
    drawText(ctx, subtitle2, x: rectTopLeft.midX, topY: topBase + 232, font: fontMetricSub, color: rgba(1, 1, 1, 0.44), align: .center)

    ctx.restoreGState()
}

// MARK: - Scene Compositor (Frame-Accurate 30.0s Choreography)

func renderFrame(_ ctx: CGContext, t: Double) {
    drawBackdrop(ctx, t: t)

    // ---------------------------------------------------------
    // BEAT 1 (0.0s – 4.4s): Horological Cold Open & Title Lockup
    // ---------------------------------------------------------
    if t < 4.5 {
        let sceneOut = 1.0 - easeInOutCubic(progress(t, 3.65, 4.35))
        let ringDraw = easeOutCubic(progress(t, 0.15, 1.85))
        let starPop = easeOutBack(progress(t, 0.78, 1.55))
        let lift = easeInOutCubic(progress(t, 1.35, 2.35))

        let markCenterY = CGFloat(lerp(510, 355, lift))
        let markRadius = CGFloat(lerp(112, 76, lift))
        drawHorologyHeroMark(ctx, centerX: Wf * 0.5, centerTopY: markCenterY, radius: markRadius, ringDraw: ringDraw, starScale: starPop, alpha: CGFloat(sceneOut))

        // Eyebrow
        let eyeA = easeOutCubic(progress(t, 1.35, 2.0)) * sceneOut
        let eyeY = CGFloat(lerp(494, 474, easeOutCubic(progress(t, 1.35, 2.0))))
        drawText(ctx, "ATELIER ASTRA PRESENTS", x: Wf * 0.5, topY: eyeY, font: fontEyebrow, color: rgba(0.32, 0.91, 0.88, CGFloat(eyeA * 0.88)), tracking: 4.5, align: .center)

        // Hero Title
        let titleP = easeOutQuint(progress(t, 1.55, 2.35))
        let titleA = titleP * sceneOut
        let titleY = CGFloat(lerp(548, 512, titleP))
        drawText(ctx, "Luster 2.0", x: Wf * 0.5, topY: titleY, font: fontHeroSerif, color: rgba(1, 1, 1, CGFloat(titleA * 0.98)), tracking: -0.5, align: .center)

        // Tagline
        let subP = easeOutCubic(progress(t, 1.95, 2.65))
        let subA = subP * sceneOut
        let subY = CGFloat(lerp(634, 610, subP))
        drawText(ctx, "Calm things, carefully made.", x: Wf * 0.5, topY: subY, font: fontSubtitleItalic, color: rgba(1, 1, 1, CGFloat(subA * 0.64)), align: .center)

        // Quiet bottom spec pill
        let specP = easeOutCubic(progress(t, 2.30, 2.95))
        drawPill(ctx, text: "PURE SWIFT 6  ·  MACOS 14+  ·  APPLE SILICON & INTEL", centerX: Wf * 0.5, topY: CGFloat(lerp(720, 700, specP)), font: makeFont(size: 12.5, weight: .semibold, design: .rounded), accent: colCyan, alpha: CGFloat(specP * sceneOut * 0.88), fillAlpha: 0.10, paddingX: 22, height: 34)
    }

    // ---------------------------------------------------------
    // BEAT 2 (4.1s – 9.0s): Smart Care Hero Window
    // ---------------------------------------------------------
    if t >= 4.0 && t < 9.1 {
        let enter = easeOutQuint(progress(t, 4.15, 5.15))
        let exit = easeInOutCubic(progress(t, 8.25, 8.95))
        let alpha = CGFloat(enter * (1.0 - exit))

        // Subtle macro drift toward the Horology dial on left of Smart Care window
        let drift = easeInOutCubic(progress(t, 5.4, 8.3))
        let winX = CGFloat(lerp(1265, 1185, enter) - lerp(0, 24, drift) - lerp(0, 60, exit))
        let winY = CGFloat(lerp(620, 542, enter) - lerp(0, 12, drift))
        let winW = CGFloat(lerp(1030, 1135, enter) + lerp(0, 52, drift))
        let yaw = lerp(-12.0, -4.5, enter) + lerp(0, 2.5, drift)
        let pitch = lerp(7.0, 1.5, enter)
        let sheen = progress(t, 5.1, 6.7)

        drawFloatingWindow(ctx, image: imgSmartCare, centerX: winX, centerTopY: winY, width: winW, yawDeg: yaw, pitchDeg: pitch, alpha: alpha, sheenProgress: sheen)

        // Editorial left column
        let t1 = easeOutCubic(progress(t, 4.35, 5.05)) * (1.0 - exit)
        let t2 = easeOutCubic(progress(t, 4.55, 5.30)) * (1.0 - exit)
        let t3 = easeOutCubic(progress(t, 4.80, 5.50)) * (1.0 - exit)
        let leftX: CGFloat = 112

        drawText(ctx, "01 · SMART CARE", x: leftX, topY: CGFloat(lerp(286, 268, t1)), font: fontEyebrow, color: rgba(0.32, 0.91, 0.88, CGFloat(t1 * 0.92)), tracking: 3.4)
        drawText(ctx, "System hygiene,", x: leftX, topY: CGFloat(lerp(334, 310, t2)), font: fontTitleSerif, color: rgba(1, 1, 1, CGFloat(t2 * 0.98)), tracking: -0.6)
        drawText(ctx, "zero anxiety.", x: leftX, topY: CGFloat(lerp(402, 378, t2)), font: fontTitleSerif, color: rgba(0.68, 0.95, 0.94, CGFloat(t2 * 0.95)), tracking: -0.6)

        drawText(ctx, "Precision disk hygiene with running-app guards,", x: leftX, topY: CGFloat(lerp(484, 466, t3)), font: fontBody, color: rgba(1, 1, 1, CGFloat(t3 * 0.62)))
        drawText(ctx, "Apple daemon protection, and instant ⌘Z Undo.", x: leftX, topY: CGFloat(lerp(514, 496, t3)), font: fontBody, color: rgba(1, 1, 1, CGFloat(t3 * 0.62)))

        let p1 = easeOutCubic(progress(t, 5.10, 5.65)) * (1.0 - exit)
        let p2 = easeOutCubic(progress(t, 5.35, 5.90)) * (1.0 - exit)
        let p3 = easeOutCubic(progress(t, 5.60, 6.15)) * (1.0 - exit)
        drawLeftPill(ctx, text: "Safe Trash-First + True ⌘Z Undo", leftX: leftX, topY: CGFloat(lerp(580, 566, p1)), accent: colEmerald, alpha: CGFloat(p1), dotColor: colEmerald)
        drawLeftPill(ctx, text: "Running-App Cache Guard", leftX: leftX, topY: CGFloat(lerp(630, 616, p2)), accent: colAmber, alpha: CGFloat(p2), dotColor: colAmber)
        drawLeftPill(ctx, text: "Never Clean Exclusions", leftX: leftX, topY: CGFloat(lerp(680, 666, p3)), accent: colCyan, alpha: CGFloat(p3), dotColor: colCyan)
    }

    // ---------------------------------------------------------
    // BEAT 3 (8.7s – 13.8s): Space Lens -> Liquid Glass Treemap
    // ---------------------------------------------------------
    if t >= 8.6 && t < 13.9 {
        let enter = easeOutQuint(progress(t, 8.75, 9.65))
        let flip = easeInOutCubic(progress(t, 10.65, 11.65))
        let exit = easeInOutCubic(progress(t, 13.05, 13.75))
        let stageAlpha = 1.0 - exit

        // Top editorial headline
        let headA = easeOutCubic(progress(t, 8.85, 9.50)) * stageAlpha
        let headY = CGFloat(lerp(72, 54, easeOutCubic(progress(t, 8.85, 9.50))))
        drawText(ctx, "02 · SPACE LENS & TREEMAP", x: Wf * 0.5, topY: headY, font: fontEyebrow, color: rgba(0.32, 0.91, 0.88, CGFloat(headA * 0.92)), tracking: 3.6, align: .center)
        drawText(ctx, "See every gigabyte — instantly.", x: Wf * 0.5, topY: headY + 30, font: fontSectionSerif, color: rgba(1, 1, 1, CGFloat(headA * 0.98)), tracking: -0.4, align: .center)

        // Space Lens List window: enters center, then gracefully slides left & recedes as Treemap takes center!
        let listX = CGFloat(lerp(1160, 960, enter) - lerp(0, 410, flip))
        let listY = CGFloat(lerp(635, 578, enter) + lerp(0, 24, flip))
        let listW = CGFloat(lerp(1080, 1060, enter) - lerp(0, 250, flip))
        let listYaw = lerp(-6.0, 0.0, enter) + lerp(0, 11.0, flip)
        let listAlpha = CGFloat(enter * lerp(1.0, 0.42, flip) * stageAlpha)

        // Treemap window: glides in smoothly from right to hero center!
        let treeX = CGFloat(lerp(1440, 1020, flip) - lerp(0, 40, exit))
        let treeY = CGFloat(lerp(610, 568, flip))
        let treeW = CGFloat(lerp(880, 1075, flip))
        let treeYaw = lerp(-12.0, -1.5, flip)
        let treeAlpha = CGFloat(flip * stageAlpha)

        // Draw back window first, front window second
        drawFloatingWindow(ctx, image: imgSpaceLens, centerX: listX, centerTopY: listY, width: listW, yawDeg: listYaw, pitchDeg: 1.5, alpha: listAlpha, sheenProgress: progress(t, 9.4, 10.6))
        if flip > 0.01 {
            drawFloatingWindow(ctx, image: imgTreemap, centerX: treeX, centerTopY: treeY, width: treeW, yawDeg: treeYaw, pitchDeg: 1.0, alpha: treeAlpha, sheenProgress: progress(t, 11.4, 12.7))
        }

        // Bottom spec strip
        let botA = easeOutCubic(progress(t, 9.3, 10.0)) * stageAlpha
        let chips = [
            ("APFS Hardlink-Exact", colCyan),
            ("Liquid Glass Treemap", colIndigo),
            ("Exact SHA-256 Duplicates", colAmber),
            ("Quick Look (Space)", colEmerald)
        ]
        let startX: CGFloat = 468
        for (idx, (label, col)) in chips.enumerated() {
            drawPill(ctx, text: label, centerX: startX + CGFloat(idx) * 328, topY: 988, font: makeFont(size: 14, weight: .medium), accent: col, alpha: CGFloat(botA), fillAlpha: 0.12, paddingX: 18, height: 34, dotColor: col)
        }
    }

    // ---------------------------------------------------------
    // BEAT 4 (13.6s – 18.8s): Developer Junk & Apps Dual Stage
    // ---------------------------------------------------------
    if t >= 13.5 && t < 18.9 {
        let enter = easeOutQuint(progress(t, 13.65, 14.55))
        let shift = easeInOutCubic(progress(t, 15.85, 16.80))
        let exit = easeInOutCubic(progress(t, 18.05, 18.75))
        let stageAlpha = 1.0 - exit

        // Top editorial header smoothly transitions subtitle from Dev Junk -> Apps Studio
        let headA = easeOutCubic(progress(t, 13.75, 14.40)) * stageAlpha
        let headY = CGFloat(lerp(66, 48, easeOutCubic(progress(t, 13.75, 14.40))))
        let eyebrowText = shift < 0.5 ? "03 · DEVELOPER JUNK" : "04 · APPS, LEFTOVERS & LAUNCH AGENTS"
        drawText(ctx, eyebrowText, x: Wf * 0.5, topY: headY, font: fontEyebrow, color: rgba(1.0, 0.74, 0.36, CGFloat(headA * 0.92)), tracking: 3.4, align: .center)
        drawText(ctx, "Prune toolchains. Uninstall completely.", x: Wf * 0.5, topY: headY + 30, font: fontSectionSerif, color: rgba(1, 1, 1, CGFloat(headA * 0.98)), tracking: -0.4, align: .center)

        // Dev Junk window: hero center-left first, then glides left into soft background
        let devX = CGFloat(lerp(720, 885, enter) - lerp(0, 390, shift))
        let devY = CGFloat(lerp(620, 565, enter) + lerp(0, 26, shift))
        let devW = CGFloat(lerp(980, 1065, enter) - lerp(0, 245, shift))
        let devYaw = lerp(10.0, 3.0, enter) + lerp(0, 9.5, shift)
        let devAlpha = CGFloat(enter * lerp(1.0, 0.44, shift) * stageAlpha)

        // Apps window: peeks softly on right, then sweeps forward into hero spotlight!
        let appsX = CGFloat(lerp(1445, 1035, shift))
        let appsY = CGFloat(lerp(605, 562, shift))
        let appsW = CGFloat(lerp(810, 1070, shift))
        let appsYaw = lerp(-12.0, -2.5, shift)
        let appsAlpha = CGFloat(enter * lerp(0.36, 1.0, shift) * stageAlpha)

        if shift < 0.5 {
            drawFloatingWindow(ctx, image: imgApps, centerX: appsX, centerTopY: appsY, width: appsW, yawDeg: appsYaw, pitchDeg: 1.5, alpha: appsAlpha)
            drawFloatingWindow(ctx, image: imgDevJunk, centerX: devX, centerTopY: devY, width: devW, yawDeg: devYaw, pitchDeg: 1.2, alpha: devAlpha, sheenProgress: progress(t, 14.3, 15.6))
        } else {
            drawFloatingWindow(ctx, image: imgDevJunk, centerX: devX, centerTopY: devY, width: devW, yawDeg: devYaw, pitchDeg: 1.5, alpha: devAlpha)
            drawFloatingWindow(ctx, image: imgApps, centerX: appsX, centerTopY: appsY, width: appsW, yawDeg: appsYaw, pitchDeg: 1.0, alpha: appsAlpha, sheenProgress: progress(t, 16.5, 17.8))
        }

        // Bottom context pills
        let pillA = easeOutCubic(progress(t, 14.1, 14.7)) * stageAlpha
        if shift < 0.5 {
            let a = CGFloat(pillA * (1.0 - shift * 2.0))
            drawPill(ctx, text: "simctl · brew · pnpm · docker Pruners", centerX: 590, topY: 988, accent: colAmber, alpha: a, dotColor: colAmber)
            drawPill(ctx, text: "Xcode Simulator Runtimes", centerX: 985, topY: 988, accent: colCyan, alpha: a, dotColor: colCyan)
            drawPill(ctx, text: "Select Idle >30d Artifacts", centerX: 1345, topY: 988, accent: colEmerald, alpha: a, dotColor: colEmerald)
        } else {
            let a = CGFloat(pillA * ((shift - 0.5) * 2.0))
            drawPill(ctx, text: "App Bundle vs. Library Data Split", centerX: 595, topY: 988, accent: colAmber, alpha: a, dotColor: colAmber)
            drawPill(ctx, text: "One-Click Reset Data", centerX: 970, topY: 988, accent: colCyan, alpha: a, dotColor: colCyan)
            drawPill(ctx, text: "Orphaned Leftovers & Launch Agents", centerX: 1345, topY: 988, accent: colEmerald, alpha: a, dotColor: colEmerald)
        }
    }

    // ---------------------------------------------------------
    // BEAT 5 (18.6s – 23.0s): Native Darwin Performance Engine
    // ---------------------------------------------------------
    if t >= 18.5 && t < 23.1 {
        let enter = easeOutCubic(progress(t, 18.65, 19.35))
        let exit = easeInOutCubic(progress(t, 22.25, 22.95))
        let stageAlpha = 1.0 - exit

        let headY = CGFloat(lerp(186, 158, enter))
        drawText(ctx, "PURE SWIFT 6 · DARWIN KERNEL ENGINE", x: Wf * 0.5, topY: headY, font: fontEyebrow, color: rgba(0.32, 0.91, 0.88, CGFloat(enter * stageAlpha * 0.92)), tracking: 4.0, align: .center)
        drawText(ctx, "Fast without leaving macOS.", x: Wf * 0.5, topY: headY + 38, font: fontHeroSerif, color: rgba(1, 1, 1, CGFloat(enter * stageAlpha * 0.98)), tracking: -0.6, align: .center)
        drawText(ctx, "Direct Darwin syscalls & multi-core APFS traversal — measured on Apple M4.", x: Wf * 0.5, topY: headY + 132, font: fontBody, color: rgba(1, 1, 1, CGFloat(enter * stageAlpha * 0.56)), align: .center)

        // 3 Staggered Liquid Glass Metric Monoliths with animated counters!
        let cardW: CGFloat = 500
        let cardH: CGFloat = 300
        let gap: CGFloat = 36
        let totalW = cardW * 3 + gap * 2
        let startX = (Wf - totalW) * 0.5
        let cardTop: CGFloat = 398

        let c1 = easeOutQuint(progress(t, 19.05, 19.85))
        let c2 = easeOutQuint(progress(t, 19.45, 20.25))
        let c3 = easeOutQuint(progress(t, 19.85, 20.65))

        let val1 = String(format: "%.1f×", lerp(1.0, 3.1, easeOutCubic(progress(t, 19.15, 20.35))))
        let val2 = String(format: "%.1f ms", lerp(9.9, 1.3, easeOutCubic(progress(t, 19.55, 20.75))))
        let val3 = String(format: "%.1f MB", lerp(14.0, 4.9, easeOutCubic(progress(t, 19.95, 21.05))))

        drawMetricCard(
            ctx,
            rectTopLeft: CGRect(x: startX, y: cardTop, width: cardW, height: cardH),
            bigValue: val1,
            title: "Faster APFS Directory Walker",
            subtitle1: "Multi-core getattrlistbulk(2) · 316 ms / 111K files",
            subtitle2: "Exact hardlink parity · zero String allocs",
            accent: colBrightCyan,
            alpha: CGFloat(c1 * stageAlpha),
            slideY: CGFloat(lerp(42, 0, c1))
        )

        drawMetricCard(
            ctx,
            rectTopLeft: CGRect(x: startX + cardW + gap, y: cardTop, width: cardW, height: cardH),
            bigValue: val2,
            title: "In-Process libproc Telemetry",
            subtitle1: "proc_listpids + proc_pidinfo directly in Swift",
            subtitle2: "~70× faster than /bin/ps · zero forks",
            accent: colEmerald,
            alpha: CGFloat(c2 * stageAlpha),
            slideY: CGFloat(lerp(42, 0, c2))
        )

        drawMetricCard(
            ctx,
            rectTopLeft: CGRect(x: startX + (cardW + gap) * 2, y: cardTop, width: cardW, height: cardH),
            bigValue: val3,
            title: "Universal Native DMG",
            subtitle1: "Apple Silicon (arm64) + Intel (x86_64)",
            subtitle2: "Zero Electron · progressive AsyncStream UI",
            accent: colAmber,
            alpha: CGFloat(c3 * stageAlpha),
            slideY: CGFloat(lerp(42, 0, c3))
        )

        // Quiet verified note beneath cards
        let noteA = easeOutCubic(progress(t, 20.5, 21.1)) * stageAlpha
        drawText(ctx, "Swift 6 strict concurrency · 18-test Release suite · Zero background daemons", x: Wf * 0.5, topY: 758, font: fontMono, color: rgba(1, 1, 1, CGFloat(noteA * 0.44)), align: .center)
    }

    // ---------------------------------------------------------
    // BEAT 6 (22.8s – 26.8s): Live Monitor & Menu Bar Companion
    // ---------------------------------------------------------
    if t >= 22.7 && t < 26.9 {
        let enter = easeOutQuint(progress(t, 22.85, 23.75))
        let exit = easeInOutCubic(progress(t, 26.05, 26.75))
        let alpha = CGFloat(enter * (1.0 - exit))
        let drift = easeInOutCubic(progress(t, 23.8, 26.1))

        let winX = CGFloat(lerp(660, 745, enter) + lerp(0, 18, drift))
        let winY = CGFloat(lerp(600, 542, enter) - lerp(0, 10, drift))
        let winW = CGFloat(lerp(1030, 1125, enter) + lerp(0, 35, drift))
        let yaw = lerp(11.0, 4.2, enter) - lerp(0, 2.0, drift)

        drawFloatingWindow(ctx, image: imgMonitor, centerX: winX, centerTopY: winY, width: winW, yawDeg: yaw, pitchDeg: 1.2, alpha: alpha, sheenProgress: progress(t, 23.6, 25.1))

        // Right editorial column
        let t1 = easeOutCubic(progress(t, 23.05, 23.70)) * (1.0 - exit)
        let t2 = easeOutCubic(progress(t, 23.25, 23.95)) * (1.0 - exit)
        let t3 = easeOutCubic(progress(t, 23.50, 24.15)) * (1.0 - exit)
        let rightX: CGFloat = 1368

        drawText(ctx, "05 · LIVE MONITOR", x: rightX, topY: CGFloat(lerp(286, 268, t1)), font: fontEyebrow, color: rgba(0.35, 0.90, 0.65, CGFloat(t1 * 0.92)), tracking: 3.4)
        drawText(ctx, "Every core,", x: rightX, topY: CGFloat(lerp(334, 310, t2)), font: fontTitleSerif, color: rgba(1, 1, 1, CGFloat(t2 * 0.98)), tracking: -0.6)
        drawText(ctx, "always in sight.", x: rightX, topY: CGFloat(lerp(402, 378, t2)), font: fontTitleSerif, color: rgba(0.55, 0.94, 0.78, CGFloat(t2 * 0.95)), tracking: -0.6)

        drawText(ctx, "Mach CPU & Memory Pressure, Network & Disk I/O,", x: rightX, topY: CGFloat(lerp(484, 466, t3)), font: fontBody, color: rgba(1, 1, 1, CGFloat(t3 * 0.62)))
        drawText(ctx, "APFS Snapshots, plus a customizable Menu Bar.", x: rightX, topY: CGFloat(lerp(514, 496, t3)), font: fontBody, color: rgba(1, 1, 1, CGFloat(t3 * 0.62)))

        let p1 = easeOutCubic(progress(t, 23.85, 24.40)) * (1.0 - exit)
        let p2 = easeOutCubic(progress(t, 24.05, 24.60)) * (1.0 - exit)
        let p3 = easeOutCubic(progress(t, 24.25, 24.80)) * (1.0 - exit)
        drawLeftPill(ctx, text: "Real-Time Network & Disk I/O", leftX: rightX, topY: CGFloat(lerp(580, 566, p1)), accent: colCyan, alpha: CGFloat(p1), dotColor: colCyan)
        drawLeftPill(ctx, text: "APFS Local Snapshots Timeline", leftX: rightX, topY: CGFloat(lerp(630, 616, p2)), accent: colEmerald, alpha: CGFloat(p2), dotColor: colEmerald)
        drawLeftPill(ctx, text: "⌘K Liquid Glass Command Palette", leftX: rightX, topY: CGFloat(lerp(680, 666, p3)), accent: colAmber, alpha: CGFloat(p3), dotColor: colAmber)
    }

    // ---------------------------------------------------------
    // BEAT 7 (26.6s – 30.0s): Finale & Open-Source CTA Lockup
    // ---------------------------------------------------------
    if t >= 26.55 {
        let enter = easeOutQuint(progress(t, 26.65, 27.65))
        let fadeOut = 1.0 - easeInOutCubic(progress(t, 29.30, 30.0))
        let alpha = enter * fadeOut

        let ringAnim = easeOutCubic(progress(t, 26.65, 28.0))
        let starAnim = easeOutBack(progress(t, 26.85, 27.6))
        drawHorologyHeroMark(ctx, centerX: Wf * 0.5, centerTopY: 328, radius: 84, ringDraw: ringAnim, starScale: starAnim, alpha: CGFloat(alpha))

        let titleY = CGFloat(lerp(484, 458, enter))
        drawText(ctx, "Luster 2.0", x: Wf * 0.5, topY: titleY, font: fontHeroSerif, color: rgba(1, 1, 1, CGFloat(alpha * 0.98)), tracking: -0.5, align: .center)

        let subP = easeOutCubic(progress(t, 27.0, 27.7))
        drawText(ctx, "Calm things, carefully made.", x: Wf * 0.5, topY: CGFloat(lerp(572, 554, subP)), font: fontSubtitleItalic, color: rgba(1, 1, 1, CGFloat(subP * fadeOut * 0.65)), align: .center)

        // Luminous primary CTA glass pill
        let ctaP = easeOutCubic(progress(t, 27.3, 28.0))
        let ctaAlpha = CGFloat(ctaP * fadeOut)
        if ctaAlpha > 0.005 {
            let ctaText = "Free & Open Source  ·  Download Luster 2.0 for macOS"
            let m = measureText(ctaText, font: fontCTA, tracking: 0.2)
            let pw = m.width + 64
            let ph: CGFloat = 54
            let py = CGFloat(lerp(668, 646, ctaP))
            let rect = CGRect(x: Wf * 0.5 - pw * 0.5, y: Hf - py - ph, width: pw, height: ph)
            let path = CGPath(roundedRect: rect, cornerWidth: ph * 0.5, cornerHeight: ph * 0.5, transform: nil)

            ctx.saveGState()
            ctx.setAlpha(ctaAlpha)
            ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 28, color: rgba(0.32, 0.91, 0.88, 0.35))
            ctx.addPath(path)
            ctx.clip()
            if let g = CGGradient(colorsSpace: sRGB, colors: [rgba(0.96, 1.0, 0.99, 1.0), rgba(0.62, 0.95, 0.90, 1.0)] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.midY), end: CGPoint(x: rect.maxX, y: rect.midY), options: [])
            }
            ctx.restoreGState()

            let textTopY = py + (ph - (m.ascent + m.descent)) * 0.5
            drawText(ctx, ctaText, x: Wf * 0.5, topY: textTopY, font: fontCTA, color: rgba(0.03, 0.06, 0.09, ctaAlpha), tracking: 0.2, align: .center)
        }

        let urlP = easeOutCubic(progress(t, 27.55, 28.2))
        drawText(ctx, "github.com/kevin123george/luster", x: Wf * 0.5, topY: 730, font: fontMono, color: rgba(0.45, 0.96, 0.94, CGFloat(urlP * fadeOut * 0.84)), align: .center)
        drawText(ctx, "ATELIER ASTRA  ·  MACOS 14.0+  ·  UNIVERSAL BINARY", x: Wf * 0.5, topY: 774, font: makeFont(size: 12, weight: .semibold, design: .rounded), color: rgba(1, 1, 1, CGFloat(urlP * fadeOut * 0.38)), tracking: 3.0, align: .center)
    }

    // Subtle global black fade at very end (29.65s – 30.0s)
    if t > 29.6 {
        let b = CGFloat(easeInOutCubic(progress(t, 29.6, 30.0)))
        ctx.setFillColor(rgba(0, 0, 0, b))
        ctx.fill(CGRect(x: 0, y: 0, width: Wf, height: Hf))
    }
}

// MARK: - Synthesized Atelier Astra Stereo Audio Engine (48 kHz 16-bit PCM WAV)

func synthesizeLaunchAudio(to url: URL) throws {
    let sampleRate = 48_000
    let totalSamples = Int(DURATION * Double(sampleRate))
    var left = [Double](repeating: 0.0, count: totalSamples)
    var right = [Double](repeating: 0.0, count: totalSamples)

    // 1. Warm Analog Glass Pad Progression (Dmaj9 -> Bm9 -> Gmaj9 -> A6/9 -> Dmaj9)
    struct ChordSection {
        let start: Double
        let end: Double
        let freqs: [Double]
    }
    let chords: [ChordSection] = [
        // Dmaj9: D2, A2, F#3, A3, C#4, E4
        ChordSection(start: 0.0, end: 9.2, freqs: [73.42, 110.00, 185.00, 220.00, 277.18, 329.63]),
        // Bm9: B1, F#2, D3, A3, C#4, E4
        ChordSection(start: 8.4, end: 14.0, freqs: [61.74, 92.50, 146.83, 220.00, 277.18, 329.63]),
        // Gmaj9: G1, D2, B2, F#3, A3, D4
        ChordSection(start: 13.2, end: 19.0, freqs: [49.00, 73.42, 123.47, 185.00, 220.00, 293.66]),
        // A6/9: A1, E2, C#3, F#3, B3, E4
        ChordSection(start: 18.2, end: 23.2, freqs: [55.00, 82.41, 138.59, 185.00, 246.94, 329.63]),
        // Dmaj9 Resolve: D2, A2, F#3, A3, C#4, E4, F#4
        ChordSection(start: 22.4, end: 30.0, freqs: [73.42, 110.00, 185.00, 220.00, 277.18, 329.63, 369.99])
    ]

    for chord in chords {
        let s0 = max(0, Int(chord.start * Double(sampleRate)))
        let s1 = min(totalSamples, Int(chord.end * Double(sampleRate)))
        let dur = chord.end - chord.start
        for (vIdx, baseF) in chord.freqs.enumerated() {
            let pan = (Double(vIdx % 2 == 0 ? -1 : 1) * 0.28) * (Double(vIdx) / Double(chord.freqs.count))
            let gainL = 0.5 * (1.0 - pan)
            let gainR = 0.5 * (1.0 + pan)
            let amp = (vIdx == 0 ? 0.095 : 0.045)
            let f1 = baseF * 0.9986
            let f2 = baseF * 1.0014
            for i in s0..<s1 {
                let t = Double(i - s0) / Double(sampleRate)
                let attack = min(1.0, t / 1.15)
                let release = min(1.0, max(0.0, (dur - t) / 1.35))
                let env = (attack * attack) * (release * release)
                let breath = 0.88 + 0.12 * sin(2.0 * .pi * 0.28 * t + Double(vIdx))
                let wave = (sin(2.0 * .pi * f1 * t) + sin(2.0 * .pi * f2 * t) * 0.85 + 0.16 * sin(4.0 * .pi * baseF * t)) * 0.5
                let sample = wave * env * amp * breath
                left[i] += sample * gainL
                right[i] += sample * gainR
            }
        }
    }

    // 2. Crystalline Atelier Astra Glass Chimes (synced to exact visual beats!)
    func addGlassChime(at startSec: Double, freq: Double, amp: Double, decay: Double, pan: Double) {
        let s0 = Int(startSec * Double(sampleRate))
        let len = Int((decay * 4.5) * Double(sampleRate))
        let gainL = sqrt(0.5 * (1.0 - pan))
        let gainR = sqrt(0.5 * (1.0 + pan))
        for n in 0..<len {
            let idx = s0 + n
            if idx < 0 || idx >= totalSamples { continue }
            let t = Double(n) / Double(sampleRate)
            let attack = min(1.0, t / 0.008)
            let env1 = exp(-t / decay)
            let env2 = exp(-t / (decay * 0.36))
            let env3 = exp(-t / (decay * 0.14))
            // Pure glass harmonic + shimmer octave + delicate bell overtone
            let s = attack * (
                sin(2.0 * .pi * freq * t) * env1
                + 0.30 * sin(2.0 * .pi * freq * 2.0 * t) * env2
                + 0.10 * sin(2.0 * .pi * freq * 3.005 * t) * env3
            ) * amp
            left[idx] += s * gainL
            right[idx] += s * gainR
        }
    }

    // Beat 1: Luster 2.0 hero chime bloom
    addGlassChime(at: 1.10, freq: 587.33, amp: 0.14, decay: 1.4, pan: -0.25) // D5
    addGlassChime(at: 1.18, freq: 880.00, amp: 0.11, decay: 1.5, pan: 0.25)  // A5
    addGlassChime(at: 1.26, freq: 1174.66, amp: 0.075, decay: 1.6, pan: 0.0) // D6

    // Beat 2: Smart Care reveal
    addGlassChime(at: 4.25, freq: 739.99, amp: 0.11, decay: 1.2, pan: -0.3)  // F#5
    addGlassChime(at: 4.34, freq: 880.00, amp: 0.09, decay: 1.3, pan: 0.3)   // A5

    // Beat 3: Space Lens + Liquid Glass Treemap flip
    addGlassChime(at: 8.85, freq: 587.33, amp: 0.10, decay: 1.1, pan: -0.2)  // D5
    addGlassChime(at: 8.94, freq: 659.25, amp: 0.09, decay: 1.2, pan: 0.25)  // E5
    addGlassChime(at: 10.80, freq: 739.99, amp: 0.11, decay: 1.3, pan: -0.25)// F#5
    addGlassChime(at: 10.90, freq: 987.77, amp: 0.09, decay: 1.4, pan: 0.30) // B5

    // Beat 4: Dev Junk -> Apps Studio
    addGlassChime(at: 13.75, freq: 783.99, amp: 0.10, decay: 1.1, pan: -0.3) // G5
    addGlassChime(at: 13.84, freq: 987.77, amp: 0.085, decay: 1.2, pan: 0.25)// B5
    addGlassChime(at: 15.95, freq: 880.00, amp: 0.105, decay: 1.2, pan: -0.2)// A5
    addGlassChime(at: 16.05, freq: 1174.66, amp: 0.085, decay: 1.4, pan: 0.3)// D6

    // Beat 5: 3 Rising Benchmark Card Chimes (3.1x, 1.3ms, 4.9MB!)
    addGlassChime(at: 19.10, freq: 659.25, amp: 0.12, decay: 1.0, pan: -0.45)// E5
    addGlassChime(at: 19.50, freq: 739.99, amp: 0.12, decay: 1.1, pan: 0.0)  // F#5
    addGlassChime(at: 19.90, freq: 880.00, amp: 0.13, decay: 1.3, pan: 0.45) // A5

    // Beat 6: Live Monitor
    addGlassChime(at: 22.95, freq: 739.99, amp: 0.10, decay: 1.3, pan: -0.25)// F#5
    addGlassChime(at: 23.06, freq: 1108.73, amp: 0.085, decay: 1.4, pan: 0.25)// C#6

    // Beat 7: Finale Signature Atelier Astra Dmaj9 Arpeggio Chord
    let finaleNotes: [(Double, Double, Double)] = [
        (587.33, 0.12, -0.35), // D5
        (739.99, 0.11, -0.15), // F#5
        (880.00, 0.10, 0.10),  // A5
        (1108.73, 0.08, 0.25), // C#6
        (1318.51, 0.065, 0.35) // E6
    ]
    for (idx, (freq, amp, pan)) in finaleNotes.enumerated() {
        addGlassChime(at: 26.75 + Double(idx) * 0.065, freq: freq, amp: amp, decay: 1.75, pan: pan)
    }

    // 3. Subtle Swiss Watch Escapement Micro-Ticks during the Cold Open Dial Draw
    for tickTime in [0.28, 0.50, 0.72, 0.94] {
        let s0 = Int(tickTime * Double(sampleRate))
        let len = Int(0.018 * Double(sampleRate))
        for n in 0..<len {
            let idx = s0 + n
            if idx < totalSamples {
                let t = Double(n) / Double(sampleRate)
                let env = exp(-t / 0.0028)
                let click = (sin(2.0 * .pi * 3400.0 * t) + 0.5 * sin(2.0 * .pi * 5100.0 * t)) * env * 0.048
                left[idx] += click
                right[idx] += click
            }
        }
    }

    // 4. Soft Stereo Ping-Pong Glass Delay (subtle luxury reverb tail)
    let delayL = Int(0.29 * Double(sampleRate))
    let delayR = Int(0.41 * Double(sampleRate))
    for i in 0..<totalSamples {
        if i >= delayL {
            left[i] += right[i - delayL] * 0.22
        }
        if i >= delayR {
            right[i] += left[i - delayR] * 0.18
        }
    }

    // 5. Master Soft Limiter + Clean Fade-In (0.4s) & Fade-Out (2.0s)
    var pcmData = Data(capacity: totalSamples * 4)
    for i in 0..<totalSamples {
        let t = Double(i) / Double(sampleRate)
        let fadeIn = min(1.0, t / 0.35)
        let fadeOut = min(1.0, max(0.0, (DURATION - t) / 1.8))
        let masterEnv = fadeIn * (fadeOut * fadeOut)
        let lVal = tanh(left[i] * 1.15 * masterEnv)
        let rVal = tanh(right[i] * 1.15 * masterEnv)
        var li = Int16(max(-32767.0, min(32767.0, lVal * 32000.0))).littleEndian
        var ri = Int16(max(-32767.0, min(32767.0, rVal * 32000.0))).littleEndian
        withUnsafeBytes(of: &li) { pcmData.append(contentsOf: $0) }
        withUnsafeBytes(of: &ri) { pcmData.append(contentsOf: $0) }
    }

    // Standard 44-byte RIFF WAVE Header
    var wav = Data(capacity: 44 + pcmData.count)
    func appendU32(_ v: UInt32) { var le = v.littleEndian; withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) } }
    func appendU16(_ v: UInt16) { var le = v.littleEndian; withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) } }
    let dataSize = UInt32(pcmData.count)
    wav.append("RIFF".data(using: .ascii)!)
    appendU32(36 + dataSize)
    wav.append("WAVEfmt ".data(using: .ascii)!)
    appendU32(16)
    appendU16(1) // PCM
    appendU16(2) // Stereo
    appendU32(UInt32(sampleRate))
    appendU32(UInt32(sampleRate * 4))
    appendU16(4)
    appendU16(16)
    wav.append("data".data(using: .ascii)!)
    appendU32(dataSize)
    wav.append(pcmData)
    try wav.write(to: url, options: .atomic)
}

// MARK: - Main Video Render Pipeline (VideoToolbox H.264 1080p60)

try? FileManager.default.removeItem(at: outputVideoURL)
try? FileManager.default.removeItem(at: outputAudioURL)

print("▸ Synthesizing 30.0s Atelier Astra stereo glass soundscape (48 kHz)…")
try synthesizeLaunchAudio(to: outputAudioURL)

print("▸ Initializing 1920×1080 @ 60fps VideoToolbox H.264 writer…")
let writer = try AVAssetWriter(outputURL: outputVideoURL, fileType: .mp4)
let videoSettings: [String: Any] = [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: W,
    AVVideoHeightKey: H,
    AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
    ],
    AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 18_000_000,
        AVVideoMaxKeyFrameIntervalKey: 60,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoAllowFrameReorderingKey: true
    ]
]

let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
writerInput.expectsMediaDataInRealTime = false

let pixelAttrs: [String: Any] = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: W,
    kCVPixelBufferHeightKey as String: H,
    kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
    kCVPixelBufferCGImageCompatibilityKey as String: true
]
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: writerInput, sourcePixelBufferAttributes: pixelAttrs)
writer.add(writerInput)

guard writer.startWriting() else {
    fatalError("Failed to start AVAssetWriter: \(String(describing: writer.error))")
}
writer.startSession(atSourceTime: .zero)

let t0 = CFAbsoluteTimeGetCurrent()
for frameIdx in 0..<TOTAL_FRAMES {
    autoreleasepool {
        while !writerInput.isReadyForMoreMediaData {
            usleep(1_000)
        }
        guard let pool = adaptor.pixelBufferPool else { fatalError("Missing pixelBufferPool") }
        var pbOut: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOut) == kCVReturnSuccess, let pb = pbOut else {
            fatalError("Failed to allocate CVPixelBuffer")
        }

        CVPixelBufferLockBaseAddress(pb, [])
        if let base = CVPixelBufferGetBaseAddress(pb) {
            let bpr = CVPixelBufferGetBytesPerRow(pb)
            if let ctx = CGContext(
                data: base,
                width: W,
                height: H,
                bitsPerComponent: 8,
                bytesPerRow: bpr,
                space: sRGB,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) {
                ctx.setShouldAntialias(true)
                ctx.setAllowsAntialiasing(true)
                ctx.setShouldSmoothFonts(true)
                ctx.interpolationQuality = .high
                let t = Double(frameIdx) / Double(FPS)
                renderFrame(ctx, t: t)
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, [])

        let pts = CMTime(value: CMTimeValue(frameIdx), timescale: FPS)
        if !adaptor.append(pb, withPresentationTime: pts) {
            fatalError("Failed to append frame \(frameIdx): \(String(describing: writer.error))")
        }

        if frameIdx % 300 == 0 || frameIdx == TOTAL_FRAMES - 1 {
            let pct = Int(Double(frameIdx + 1) / Double(TOTAL_FRAMES) * 100.0)
            let elapsed = CFAbsoluteTimeGetCurrent() - t0
            print(String(format: "  Frame %4d / %d (%3d%%) — %.1fs elapsed", frameIdx + 1, TOTAL_FRAMES, pct, elapsed))
        }
    }
}

writerInput.markAsFinished()
let sem = DispatchSemaphore(value: 0)
writer.finishWriting {
    sem.signal()
}
sem.wait()

if writer.status != .completed {
    fatalError("AVAssetWriter finished with error: \(String(describing: writer.error))")
}
let totalElapsed = CFAbsoluteTimeGetCurrent() - t0
print(String(format: "✓ Rendered 1080p60 launch video in %.1fs -> %@", totalElapsed, outputVideoURL.path))
