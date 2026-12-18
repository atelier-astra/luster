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
            let isCompact = s <= 20

            switch kind {
            case .scanning:
                drawLighthouse(ctx: &ctx, cx: cx, cy: cy, s: s, t: t, compact: isCompact)
            case .cleaning:
                drawSqueeze(ctx: &ctx, cx: cx, cy: cy, s: s, t: t, compact: isCompact)
            case .working:
                drawGyro(ctx: &ctx, cx: cx, cy: cy, s: s, t: t, compact: isCompact)
            }
        }
    }

    /// Lighthouse sweep: 3D-tilted dotted ring with warm-ochre lead pulse and chalk/ink tail.
    private func drawLighthouse(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double, compact: Bool) {
        let count = compact ? 8 : 12
        let rx = s * 0.38
        let ry = s * 0.32 // subtle 3D isometric tilt
        let baseDot = compact ? max(1.35, s * 0.115) : max(1.8, s * 0.072)
        let beamAngle = (t * 2.4).truncatingRemainder(dividingBy: Double.pi * 2.0)

        for i in 0..<count {
            let theta = (Double(i) / Double(count)) * Double.pi * 2.0
            let depth = 0.5 + 0.5 * sin(theta) // 0 back, 1 front
            let x = cx + CGFloat(cos(theta)) * rx
            let y = cy + CGFloat(sin(theta)) * ry

            // Angular distance behind the moving lighthouse sweep
            var delta = beamAngle - theta
            while delta < 0 { delta += Double.pi * 2.0 }
            while delta >= Double.pi * 2.0 { delta -= Double.pi * 2.0 }

            let intensity: Double
            if delta < 1.9 {
                intensity = pow(1.0 - (delta / 1.9), 1.65)
            } else {
                intensity = 0.0
            }

            let radius = baseDot * CGFloat(0.76 + 0.24 * depth + 0.34 * intensity)
            let alpha = 0.20 + 0.18 * depth + 0.62 * intensity
            let dotColor = intensity > 0.52 ? palette.amber.opacity(alpha) : palette.inkPrimary.opacity(alpha)

            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(dotColor))
        }

        // Quiet center anchor register dot on larger display sizes
        if !compact {
            let cR = max(1.4, s * 0.048)
            ctx.fill(
                Path(ellipseIn: CGRect(x: cx - cR, y: cy - cR, width: cR * 2, height: cR * 2)),
                with: .color(palette.inkTertiary.opacity(0.45))
            )
        }
    }

    /// Squeeze / Fuse: dots breathe smoothly inward toward a warm ochre gleam as bytes are cleared.
    private func drawSqueeze(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double, compact: Bool) {
        let count = compact ? 6 : 8
        let maxR = s * 0.39
        let minR = s * 0.14
        let baseDot = compact ? max(1.3, s * 0.115) : max(1.75, s * 0.072)

        // Smooth inhale/exhale wave
        let cycle = 0.5 - 0.5 * cos(t * 2.7) // 0 = expanded, 1 = converged
        let spin = t * 0.85

        for i in 0..<count {
            let phaseOffset = (i % 2 == 0) ? 0.0 : 0.22
            let localCycle = 0.5 - 0.5 * cos((t * 2.7) - phaseOffset * Double.pi)
            let theta = (Double(i) / Double(count)) * Double.pi * 2.0 + spin
            let r = maxR - (maxR - minR) * CGFloat(localCycle)
            let x = cx + CGFloat(cos(theta)) * r
            let y = cy + CGFloat(sin(theta)) * r

            let dotR = baseDot * CGFloat(0.78 + 0.36 * localCycle)
            let alpha = 0.34 + 0.58 * localCycle
            let color = (i % 2 == 0) ? palette.inkPrimary.opacity(alpha) : palette.sage.opacity(alpha)
            ctx.fill(Path(ellipseIn: CGRect(x: x - dotR, y: y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(color))
        }

        // Center ochre spark swells gently at peak convergence
        let coreR = baseDot * CGFloat(0.75 + 0.55 * cycle)
        ctx.fill(
            Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(palette.amber.opacity(0.48 + 0.50 * cycle))
        )
    }

    /// Gyro: two crisp counter-rotating tilted dot orbits for active CLI/toolchain tasks.
    private func drawGyro(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double, compact: Bool) {
        let dotsPerRing = compact ? 4 : 6
        let rMajor = s * 0.39
        let rMinor = s * 0.19
        let baseDot = compact ? max(1.25, s * 0.105) : max(1.65, s * 0.068)

        let tilts: [(Double, Double, Bool)] = [
            (0.48, t * 2.3, true),
            (-0.48, -t * 1.95 + 0.8, false)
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

                let dotR = baseDot * CGFloat(0.72 + 0.35 * depth)
                let alpha = 0.28 + 0.66 * depth
                let color = (isPrimary && i == 0)
                    ? palette.amber.opacity(0.95)
                    : palette.inkPrimary.opacity(alpha * (isPrimary ? 0.95 : 0.62))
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
