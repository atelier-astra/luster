import AppKit
import SwiftUI

/// Theme-independent semantic status palette so caution, healthy, and destructive signals
/// stay immediately legible across Atelier Astra, Kyoto Slate, Alpine Dawn, Nordic Frost, and Midnight Cedar.
enum LusterSemantic {
    static let emerald = Color(red: 0.35, green: 0.90, blue: 0.65)
    static let amber = Color(red: 1.0, green: 0.74, blue: 0.36)
    static let coral = Color(red: 1.0, green: 0.44, blue: 0.48)
    static let sky = Color(red: 0.48, green: 0.80, blue: 1.0)
    static let violet = Color(red: 0.70, green: 0.60, blue: 1.0)
}

/// Extension-aware SF Symbols & semantic tints for Space Lens & Large Files scannability.
enum FileTypeIcon {
    static func symbol(for path: String, isDirectory: Bool) -> (icon: String, tint: Color?) {
        if isDirectory { return ("folder.fill", nil) }
        let ext = (path as NSString).pathExtension.lowercased()
        switch ext {
        case "mp4", "mov", "mkv", "avi", "webm", "m4v":
            return ("film.fill", Color(red: 1.0, green: 0.52, blue: 0.68))
        case "zip", "dmg", "pkg", "mpkg", "tar", "gz", "xz", "7z", "rar", "iso":
            return ("archivebox.fill", LusterSemantic.amber)
        case "pdf", "doc", "docx", "pages", "rtf", "epub":
            return ("doc.richtext.fill", LusterSemantic.sky)
        case "png", "jpg", "jpeg", "heic", "webp", "gif", "tiff", "psd", "svg":
            return ("photo.fill", LusterSemantic.emerald)
        case "mp3", "wav", "flac", "aac", "m4a":
            return ("waveform", LusterSemantic.violet)
        case "hprof", "crash", "ips", "log", "diag":
            return ("waveform.path.ecg", LusterSemantic.coral)
        case "swift", "py", "ts", "tsx", "js", "rs", "go", "c", "cpp", "json", "yaml", "yml":
            return ("chevron.left.forwardslash.chevron.right", LusterSemantic.sky)
        case "app":
            return ("app.fill", LusterSemantic.sky)
        default:
            return ("doc.fill", nil)
        }
    }
}

/// Tactile press-scale & hover brightness button style for primary CTAs and glass controls.
struct LusterTactileButtonStyle: ButtonStyle {
    var scaleAmount: CGFloat = 0.972

    func makeBody(configuration: Configuration) -> some View {
        LusterTactileButtonContent(configuration: configuration, scaleAmount: scaleAmount)
    }

    private struct LusterTactileButtonContent: View {
        let configuration: Configuration
        let scaleAmount: CGFloat
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .brightness(configuration.isPressed ? -0.03 : (isHovered ? 0.05 : 0))
                .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.76), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.14), value: isHovered)
                .onHover { hovering in
                    isHovered = hovering
                }
        }
    }
}

/// Directional top-lit Liquid Glass surface with optical top specular meniscus and floating elevation shadow.
struct LiquidGlassCard<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color
    let fillOpacity: Double
    let specularStrength: Double
    let elevated: Bool

    func body(content: Content) -> some View {
        content
            .background(
                shape
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(fillOpacity * 0.46), location: 0.0),
                                .init(color: Color.white.opacity(fillOpacity * 0.14), location: 0.18),
                                .init(color: Color.black.opacity(fillOpacity * 0.94), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        // Crisp directional specular rim + luminous top meniscus
                        shape
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.white.opacity(0.32 * specularStrength), location: 0.0),
                                        .init(color: tint.opacity(0.18 * specularStrength), location: 0.30),
                                        .init(color: Color.white.opacity(0.035 * specularStrength), location: 0.72),
                                        .init(color: tint.opacity(0.18 * specularStrength), location: 1.0)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.95
                            )
                    )
                    .shadow(
                        color: elevated ? Color.black.opacity(0.26) : .clear,
                        radius: elevated ? 16 : 0,
                        y: elevated ? 7 : 0
                    )
            )
    }
}

/// Subtle glass hover highlight modifier for interactive macOS list rows and cards.
struct GlassRowHoverModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isHighlighted: Bool
    let accent: Color
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        isHighlighted
                            ? accent.opacity(0.17)
                            : Color.white.opacity(isHovered ? 0.075 : 0.04)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                isHighlighted
                                    ? accent.opacity(0.55)
                                    : Color.white.opacity(isHovered ? 0.18 : 0.07),
                                lineWidth: 0.75
                            )
                    )
            )
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.14)) {
                    isHovered = hovering
                }
            }
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color = .white,
        fillOpacity: Double = 0.24,
        specularStrength: Double = 1.0,
        elevated: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassCard(
                shape: shape,
                tint: tint,
                fillOpacity: fillOpacity,
                specularStrength: specularStrength,
                elevated: elevated
            )
        )
    }

    func glassRowSurface(
        cornerRadius: CGFloat = 13,
        isHighlighted: Bool = false,
        accent: Color = .white
    ) -> some View {
        modifier(GlassRowHoverModifier(cornerRadius: cornerRadius, isHighlighted: isHighlighted, accent: accent))
    }
}

/// Behind-window macOS visual effect blur for translucent glass mode.
struct DesktopBlurBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
    }
}

/// Swiss Horology radial progress gauge with 60 precision ticks, luminous arc, and orbiting starlight pearl.
struct HorologyGaugeRing: View {
    let progress: Double // 0...1
    let accent: Color
    let secondaryAccent: Color
    let diameter: CGFloat
    var isScanning: Bool = false

    @State private var scanAngle: Double = 0

    var body: some View {
        let clamped = max(0.02, min(1.0, progress))
        let radius = diameter / 2.0
        let pearlAngle = -Double.pi / 2.0 + clamped * Double.pi * 2.0

        ZStack {
            // 60 Horological Ticks
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                for i in 0..<60 {
                    let ang = (Double(i) / 60.0) * Double.pi * 2.0 - Double.pi / 2.0
                    let isMajor = i % 5 == 0
                    let outerR = radius + 8
                    let innerR = outerR - (isMajor ? 6.5 : 3.2)
                    var path = Path()
                    path.move(to: CGPoint(x: center.x + cos(ang) * innerR, y: center.y + sin(ang) * innerR))
                    path.addLine(to: CGPoint(x: center.x + cos(ang) * outerR, y: center.y + sin(ang) * outerR))
                    ctx.stroke(
                        path,
                        with: .color(Color.white.opacity(isMajor ? 0.30 : 0.11)),
                        style: StrokeStyle(lineWidth: isMajor ? 1.15 : 0.7, lineCap: .round)
                    )
                }
            }
            .frame(width: diameter + 22, height: diameter + 22)

            // Base Track
            Circle()
                .stroke(Color.white.opacity(0.09), lineWidth: 5.5)
                .frame(width: diameter, height: diameter)

            if isScanning {
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [accent.opacity(0.05), accent, Color.white]),
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(105)
                        ),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .frame(width: diameter, height: diameter)
                    .rotationEffect(.degrees(scanAngle - 90))
                    .shadow(color: accent.opacity(0.8), radius: 8)
                    .onAppear {
                        scanAngle = 0
                        withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                            scanAngle = 360
                        }
                    }
            } else {
                Circle()
                    .trim(from: 0, to: clamped)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [secondaryAccent.opacity(0.85), accent, Color.white]),
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(max(24, clamped * 360.0))
                        ),
                        style: StrokeStyle(lineWidth: 5.8, lineCap: .round)
                    )
                    .frame(width: diameter, height: diameter)
                    .rotationEffect(.degrees(-90))
                    .shadow(color: accent.opacity(0.75), radius: 8)

                Circle()
                    .fill(Color.white)
                    .frame(width: 8.5, height: 8.5)
                    .shadow(color: accent, radius: 7)
                    .offset(x: cos(pearlAngle) * radius, y: sin(pearlAngle) * radius)
            }
        }
    }
}

/// Quiet, settled horological Luster emblem (open vector hairline ring + four-point star, theme-adapted).
struct LusterMark: View {
    var size: CGFloat = 20
    var accent: Color = .white

    var body: some View {
        Canvas { ctx, sz in
            let s = min(sz.width, sz.height)
            let center = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let ringR = s * 0.43

            // Subtle hairline bezel ring
            let ringRect = CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)
            ctx.stroke(
                Path(ellipseIn: ringRect),
                with: .color(Color.white.opacity(0.18)),
                style: StrokeStyle(lineWidth: max(0.85, s * 0.042))
            )

            // Quiet luminous sweep arc (echoes the Swiss Horology dial & App Icon)
            var arc = Path()
            arc.addArc(
                center: center,
                radius: ringR,
                startAngle: .degrees(-120),
                endAngle: .degrees(105),
                clockwise: false
            )
            ctx.stroke(
                arc,
                with: .linearGradient(
                    Gradient(colors: [accent.opacity(0.10), accent.opacity(0.78), Color.white.opacity(0.72)]),
                    startPoint: CGPoint(x: center.x - ringR, y: center.y - ringR),
                    endPoint: CGPoint(x: center.x + ringR, y: center.y + ringR)
                ),
                style: StrokeStyle(lineWidth: max(1.0, s * 0.055), lineCap: .round)
            )

            // Four subtle cardinal micro-ticks
            for i in 0..<4 {
                let ang = CGFloat(i) * (.pi / 2.0)
                let r1 = ringR - s * 0.07
                let r2 = ringR - s * 0.015
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + cos(ang) * r1, y: center.y + sin(ang) * r1))
                tick.addLine(to: CGPoint(x: center.x + cos(ang) * r2, y: center.y + sin(ang) * r2))
                ctx.stroke(
                    tick,
                    with: .color(Color.white.opacity(0.28)),
                    style: StrokeStyle(lineWidth: max(0.7, s * 0.032), lineCap: .round)
                )
            }

            // Delicate central four-point luster star
            let starR = s * 0.255
            let innerR = s * 0.062
            var star = Path()
            star.move(to: CGPoint(x: center.x, y: center.y - starR))
            star.addQuadCurve(to: CGPoint(x: center.x + starR, y: center.y), control: CGPoint(x: center.x + innerR, y: center.y - innerR))
            star.addQuadCurve(to: CGPoint(x: center.x, y: center.y + starR), control: CGPoint(x: center.x + innerR, y: center.y + innerR))
            star.addQuadCurve(to: CGPoint(x: center.x - starR, y: center.y), control: CGPoint(x: center.x - innerR, y: center.y + innerR))
            star.addQuadCurve(to: CGPoint(x: center.x, y: center.y - starR), control: CGPoint(x: center.x - innerR, y: center.y - innerR))
            star.closeSubpath()

            ctx.fill(
                star,
                with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.94), accent.opacity(0.82)]),
                    startPoint: CGPoint(x: center.x, y: center.y - starR),
                    endPoint: CGPoint(x: center.x, y: center.y + starR)
                )
            )
        }
        .frame(width: size, height: size)
    }
}
