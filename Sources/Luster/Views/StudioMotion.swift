import SwiftUI

/// Purposeful micro-animation states inspired by libraries.dev/orbs (Thinking Orbs),
/// tailored for Luster's Matte Blackboard & Archival Paper design system.
/// Renders ONLY while actively mounted — 0% CPU when idle.
enum StudioOrbKind: Sendable {
    /// Tilted orbital dot-ring with a sweeping warm-ochre lighthouse pulse (disk & cache scans).
    case scanning
    /// Converging dot matrix that rhythmically pulls inward toward a warm center spark (cleaning & pruning).
    case cleaning
    /// Counter-precessing dual micro-orbits (background CLI toolchains & maintenance tasks).
    case working
}

/// Zero-dependency native SwiftUI Canvas dotted orbital indicator.
/// Automatically tunes dot count/radius for inline (14–16pt) vs. display (28–36pt) sizes,
/// adapts to Blackboard & Paper palettes, and honors Reduce Motion + user motion preferences.
struct StudioOrbIndicator: View {
    let kind: StudioOrbKind
    let palette: StudioPalette
    var size: CGFloat = 15
    var enabled: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var animate: Bool {
        enabled && !reduceMotion
    }

    var body: some View {
        Group {
            if animate {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    orbCanvas(time: t)
                }
            } else {
                orbCanvas(time: 0.35)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func orbCanvas(time t: Double) -> some View {
        Canvas { ctx, sz in
            let s = min(sz.width, sz.height)
            let cx = sz.width * 0.5
            let cy = sz.height * 0.5

            switch kind {
            case .scanning:
                drawLighthouse(ctx: &ctx, cx: cx, cy: cy, s: s, t: t)
            case .cleaning:
                drawSqueeze(ctx: &ctx, cx: cx, cy: cy, s: s, t: t)
            case .working:
                drawGyro(ctx: &ctx, cx: cx, cy: cy, s: s, t: t)
            }
        }
    }

    /// Lighthouse sweep: clean spaced orbital dot-ring with warm-ochre lead pulse and chalk/ink tail.
    private func drawLighthouse(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double) {
        let count: Int = s <= 17 ? 6 : (s <= 26 ? 8 : 12)
        let baseDot: CGFloat = s <= 17 ? max(0.95, s * 0.068) : (s <= 26 ? max(1.15, s * 0.056) : max(1.45, s * 0.048))
        let maxDot = baseDot * 1.28
        let margin = max(1.5, s * 0.09)
        let rx = max(2.0, (s * 0.5) - maxDot - margin)
        let ry = rx * 0.88 // gentle architectural tilt without squashing
        let beamAngle = (t * 2.3).truncatingRemainder(dividingBy: Double.pi * 2.0)

        for i in 0..<count {
            let theta = (Double(i) / Double(count)) * Double.pi * 2.0
            let depth = 0.5 + 0.5 * sin(theta)
            let x = cx + CGFloat(cos(theta)) * rx
            let y = cy + CGFloat(sin(theta)) * ry

            var delta = beamAngle - theta
            while delta < 0 { delta += Double.pi * 2.0 }
            while delta >= Double.pi * 2.0 { delta -= Double.pi * 2.0 }

            let intensity: Double = delta < 2.1 ? pow(1.0 - (delta / 2.1), 1.65) : 0.0
            let radius = baseDot * CGFloat(0.78 + 0.18 * depth + 0.30 * intensity)
            let alpha = 0.22 + 0.16 * depth + 0.62 * intensity
            let dotColor = intensity > 0.58 ? palette.amber.opacity(alpha) : palette.inkPrimary.opacity(alpha)

            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(dotColor))
        }

        if s >= 28 {
            let cR = max(1.1, s * 0.036)
            ctx.fill(
                Path(ellipseIn: CGRect(x: cx - cR, y: cy - cR, width: cR * 2, height: cR * 2)),
                with: .color(palette.inkTertiary.opacity(0.38))
            )
        }
    }

    /// Squeeze / Fuse: evenly spaced micro-dots breathe cleanly inward toward a warm ochre center spark.
    private func drawSqueeze(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double) {
        let count: Int = s <= 17 ? 6 : 8
        let baseDot: CGFloat = s <= 17 ? max(0.95, s * 0.068) : (s <= 26 ? max(1.15, s * 0.056) : max(1.45, s * 0.048))
        let maxDot = baseDot * 1.18
        let margin = max(1.5, s * 0.09)
        let maxR = max(2.0, (s * 0.5) - maxDot - margin)
        let minR = maxR * 0.46 // keep crisp negative space around center spark (never clumps)

        let cycle = 0.5 - 0.5 * cos(t * 2.5)
        let spin = t * 0.72

        for i in 0..<count {
            let phaseOffset = (i % 2 == 0) ? 0.0 : 0.20
            let localCycle = 0.5 - 0.5 * cos((t * 2.5) - phaseOffset * Double.pi)
            let theta = (Double(i) / Double(count)) * Double.pi * 2.0 + spin
            let r = maxR - (maxR - minR) * CGFloat(localCycle)
            let x = cx + CGFloat(cos(theta)) * r
            let y = cy + CGFloat(sin(theta)) * r

            let dotR = baseDot * CGFloat(0.84 + 0.28 * localCycle)
            let alpha = 0.34 + 0.56 * localCycle
            let color = (i % 2 == 0) ? palette.inkPrimary.opacity(alpha) : palette.sage.opacity(alpha)
            ctx.fill(Path(ellipseIn: CGRect(x: x - dotR, y: y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(color))
        }

        let coreR = baseDot * CGFloat(0.72 + 0.42 * cycle)
        ctx.fill(
            Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(palette.amber.opacity(0.50 + 0.48 * cycle))
        )
    }

    /// Gyro: two crisp counter-rotating tilted dot orbits with clear negative space.
    private func drawGyro(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double) {
        let dotsPerRing: Int = s <= 17 ? 3 : (s <= 26 ? 4 : 6)
        let baseDot: CGFloat = s <= 17 ? max(0.90, s * 0.064) : (s <= 26 ? max(1.10, s * 0.052) : max(1.35, s * 0.044))
        let maxDot = baseDot * 1.15
        let margin = max(1.5, s * 0.09)
        let rMajor = max(2.0, (s * 0.5) - maxDot - margin)
        let rMinor = rMajor * 0.54

        let tilts: [(Double, Double, Bool)] = [
            (0.52, t * 2.15, true),
            (-0.52, -t * 1.85 + 0.8, false)
        ]

        for (tilt, phase, isPrimary) in tilts {
            let cosT = cos(tilt)
            let sinT = sin(tilt)
            for i in 0..<dotsPerRing {
                let a = (Double(i) / Double(dotsPerRing)) * Double.pi * 2.0 + phase
                let lx = cos(a) * Double(rMajor)
                let ly = sin(a) * Double(rMinor)
                let depth = 0.5 + 0.5 * sin(a)

                let rx = lx * cosT - ly * sinT
                let ry = lx * sinT + ly * cosT
                let x = cx + CGFloat(rx)
                let y = cy + CGFloat(ry)

                let dotR = baseDot * CGFloat(0.76 + 0.30 * depth)
                let alpha = 0.28 + 0.64 * depth
                let color = (isPrimary && i == 0)
                    ? palette.amber.opacity(0.95)
                    : palette.inkPrimary.opacity(alpha * (isPrimary ? 0.92 : 0.58))
                ctx.fill(Path(ellipseIn: CGRect(x: x - dotR, y: y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(color))
            }
        }
    }
}

/// Whisper-thin traveling drafting-light hairline beam (inspired by libraries.dev/beam).
/// Stays completely unmounted (0% CPU) whenever `active` is false or Reduce Motion is on.
struct StudioBorderBeamModifier: ViewModifier {
    let active: Bool
    let enabled: Bool
    let cornerRadius: CGFloat
    let tint: Color
    var secondaryTint: Color? = nil
    var lineWidth: CGFloat = 1.25
    var duration: Double = 2.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if active && enabled && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let degrees = (t / max(0.6, duration)).truncatingRemainder(dividingBy: 1.0) * 360.0
                    let lead = secondaryTint ?? tint

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            AngularGradient(
                                stops: [
                                    .init(color: Color.clear, location: 0.00),
                                    .init(color: Color.clear, location: 0.68),
                                    .init(color: tint.opacity(0.28), location: 0.78),
                                    .init(color: tint.opacity(0.88), location: 0.90),
                                    .init(color: lead.opacity(0.96), location: 0.96),
                                    .init(color: Color.clear, location: 1.00)
                                ],
                                center: .center,
                                angle: .degrees(degrees)
                            ),
                            lineWidth: lineWidth
                        )
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
    }
}

extension View {
    func studioBorderBeam(
        active: Bool,
        enabled: Bool = true,
        cornerRadius: CGFloat = 6,
        tint: Color,
        secondaryTint: Color? = nil,
        lineWidth: CGFloat = 1.25,
        duration: Double = 2.6
    ) -> some View {
        modifier(
            StudioBorderBeamModifier(
                active: active,
                enabled: enabled,
                cornerRadius: cornerRadius,
                tint: tint,
                secondaryTint: secondaryTint,
                lineWidth: lineWidth,
                duration: duration
            )
        )
    }

    /// Subtle numeric roll for serif hero figures & live counters when motion is enabled.
    @ViewBuilder
    func studioNumericRoll<V: Equatable>(value: V, enabled: Bool) -> some View {
        if enabled {
            self
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.24, extraBounce: 0.0), value: value)
        } else {
            self
        }
    }
}
