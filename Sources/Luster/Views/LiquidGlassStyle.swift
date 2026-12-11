import AppKit
import SwiftUI

/// Directional top-lit Liquid Glass surface matching Atelier Astra's signature design system.
struct LiquidGlassCard<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color
    let fillOpacity: Double
    let specularStrength: Double

    func body(content: Content) -> some View {
        content
            .background(
                shape
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(fillOpacity * 0.42),
                                Color.black.opacity(fillOpacity)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        shape
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.white.opacity(0.26 * specularStrength), location: 0.0),
                                        .init(color: tint.opacity(0.14 * specularStrength), location: 0.34),
                                        .init(color: Color.white.opacity(0.03 * specularStrength), location: 0.72),
                                        .init(color: tint.opacity(0.16 * specularStrength), location: 1.0)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.95
                            )
                    )
            )
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color = .white,
        fillOpacity: Double = 0.24,
        specularStrength: Double = 1.0
    ) -> some View {
        modifier(
            LiquidGlassCard(
                shape: shape,
                tint: tint,
                fillOpacity: fillOpacity,
                specularStrength: specularStrength
            )
        )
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
                // Sweeping radar sweep during active scan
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
                // Luminous Progress Arc (rotated -90° so zero gradient seam jump)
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

                // Orbiting Starlight Pearl
                Circle()
                    .fill(Color.white)
                    .frame(width: 8.5, height: 8.5)
                    .shadow(color: accent, radius: 7)
                    .offset(x: cos(pearlAngle) * radius, y: sin(pearlAngle) * radius)
            }
        }
    }
}

/// Official Atelier Astra ("Aa") small mark.
struct AtelierAstraMark: View {
    var size: CGFloat = 22

    var body: some View {
        Canvas { ctx, sz in
            let s = min(sz.width, sz.height) / 512.0
            let bgRect = CGRect(x: 0, y: 0, width: sz.width, height: sz.height)
            let cr = 96.0 * s
            let bgPath = Path(roundedRect: bgRect, cornerRadius: cr)

            ctx.fill(bgPath, with: .color(Color(red: 7.0 / 255.0, green: 11.0 / 255.0, blue: 18.0 / 255.0)))
            ctx.fill(
                bgPath,
                with: .radialGradient(
                    Gradient(colors: [
                        Color(red: 1.0, green: 180.0 / 255.0, blue: 94.0 / 255.0).opacity(0.30),
                        Color(red: 79.0 / 255.0, green: 86.0 / 255.0, blue: 136.0 / 255.0).opacity(0.18),
                        .clear
                    ]),
                    center: CGPoint(x: sz.width * 0.15, y: sz.height * 1.05),
                    startRadius: 0,
                    endRadius: sz.width * 0.95
                )
            )
            ctx.fill(
                bgPath,
                with: .radialGradient(
                    Gradient(colors: [
                        Color(red: 63.0 / 255.0, green: 242.0 / 255.0, blue: 1.0).opacity(0.14),
                        .clear
                    ]),
                    center: CGPoint(x: sz.width * 0.85, y: sz.height * 0.05),
                    startRadius: 0,
                    endRadius: sz.width * 0.80
                )
            )

            var inner = ctx
            inner.scaleBy(x: s, y: s)
            inner.translateBy(x: -32, y: -18)
            inner.scaleBy(x: 1.06, y: 1.06)

            var aPath = Path()
            aPath.move(to: CGPoint(x: 108, y: 392))
            aPath.addLine(to: CGPoint(x: 196, y: 124))
            aPath.addLine(to: CGPoint(x: 284, y: 392))
            inner.stroke(
                aPath,
                with: .color(Color(red: 196.0 / 255.0, green: 244.0 / 255.0, blue: 1.0)),
                style: StrokeStyle(lineWidth: 58, lineCap: .round, lineJoin: .round)
            )

            var star = Path()
            star.move(to: CGPoint(x: 196, y: 254))
            star.addQuadCurve(to: CGPoint(x: 236, y: 294), control: CGPoint(x: 204.8, y: 285.2))
            star.addQuadCurve(to: CGPoint(x: 196, y: 334), control: CGPoint(x: 204.8, y: 302.8))
            star.addQuadCurve(to: CGPoint(x: 156, y: 294), control: CGPoint(x: 187.2, y: 302.8))
            star.addQuadCurve(to: CGPoint(x: 196, y: 254), control: CGPoint(x: 187.2, y: 285.2))
            star.closeSubpath()
            inner.fill(star, with: .color(Color(red: 1.0, green: 180.0 / 255.0, blue: 94.0 / 255.0)))

            let holoCyan = Color(red: 63.0 / 255.0, green: 242.0 / 255.0, blue: 1.0)
            let circleRect = CGRect(x: 374 - 54, y: 338 - 54, width: 108, height: 108)
            inner.stroke(Path(ellipseIn: circleRect), with: .color(holoCyan), lineWidth: 47.6)

            var stem = Path()
            stem.move(to: CGPoint(x: 428, y: 266))
            stem.addLine(to: CGPoint(x: 428, y: 392))
            inner.stroke(stem, with: .color(holoCyan), style: StrokeStyle(lineWidth: 47.6, lineCap: .round))
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * (96.0 / 512.0), style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.65)
        )
    }
}
