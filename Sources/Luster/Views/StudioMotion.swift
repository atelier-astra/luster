import SwiftUI

/// Purposeful micro-animation states inspired by libraries.dev/orbs (3D particle & constellation spheres)
/// and libraries.dev/img-fx (Mechanic pixel-mosaic loader), tailored to Matte Blackboard & Archival Paper.
/// Renders ONLY while actively mounted — 0% CPU when idle.
enum StudioOrbKind: Sendable {
    /// 3D geodesic constellation sphere with delicate depth-shaded wireframe edges (scanning / mapping / solving).
    case scanning
    /// 3D Fibonacci particle cloud breathing inward toward a warm ochre core (cleaning / pruning).
    case cleaning
    /// 3D rotating Fibonacci particle sphere / starfield cloud (background CLI toolchains & maintenance).
    case working
}

/// Precomputed deterministic 3D Fibonacci unit-sphere geometries (zero per-frame heap allocations).
private enum StudioSphereGeometry {
    struct Point3: Sendable {
        let x: Double
        let y: Double
        let z: Double
        let radiusScale: Double
        let isAccent: Bool
    }

    struct Edge: Sendable {
        let a: Int
        let b: Int
    }

    static let particleCloud: [Point3] = makeFibonacciSphere(count: 46, jitter: true)
    static let compactParticleCloud: [Point3] = makeFibonacciSphere(count: 26, jitter: true)

    static let constellationPoints: [Point3] = makeFibonacciSphere(count: 24, jitter: false)
    static let constellationEdges: [Edge] = makeEdges(points: constellationPoints, maxDist: 0.94)

    static let compactConstellationPoints: [Point3] = makeFibonacciSphere(count: 16, jitter: false)
    static let compactConstellationEdges: [Edge] = makeEdges(points: compactConstellationPoints, maxDist: 1.15)

    static let cleanPoints: [Point3] = makeFibonacciSphere(count: 30, jitter: true)

    private static func makeFibonacciSphere(count: Int, jitter: Bool) -> [Point3] {
        let goldenAngle = Double.pi * (3.0 - sqrt(5.0))
        var pts: [Point3] = []
        pts.reserveCapacity(count)

        var seed: UInt64 = jitter ? 0x517C_C1B7_2722_0A95 : 0x9E37_79B9_7F4A_7C15
        func nextUnit() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((seed >> 33) & 0xFFFF) / 65535.0
        }

        for i in 0..<count {
            let y = 1.0 - (Double(i) / Double(max(1, count - 1))) * 2.0
            let r = sqrt(max(0.0, 1.0 - y * y))
            let theta = goldenAngle * Double(i)
            let radial = jitter ? (0.76 + nextUnit() * 0.28) : 1.0
            let x = cos(theta) * r * radial
            let z = sin(theta) * r * radial
            let py = y * radial
            let sizeJitter = 0.72 + nextUnit() * 0.56
            let accent = (i % 7 == 0)
            pts.append(Point3(x: x, y: py, z: z, radiusScale: sizeJitter, isAccent: accent))
        }
        return pts
    }

    private static func makeEdges(points: [Point3], maxDist: Double) -> [Edge] {
        var edges: [Edge] = []
        let maxSq = maxDist * maxDist
        for i in 0..<points.count {
            for j in (i + 1)..<points.count {
                let dx = points[i].x - points[j].x
                let dy = points[i].y - points[j].y
                let dz = points[i].z - points[j].z
                if dx * dx + dy * dy + dz * dz <= maxSq {
                    edges.append(Edge(a: i, b: j))
                }
            }
        }
        return edges
    }
}

/// Zero-dependency native SwiftUI 3D Particle & Constellation Sphere loader (libraries.dev/orbs style).
/// Adapts seamlessly to Matte Blackboard & Archival Paper and honors Reduce Motion + Subtle Motion pref.
struct StudioOrbIndicator: View {
    let kind: StudioOrbKind
    let palette: StudioPalette
    var size: CGFloat = 24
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
                orbCanvas(time: 1.15)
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
            let compact = s <= 19

            switch kind {
            case .working:
                drawParticleSphere(ctx: &ctx, cx: cx, cy: cy, s: s, t: t, compact: compact)
            case .scanning:
                drawConstellationSphere(ctx: &ctx, cx: cx, cy: cy, s: s, t: t, compact: compact)
            case .cleaning:
                drawConvergingSphere(ctx: &ctx, cx: cx, cy: cy, s: s, t: t, compact: compact)
            }
        }
    }

    private struct Projected {
        let x: CGFloat
        let y: CGFloat
        let z: Double // -1 (back) ... +1 (front)
        let depth: Double // 0 ... 1
        let rScale: Double
        let isAccent: Bool
    }

    private func project(
        _ p: StudioSphereGeometry.Point3,
        cx: CGFloat,
        cy: CGFloat,
        radius: CGFloat,
        yaw: Double,
        pitch: Double,
        radialScale: Double = 1.0
    ) -> Projected {
        let px = p.x * radialScale
        let py = p.y * radialScale
        let pz = p.z * radialScale

        // Rotate around Y (yaw)
        let cosY = cos(yaw), sinY = sin(yaw)
        let x1 = px * cosY + pz * sinY
        let z1 = -px * sinY + pz * cosY

        // Rotate around X (pitch)
        let cosX = cos(pitch), sinX = sin(pitch)
        let y2 = py * cosX - z1 * sinX
        let z2 = py * sinX + z1 * cosX

        // Gentle perspective projection
        let cam = 2.8
        let persp = cam / (cam - z2)
        let sx = cx + CGFloat(x1 * persp) * radius
        let sy = cy + CGFloat(y2 * persp) * radius
        let depth = max(0.0, min(1.0, (z2 + 1.0) * 0.5))
        return Projected(x: sx, y: sy, z: z2, depth: depth, rScale: p.radiusScale, isAccent: p.isAccent)
    }

    /// 3D Fibonacci Particle Cloud ("Working…")
    private func drawParticleSphere(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double, compact: Bool) {
        let pts = compact ? StudioSphereGeometry.compactParticleCloud : StudioSphereGeometry.particleCloud
        let maxDot = max(0.95, s * 0.044)
        let sphereR = max(3.0, (s * 0.5) - maxDot - max(1.2, s * 0.06))
        let yaw = t * 0.78
        let pitch = 0.28 + sin(t * 0.42) * 0.34

        let projected = pts.map { project($0, cx: cx, cy: cy, radius: sphereR, yaw: yaw, pitch: pitch) }
            .sorted { $0.z < $1.z }

        // Whisper-soft spherical contour halo so the orb reads as a coherent 3D volume
        let rimR = sphereR * 1.02
        ctx.stroke(
            Path(ellipseIn: CGRect(x: cx - rimR, y: cy - rimR, width: rimR * 2, height: rimR * 2)),
            with: .color(palette.inkPrimary.opacity(palette.isDark ? 0.05 : 0.07)),
            lineWidth: 0.6
        )

        for p in projected {
            let dotR = max(0.45, maxDot * CGFloat(0.38 + 0.62 * p.depth) * CGFloat(p.rScale))
            let alpha = 0.08 + pow(p.depth, 1.45) * 0.88
            let color = (p.isAccent && p.depth > 0.62)
                ? palette.amber.opacity(alpha)
                : palette.inkPrimary.opacity(alpha)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - dotR, y: p.y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(color))
        }
    }

    /// 3D Geodesic Constellation Sphere ("Solving… / Scanning…")
    private func drawConstellationSphere(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double, compact: Bool) {
        let pts = compact ? StudioSphereGeometry.compactConstellationPoints : StudioSphereGeometry.constellationPoints
        let edges = compact ? StudioSphereGeometry.compactConstellationEdges : StudioSphereGeometry.constellationEdges
        let maxDot = max(0.95, s * 0.046)
        let sphereR = max(3.0, (s * 0.5) - maxDot - max(1.2, s * 0.06))
        let yaw = t * 0.64
        let pitch = 0.38 + sin(t * 0.35) * 0.26

        let projected = pts.map { project($0, cx: cx, cy: cy, radius: sphereR, yaw: yaw, pitch: pitch) }
        let lineW = max(0.42, s * 0.020)

        // 1. Geodesic wireframe connections shaded by average z-depth
        for edge in edges {
            let a = projected[edge.a]
            let b = projected[edge.b]
            let avgDepth = (a.depth + b.depth) * 0.5
            let edgeAlpha = 0.04 + pow(avgDepth, 1.6) * (palette.isDark ? 0.32 : 0.38)
            var path = Path()
            path.move(to: CGPoint(x: a.x, y: a.y))
            path.addLine(to: CGPoint(x: b.x, y: b.y))
            ctx.stroke(path, with: .color(palette.inkPrimary.opacity(edgeAlpha)), lineWidth: lineW)
        }

        // 2. Crisp constellation vertex nodes sorted back-to-front
        for p in projected.sorted(by: { $0.z < $1.z }) {
            let dotR = max(0.50, maxDot * CGFloat(0.42 + 0.58 * p.depth))
            let alpha = 0.14 + pow(p.depth, 1.35) * 0.84
            let color = (p.isAccent && p.depth > 0.66)
                ? palette.amber.opacity(alpha)
                : palette.inkPrimary.opacity(alpha)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - dotR, y: p.y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(color))
        }
    }

    /// 3D Converging Particle Sphere ("Cleaning… / Pruning…")
    private func drawConvergingSphere(ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, t: Double, compact: Bool) {
        let pts = compact ? StudioSphereGeometry.compactParticleCloud : StudioSphereGeometry.cleanPoints
        let maxDot = max(0.95, s * 0.044)
        let sphereR = max(3.0, (s * 0.5) - maxDot - max(1.2, s * 0.06))
        let yaw = t * 0.92
        let pitch = 0.25 + cos(t * 0.45) * 0.30
        let breath = 0.5 - 0.5 * cos(t * 2.2) // 0 expanded ... 1 converged

        for (i, pt) in pts.enumerated() {
            let phase = (i % 2 == 0) ? 0.0 : 0.25
            let local = 0.5 - 0.5 * cos(t * 2.2 - phase * Double.pi)
            let radialScale = 1.0 - 0.42 * local
            let p = project(pt, cx: cx, cy: cy, radius: sphereR, yaw: yaw, pitch: pitch, radialScale: radialScale)
            let dotR = max(0.45, maxDot * CGFloat(0.42 + 0.58 * p.depth))
            let alpha = 0.12 + pow(p.depth, 1.3) * 0.82
            let col = (i % 4 == 0 && p.depth > 0.55)
                ? palette.sage.opacity(alpha)
                : palette.inkPrimary.opacity(alpha)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - dotR, y: p.y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(col))
        }

        // Warm ochre core spark gently intensifies on inward compression
        let coreR = max(1.1, maxDot * CGFloat(0.70 + 0.55 * breath))
        ctx.fill(
            Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(palette.amber.opacity(0.42 + 0.52 * breath))
        )
    }
}

/// Sleek tactile status pill pairing a 3D orbital sphere with calm status copy (matches libraries.dev/orbs pill).
struct StudioOrbPill: View {
    let text: String
    let kind: StudioOrbKind
    let palette: StudioPalette
    var enabled: Bool = true
    var orbSize: CGFloat = 28
    var expandToFill: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            StudioOrbIndicator(kind: kind, palette: palette, size: orbSize, enabled: enabled)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: expandToFill ? .infinity : nil)
        .padding(.leading, expandToFill ? 10 : 12)
        .padding(.trailing, expandToFill ? 12 : 18)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(palette.surfaceElevated)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.hairlineStrong, lineWidth: 0.85)
                )
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.34 : 0.07), radius: 12, y: 4)
    }
}

/// Shimmering "Mechanic" pixel-mosaic loading canvas inspired by libraries.dev/img-fx.
/// Displays a calm mechanical square-cell matrix with radial edge vignette while scanning,
/// then dissolves cleanly to reveal the Space Lens Treemap, Duplicates, or Apps list.
struct StudioMosaicLoader: View {
    let statusText: String
    let orbKind: StudioOrbKind
    let palette: StudioPalette
    var enabled: Bool = true
    var cellSize: CGFloat = 18
    var showStatusPill: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var animate: Bool {
        enabled && !reduceMotion
    }

    var body: some View {
        ZStack {
            Group {
                if animate {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        mosaicCanvas(time: context.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    mosaicCanvas(time: 1.4)
                }
            }

            if showStatusPill {
                StudioOrbPill(
                    text: statusText,
                    kind: orbKind,
                    palette: palette,
                    enabled: enabled,
                    orbSize: 28
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func mosaicCanvas(time t: Double) -> some View {
        Canvas { ctx, sz in
            guard sz.width > 16 && sz.height > 16 else { return }
            let gap: CGFloat = max(2.0, cellSize * 0.14)
            let pitch = cellSize + gap
            let cols = max(1, Int(sz.width / pitch))
            let rows = max(1, Int(sz.height / pitch))
            let gridW = CGFloat(cols) * pitch - gap
            let gridH = CGFloat(rows) * pitch - gap
            let originX = (sz.width - gridW) * 0.5
            let originY = (sz.height - gridH) * 0.5
            let corner = max(1.5, cellSize * 0.12)

            // Quantized mechanical clock tick (~7.5 steps/sec gives authentic "Mechanic" digital stepping)
            let stepTick = floor(t * 7.5)
            let sweep = (t * 0.65).truncatingRemainder(dividingBy: 1.0)

            for r in 0..<rows {
                let ny = (Double(r) + 0.5) / Double(rows)
                for c in 0..<cols {
                    let nx = (Double(c) + 0.5) / Double(cols)

                    // Smooth radial vignette fading tiles softly toward outer perimeter (just like img-fx)
                    let dx = (nx - 0.5) * 2.0
                    let dy = (ny - 0.5) * 2.0
                    let distSq = dx * dx + dy * dy
                    let vignette = max(0.0, 1.0 - distSq * 0.72)
                    if vignette <= 0.03 { continue }

                    // Deterministic per-cell phase + stepped mechanical shimmer + subtle diagonal scan wave
                    let hash = sin(Double(c) * 12.9898 + Double(r) * 78.233) * 43758.5453
                    let cellPhase = hash - floor(hash)
                    let stepped = sin((stepTick * 0.55) + cellPhase * Double.pi * 2.0) * 0.5 + 0.5
                    let diagPos = (nx * 0.6 + ny * 0.4)
                    var waveDist = abs(diagPos - sweep)
                    waveDist = min(waveDist, 1.0 - waveDist)
                    let waveBoost = max(0.0, 1.0 - waveDist * 4.5) * 0.45

                    // Quantize luminance to 4 crisp mechanical tone levels
                    let rawLevel = min(1.0, (stepped * 0.62 + waveBoost) * vignette)
                    let quantLevel = floor(rawLevel * 4.0) / 4.0
                    if quantLevel <= 0.01 { continue }

                    let maxAlpha: Double = palette.isDark ? 0.14 : 0.11
                    let alpha = quantLevel * maxAlpha
                    let x = originX + CGFloat(c) * pitch
                    let y = originY + CGFloat(r) * pitch
                    let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)

                    let useOchre = (quantLevel >= 0.75 && cellPhase > 0.86)
                    let fill = useOchre ? palette.amber.opacity(alpha * 1.35) : palette.inkPrimary.opacity(alpha)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: corner), with: .color(fill))
                }
            }
        }
        .allowsHitTesting(false)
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

/// Per-tile "Mechanic" pixel-mosaic overlay for Space Lens Treemap blocks (libraries.dev/img-fx style).
/// Actively shimmers inside each block while scanning, then snaps cells away tile-by-tile (`reveal: 0 -> 1`)
/// to expose the crisp chalk-block / paper-cut treemap surface underneath — completely unmounted when settled (0% idle CPU).
struct StudioTileMosaicOverlay: View {
    let seed: Int
    let isActiveScanning: Bool
    let revealStart: Date?
    let revealDuration: Double
    let staggerDelay: Double
    let palette: StudioPalette
    let enabled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shouldRun = enabled && !reduceMotion && (isActiveScanning || revealStart != nil)
        if shouldRun {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let now = context.date
                let t = now.timeIntervalSinceReferenceDate
                let dissolve: Double = {
                    if isActiveScanning { return 0.12 }
                    guard let start = revealStart else { return 1.0 }
                    let elapsed = now.timeIntervalSince(start) - staggerDelay
                    if elapsed <= 0 { return 0.0 }
                    return min(1.0, elapsed / max(0.08, revealDuration))
                }()

                if dissolve < 0.999 {
                    tileMosaicCanvas(time: t, dissolve: dissolve)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func tileMosaicCanvas(time t: Double, dissolve: Double) -> some View {
        Canvas { ctx, sz in
            guard sz.width > 12 && sz.height > 12 else { return }
            let cellSize: CGFloat = sz.width > 180 ? 14 : (sz.width > 80 ? 11 : 8)
            let gap: CGFloat = max(1.5, cellSize * 0.14)
            let pitch = cellSize + gap
            let cols = max(1, Int(ceil(sz.width / pitch)))
            let rows = max(1, Int(ceil(sz.height / pitch)))
            let corner = max(1.0, cellSize * 0.14)

            let stepTick = floor(t * 9.0)
            let remain = 1.0 - dissolve
            let seedOffset = Double((seed &* 37) % 97) * 0.71

            for r in 0..<rows {
                let ny = Double(r) / Double(max(1, rows))
                for c in 0..<cols {
                    let nx = Double(c) / Double(max(1, cols))

                    // Deterministic per-cell reveal threshold (slight top-left -> bottom-right wave bias)
                    let h = sin(Double(c) * 12.9898 + Double(r) * 78.233 + seedOffset) * 43758.5453
                    let cellRand = h - floor(h)
                    let threshold = cellRand * 0.72 + (nx * 0.16 + ny * 0.12)
                    if threshold >= remain { continue }

                    // Stepped mechanical shimmer intensity while cell is still visible
                    let shimmer = sin(stepTick * 0.7 + cellRand * Double.pi * 2.0) * 0.5 + 0.5
                    let quant = (floor(shimmer * 3.0) + 1.0) / 4.0

                    // Soft edge fade as cell approaches its snap-off point
                    let edgeMargin = min(1.0, (remain - threshold) / 0.18)
                    let baseAlpha: Double = palette.isDark ? 0.24 : 0.18
                    let alpha = quant * baseAlpha * edgeMargin

                    let x = CGFloat(c) * pitch
                    let y = CGFloat(r) * pitch
                    let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)

                    // Alternate slightly darker & lighter matte cells so it feels machined inside each colored block
                    let isLightCell = cellRand > 0.48
                    let fillColor: Color = isLightCell
                        ? (palette.isDark ? palette.inkPrimary.opacity(alpha * 0.85) : Color.white.opacity(alpha * 1.45))
                        : Color.black.opacity(alpha * (palette.isDark ? 1.55 : 0.75))

                    ctx.fill(Path(roundedRect: rect, cornerRadius: corner), with: .color(fillColor))
                }
            }
        }
    }
}
