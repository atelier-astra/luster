import AppKit
import LusterCore
import SwiftUI

/// Tactile Paper & Blackboard design token system for Luster v3.
/// Replaces hazy dark-teal glassmorphism with two unified physical surfaces:
/// - **Matte Blackboard (Dark, Default):** Mineral chalkboard slate + warm chalk ink + pastel chalk accents.
/// - **Archival Drafting Paper (Light):** Warm cotton paper + deep charcoal ink + muted mineral accents.
struct StudioPalette: Sendable {
    let isDark: Bool

    let canvas: Color
    let sidebar: Color
    let surfaceElevated: Color
    let surfaceSubtle: Color
    let surfaceHover: Color
    let hairline: Color
    let hairlineStrong: Color

    let inkPrimary: Color
    let inkSecondary: Color
    let inkTertiary: Color

    let ctaFill: Color
    let ctaInk: Color

    let amber: Color
    let sage: Color
    let terracotta: Color
    let slate: Color
    let plum: Color

    var preferredColorScheme: ColorScheme {
        isDark ? .dark : .light
    }

    static let blackboard = StudioPalette(
        isDark: true,
        canvas: Color(red: 0.090, green: 0.102, blue: 0.098),          // #171A19
        sidebar: Color(red: 0.071, green: 0.082, blue: 0.078),         // #121514
        surfaceElevated: Color(red: 0.118, green: 0.133, blue: 0.125), // #1E2220
        surfaceSubtle: Color(red: 0.941, green: 0.925, blue: 0.890).opacity(0.042),
        surfaceHover: Color(red: 0.941, green: 0.925, blue: 0.890).opacity(0.068),
        hairline: Color(red: 0.941, green: 0.925, blue: 0.890).opacity(0.11),
        hairlineStrong: Color(red: 0.941, green: 0.925, blue: 0.890).opacity(0.24),
        inkPrimary: Color(red: 0.941, green: 0.925, blue: 0.890),      // #F0ECE3 warm chalk
        inkSecondary: Color(red: 0.608, green: 0.624, blue: 0.592),    // #9B9F97 chalk dust
        inkTertiary: Color(red: 0.424, green: 0.443, blue: 0.416),     // #6C716A
        ctaFill: Color(red: 0.941, green: 0.925, blue: 0.890),         // #F0ECE3 chalk block
        ctaInk: Color(red: 0.082, green: 0.094, blue: 0.090),          // #151817
        amber: Color(red: 0.898, green: 0.710, blue: 0.404),           // #E5B567 chalk ochre
        sage: Color(red: 0.525, green: 0.722, blue: 0.569),            // #86B891 sage chalk
        terracotta: Color(red: 0.875, green: 0.478, blue: 0.388),      // #DF7A63 terracotta chalk
        slate: Color(red: 0.529, green: 0.671, blue: 0.761),           // #87ABC2 slate chalk
        plum: Color(red: 0.718, green: 0.600, blue: 0.788)             // #B799C9 lavender chalk
    )

    static let paper = StudioPalette(
        isDark: false,
        canvas: Color(red: 0.969, green: 0.957, blue: 0.929),          // #F7F4ED archival cotton paper
        sidebar: Color(red: 0.937, green: 0.925, blue: 0.890),         // #EFECE3 warm linen rail
        surfaceElevated: Color(red: 0.988, green: 0.984, blue: 0.969), // #FCFBF7 crisp card sheet
        surfaceSubtle: Color(red: 0.102, green: 0.098, blue: 0.090).opacity(0.040),
        surfaceHover: Color(red: 0.102, green: 0.098, blue: 0.090).opacity(0.062),
        hairline: Color(red: 0.875, green: 0.851, blue: 0.800),        // #DFD9CC ruled ink
        hairlineStrong: Color(red: 0.765, green: 0.737, blue: 0.682),  // #C3BCAE
        inkPrimary: Color(red: 0.102, green: 0.098, blue: 0.090),      // #1A1917 charcoal ink
        inkSecondary: Color(red: 0.420, green: 0.396, blue: 0.361),    // #6B655C warm stone
        inkTertiary: Color(red: 0.588, green: 0.561, blue: 0.514),     // #968F83
        ctaFill: Color(red: 0.114, green: 0.110, blue: 0.102),         // #1D1C1A matte ink block
        ctaInk: Color(red: 0.969, green: 0.957, blue: 0.929),          // #F7F4ED
        amber: Color(red: 0.706, green: 0.510, blue: 0.165),           // #B4822A drafting ochre
        sage: Color(red: 0.267, green: 0.431, blue: 0.318),            // #446E51 forest sage
        terracotta: Color(red: 0.761, green: 0.322, blue: 0.212),      // #C25236 vermilion clay
        slate: Color(red: 0.302, green: 0.420, blue: 0.490),           // #4D6B7D drafting slate
        plum: Color(red: 0.478, green: 0.361, blue: 0.541)             // #7A5C8A mineral plum
    )

    static func resolve(_ mode: LusterSurfaceMode, systemScheme: ColorScheme) -> StudioPalette {
        switch mode {
        case .blackboard: .blackboard
        case .paper: .paper
        case .system: systemScheme == .dark ? .blackboard : .paper
        }
    }

    /// Muted architectural paper-cut / dusty chalk block fills for Space Lens Treemap & Storage Map.
    func treemapFill(index: Int) -> Color {
        if isDark {
            let swatches: [Color] = [
                Color(red: 0.165, green: 0.212, blue: 0.231), // dusty slate
                Color(red: 0.243, green: 0.212, blue: 0.149), // dusty ochre
                Color(red: 0.149, green: 0.216, blue: 0.169), // dusty sage
                Color(red: 0.243, green: 0.173, blue: 0.153), // dusty terracotta
                Color(red: 0.196, green: 0.192, blue: 0.173), // warm slate stone
                Color(red: 0.196, green: 0.169, blue: 0.227)  // dusty plum
            ]
            return swatches[abs(index) % swatches.count]
        } else {
            let swatches: [Color] = [
                Color(red: 0.659, green: 0.702, blue: 0.725), // muted slate paper
                Color(red: 0.831, green: 0.706, blue: 0.482), // warm ochre paper
                Color(red: 0.647, green: 0.729, blue: 0.620), // soft sage paper
                Color(red: 0.792, green: 0.580, blue: 0.494), // dusty terracotta paper
                Color(red: 0.808, green: 0.784, blue: 0.729), // warm stone paper
                Color(red: 0.745, green: 0.718, blue: 0.659)  // archival linen paper
            ]
            return swatches[abs(index) % swatches.count]
        }
    }

    func treemapBorder(index: Int) -> Color {
        isDark ? inkPrimary.opacity(0.14) : inkPrimary.opacity(0.10)
    }

    func barAccent(index: Int) -> Color {
        let accents = [slate, amber, sage, terracotta, plum, inkSecondary]
        return accents[abs(index) % accents.count]
    }
}

/// Extension-aware SF Symbols for Space Lens & Large Files scannability.
enum FileTypeIcon {
    static func symbol(for path: String, isDirectory: Bool, palette: StudioPalette) -> (icon: String, tint: Color) {
        if isDirectory { return ("folder", palette.inkSecondary) }
        let ext = (path as NSString).pathExtension.lowercased()
        switch ext {
        case "mp4", "mov", "mkv", "avi", "webm", "m4v":
            return ("film", palette.terracotta)
        case "zip", "dmg", "pkg", "mpkg", "tar", "gz", "xz", "7z", "rar", "iso":
            return ("archivebox", palette.amber)
        case "pdf", "doc", "docx", "pages", "rtf", "epub":
            return ("doc.richtext", palette.slate)
        case "png", "jpg", "jpeg", "heic", "webp", "gif", "tiff", "psd", "svg":
            return ("photo", palette.sage)
        case "mp3", "wav", "flac", "aac", "m4a":
            return ("waveform", palette.plum)
        case "hprof", "crash", "ips", "log", "diag":
            return ("waveform.path.ecg", palette.terracotta)
        case "swift", "py", "ts", "tsx", "js", "rs", "go", "c", "cpp", "json", "yaml", "yml":
            return ("chevron.left.forwardslash.chevron.right", palette.slate)
        case "app":
            return ("app", palette.slate)
        default:
            return ("doc", palette.inkSecondary)
        }
    }
}

/// Tactile press-scale & subtle brightness micro-interaction for matte ink/chalk controls.
struct StudioTactileButtonStyle: ButtonStyle {
    var scaleAmount: CGFloat = 0.982

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, scaleAmount: scaleAmount)
    }

    private struct Content: View {
        let configuration: Configuration
        let scaleAmount: CGFloat
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .opacity(configuration.isPressed ? 0.86 : (isHovered ? 0.94 : 1.0))
                .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
                .animation(.spring(response: 0.18, dampingFraction: 0.80), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}

/// Subtle hairline row hover background (flat ledger row — zero nested card borders!).
struct StudioLedgerRowModifier: ViewModifier {
    let palette: StudioPalette
    let isSelected: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                Rectangle()
                    .fill(
                        isSelected
                            ? palette.surfaceHover
                            : (isHovered ? palette.surfaceSubtle : Color.clear)
                    )
            )
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.10)) {
                    isHovered = hovering
                }
            }
    }
}

extension View {
    func studioLedgerRow(palette: StudioPalette, isSelected: Bool = false) -> some View {
        modifier(StudioLedgerRowModifier(palette: palette, isSelected: isSelected))
    }
}

/// Ultra-lightweight procedural mineral/paper grain overlay (renders once on Retina, 0% idle CPU).
struct StudioGrainOverlay: View {
    let isDark: Bool

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
            var seed: UInt64 = isDark ? 0x517C_C1B7_2722_0A95 : 0x9E37_79B9_7F4A_7C15
            @inline(__always) func nextRand() -> UInt64 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return seed
            }

            let dotCount = Int(min(2_600, (size.width * size.height) / 360))
            let lightSpeck = isDark
                ? Color(red: 0.95, green: 0.93, blue: 0.89).opacity(0.026)
                : Color(red: 0.18, green: 0.16, blue: 0.13).opacity(0.022)
            let darkSpeck = isDark
                ? Color.black.opacity(0.055)
                : Color(red: 0.45, green: 0.40, blue: 0.33).opacity(0.024)

            for i in 0..<dotCount {
                let rx = Double(nextRand() >> 32) / Double(UInt32.max)
                let ry = Double(nextRand() >> 32) / Double(UInt32.max)
                let x = CGFloat(rx) * size.width
                let y = CGFloat(ry) * size.height
                let side: CGFloat = (i & 3) == 0 ? 1.5 : 1.0
                ctx.fill(
                    Path(CGRect(x: x, y: y, width: side, height: side)),
                    with: .color((i & 1) == 0 ? lightSpeck : darkSpeck)
                )
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

/// Minimal Luster open-ring + four-point gleam brand mark (matches M2 Dock icon & Menu Bar emblem).
struct StudioLusterMark: View {
    var size: CGFloat = 18
    let color: Color
    var gleamColor: Color? = nil

    var body: some View {
        Canvas { ctx, sz in
            let s = min(sz.width, sz.height)
            let ringR = s * 0.37
            let lineW = max(1.35, s * 0.095)
            // Optical offset slightly down-left so the upper-right star visually centers the mark
            let optCenter = CGPoint(x: sz.width * 0.5 - ringR * 0.05, y: sz.height * 0.5 + ringR * 0.05)

            // Open 3/4 circle arc (in Y-down SwiftUI coordinates: +16° -> +256° sweeps bottom-left, leaving upper-right open)
            var arc = Path()
            arc.addArc(
                center: optCenter,
                radius: ringR,
                startAngle: .degrees(16),
                endAngle: .degrees(256),
                clockwise: false
            )
            ctx.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: lineW, lineCap: .round))

            // Four-point Luster gleam nestled in the cleared upper-right gap (-44° in Y-down coordinates)
            let starAngle = -44.0 * Double.pi / 180.0
            let sx = optCenter.x + CGFloat(cos(starAngle)) * (ringR * 1.04)
            let sy = optCenter.y + CGFloat(sin(starAngle)) * (ringR * 1.04)
            let outerR = ringR * 0.47
            let ctrl = outerR * 0.27 * 0.44

            var star = Path()
            star.move(to: CGPoint(x: sx, y: sy - outerR))
            star.addQuadCurve(to: CGPoint(x: sx + outerR, y: sy), control: CGPoint(x: sx + ctrl, y: sy - ctrl))
            star.addQuadCurve(to: CGPoint(x: sx, y: sy + outerR), control: CGPoint(x: sx + ctrl, y: sy + ctrl))
            star.addQuadCurve(to: CGPoint(x: sx - outerR, y: sy), control: CGPoint(x: sx - ctrl, y: sy + ctrl))
            star.addQuadCurve(to: CGPoint(x: sx, y: sy - outerR), control: CGPoint(x: sx - ctrl, y: sy - ctrl))
            star.closeSubpath()

            ctx.fill(star, with: .color(gleamColor ?? color))
        }
        .frame(width: size, height: size)
    }
}

/// Custom Retina macOS Menu Bar template icon matching Luster's open-ring + four-point gleam logo.
@MainActor
enum LusterMenuBarIcon {
    static let templateImage: NSImage = {
        let pt: CGFloat = 15
        let img = NSImage(size: NSSize(width: pt, height: pt), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let s = min(rect.width, rect.height)
            let ringR = s * 0.36
            let lineW: CGFloat = 1.65
            let optCenter = CGPoint(x: rect.midX - ringR * 0.05, y: rect.midY - ringR * 0.05)

            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(lineW)
            ctx.setLineCap(.round)
            ctx.addArc(
                center: optCenter,
                radius: ringR,
                startAngle: 104 * .pi / 180,
                endAngle: -16 * .pi / 180,
                clockwise: false
            )
            ctx.strokePath()

            let starAngle: CGFloat = 44 * .pi / 180
            let sx = optCenter.x + cos(starAngle) * (ringR * 1.04)
            let sy = optCenter.y + sin(starAngle) * (ringR * 1.04)
            let outerR = ringR * 0.48
            let ctrl = outerR * 0.27 * 0.44

            let star = CGMutablePath()
            star.move(to: CGPoint(x: sx, y: sy + outerR))
            star.addQuadCurve(to: CGPoint(x: sx + outerR, y: sy), control: CGPoint(x: sx + ctrl, y: sy + ctrl))
            star.addQuadCurve(to: CGPoint(x: sx, y: sy - outerR), control: CGPoint(x: sx + ctrl, y: sy - ctrl))
            star.addQuadCurve(to: CGPoint(x: sx - outerR, y: sy), control: CGPoint(x: sx - ctrl, y: sy - ctrl))
            star.addQuadCurve(to: CGPoint(x: sx, y: sy + outerR), control: CGPoint(x: sx - ctrl, y: sy + ctrl))
            star.closeSubpath()

            ctx.addPath(star)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillPath()
            return true
        }
        img.isTemplate = true
        return img
    }()
}

/// Crisp flat ink/chalk bordered stamp badge (`SAFE`, `DEAD`, `ORPHAN`, `IDLE 45D`, `RUNNING`).
struct StudioStampBadge: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
            .tracking(0.5)
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(tint.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(tint.opacity(0.45), lineWidth: 0.75)
                    )
            )
    }
}

/// Minimalist square ink/chalk checkbox (clean drafting ledger style).
struct StudioCheckbox: View {
    enum CheckState { case unchecked, partial, checked }
    let state: CheckState
    let palette: StudioPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(state == .unchecked ? Color.clear : palette.ctaFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .strokeBorder(
                                state == .unchecked ? palette.hairlineStrong : palette.ctaFill,
                                lineWidth: 1.0
                            )
                    )
                    .frame(width: 15, height: 15)

                if state == .checked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(palette.ctaInk)
                } else if state == .partial {
                    Rectangle()
                        .fill(palette.ctaInk)
                        .frame(width: 7.5, height: 1.6)
                }
            }
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Full-width precision horizontal drafting tick-mark ruler with segmented chalk/mineral proportional bar.
struct DraftingRulerMeter: View {
    struct Segment: Identifiable {
        let id: String
        let fraction: Double
        let color: Color
    }

    let segments: [Segment]
    let palette: StudioPalette
    var isScanning: Bool = false
    var tickCount: Int = 56

    @State private var scanPhase: CGFloat = -0.25

    var body: some View {
        VStack(spacing: 4) {
            // Precision tick-mark drafting scale
            Canvas { ctx, size in
                guard tickCount > 1 else { return }
                let step = size.width / CGFloat(tickCount)
                for i in 0...tickCount {
                    let x = CGFloat(i) * step
                    let isMajor = i % 8 == 0
                    let h: CGFloat = isMajor ? 8 : 4.5
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: size.height - h))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(
                        path,
                        with: .color(palette.inkPrimary.opacity(isMajor ? 0.30 : 0.13)),
                        style: StrokeStyle(lineWidth: isMajor ? 1.0 : 0.7)
                    )
                }
            }
            .frame(height: 9)

            // Segmented pastel-chalk / mineral-ink bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(palette.surfaceSubtle)
                        .overlay(
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.7)
                        )

                    if isScanning {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(palette.amber.opacity(0.75))
                            .frame(width: geo.size.width * 0.24)
                            .offset(x: scanPhase * geo.size.width)
                            .onAppear {
                                scanPhase = -0.24
                                withAnimation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true)) {
                                    scanPhase = 0.76
                                }
                            }
                    } else {
                        HStack(spacing: 1.5) {
                            ForEach(segments) { seg in
                                if seg.fraction > 0.002 {
                                    Rectangle()
                                        .fill(seg.color)
                                        .frame(width: max(3, geo.size.width * CGFloat(min(1.0, seg.fraction)) - 1.5))
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                    }
                }
            }
            .frame(height: 8.5)
        }
    }
}

/// Joined ink/chalk-bordered segmented control (matches Render 3 `List | Treemap | Duplicates`).
struct StudioSegmentedControl<Item: Identifiable & Hashable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String
    let palette: StudioPalette
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                let active = selection == item
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selection = item
                    }
                } label: {
                    Text(title(item))
                        .font(.system(size: compact ? 10.5 : 11.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? palette.ctaInk : palette.inkSecondary)
                        .padding(.horizontal, compact ? 10 : 13)
                        .padding(.vertical, compact ? 4.5 : 5.5)
                        .background(active ? palette.ctaFill : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if idx < items.count - 1 {
                    Rectangle()
                        .fill(palette.hairlineStrong)
                        .frame(width: 0.75)
                }
            }
        }
        .background(palette.surfaceElevated.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(palette.hairlineStrong, lineWidth: 0.85)
        )
        .fixedSize(horizontal: true, vertical: true)
    }
}

/// Native macOS behind-window frosted glass backdrop for Luster's optional Translucent Surface mode.
struct StudioVisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let isDark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = material
        view.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.material = material
        nsView.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    }
}

/// Precision Paper & Blackboard drafting slider with hairline ticks, ochre fill, and live percentage readout.
struct StudioDraftingSlider: View {
    let title: String
    @Binding var value: Double
    let palette: StudioPalette
    var defaultValue: Double = 0.40
    var leadingLabel: String = "MATTE"
    var trailingLabel: String = "FROSTED"
    var compact: Bool = false

    @State private var isDragging = false

    private var clamped: Double {
        min(1.0, max(0.0, value))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.system(size: compact ? 11 : 11.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)

                Spacer()

                if abs(clamped - defaultValue) > 0.015 {
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            value = defaultValue
                        }
                    } label: {
                        Text("Reset")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Reset to \(Int((defaultValue * 100).rounded()))%")
                }

                Text("\(Int((clamped * 100).rounded()))%")
                    .font(.system(size: compact ? 10.5 : 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)
                    .frame(minWidth: 34, alignment: .trailing)
            }

            GeometryReader { geo in
                let thumbDiameter: CGFloat = compact ? 12 : 13.5
                let usableWidth = max(1, geo.size.width - thumbDiameter)
                let fillWidth = thumbDiameter * 0.5 + usableWidth * CGFloat(clamped)
                let thumbX = usableWidth * CGFloat(clamped)

                ZStack(alignment: .leading) {
                    // Subtle hairline scale ticks beneath the track
                    Canvas { ctx, sz in
                        let ticks = 10
                        for i in 0...ticks {
                            let frac = CGFloat(i) / CGFloat(ticks)
                            let x = thumbDiameter * 0.5 + usableWidth * frac
                            let major = (i == 0 || i == 4 || i == 10)
                            let tickH: CGFloat = major ? 5.5 : 3.5
                            var p = Path()
                            p.move(to: CGPoint(x: x, y: sz.height - tickH))
                            p.addLine(to: CGPoint(x: x, y: sz.height))
                            ctx.stroke(
                                p,
                                with: .color(palette.inkPrimary.opacity(major ? 0.26 : 0.12)),
                                style: StrokeStyle(lineWidth: major ? 0.9 : 0.7)
                            )
                        }
                    }
                    .frame(height: compact ? 20 : 22)

                    // Recessed track + active warm ochre fill
                    Capsule(style: .continuous)
                        .fill(palette.hairline)
                        .frame(height: 3)
                        .offset(y: -2)

                    Capsule(style: .continuous)
                        .fill(palette.amber)
                        .frame(width: max(3, fillWidth), height: 3)
                        .offset(y: -2)

                    // Tactile matte knob
                    Circle()
                        .fill(palette.surfaceElevated)
                        .frame(width: thumbDiameter, height: thumbDiameter)
                        .overlay(
                            Circle()
                                .strokeBorder(isDragging ? palette.amber : palette.inkPrimary, lineWidth: 1.5)
                        )
                        .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.16), radius: 3, y: 1)
                        .scaleEffect(isDragging ? 1.12 : 1.0)
                        .offset(x: thumbX, y: -2)
                        .animation(.easeOut(duration: 0.10), value: isDragging)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            isDragging = true
                            let raw = (drag.location.x - thumbDiameter * 0.5) / usableWidth
                            let quantized = (min(1.0, max(0.0, Double(raw))) * 50.0).rounded() / 50.0
                            if quantized != value {
                                value = quantized
                            }
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
            }
            .frame(height: compact ? 20 : 22)

            if !compact {
                HStack {
                    Text(leadingLabel)
                    Spacer()
                    Text(trailingLabel)
                }
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .tracking(0.9)
                .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 8 : 10)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(palette.surfaceSubtle)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
        )
    }
}
