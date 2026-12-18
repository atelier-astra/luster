import AppKit
import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import LusterCore
import SwiftUI

/// Visible live choreographed promo video recorder triggered only via `--record-promo <output.mp4>`.
/// Opens the real Luster window visibly on screen, walks smoothly through all v3.1.0 features,
/// and hardware-encodes a 1920x1080 30fps H.264 studio film directly via AVAssetWriter.
@MainActor
enum PromoRecorder {
    private static let width = 1920
    private static let height = 1080
    private static let fps: Int32 = 30

    static func runIfRequested(vm: LusterViewModel) -> Bool {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--record-promo"),
              args.indices.contains(idx + 1)
        else { return false }

        let outputURL = URL(fileURLWithPath: args[idx + 1])
        try? FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        Task { @MainActor in
            do {
                try await recordPromo(vm: vm, to: outputURL)
                print("✓ Recorded Luster promo video to \(outputURL.path)")
            } catch {
                fputs("PromoRecorder error: \(error.localizedDescription)\n", stderr)
            }
            NSApp.terminate(nil)
        }
        return true
    }

    private struct CaptionSpec {
        let eyebrow: String
        let headline: String
    }

    private static func recordPromo(vm: LusterViewModel, to outputURL: URL) async throws {
        // 1. Pre-warm all modules with real data from this Mac before rolling camera
        vm.prefs.isTranslucentGlass = false
        vm.prefs.subtleMotionEnabled = true
        vm.prefs.surfaceMode = .paper
        vm.isShowingSettings = false
        vm.isShowingCommandPalette = false
        vm.isSidebarCollapsed = false
        vm.selectedTab = .smartCare

        await vm.runSmartCareScan()
        await vm.runDevJunkScan()

        // Pick ~/projects (clean developer folders) for Space Lens demo, falling back to Home
        let home = FileManager.default.homeDirectoryForCurrentUser
        let projectsDir = home.appendingPathComponent("projects", isDirectory: true)
        let lensRoot = FileManager.default.fileExists(atPath: projectsDir.path) ? projectsDir : home
        await vm.scanSpaceLens(at: lensRoot, pushStack: false)
        let drillTarget: URL? = vm.spaceLens.nodes
            .first(where: { $0.isDirectory && $0.sizeBytes > 0 })
            .map { URL(fileURLWithPath: $0.path, isDirectory: true) }
        if let drillTarget {
            // Warm cache for instant silky drill-down during recording
            await vm.scanSpaceLens(at: drillTarget, pushStack: true)
            await vm.navigateSpaceLensBack()
        }

        await vm.runAppsScan()

        // Warm realistic telemetry readings (CPU, Memory, Network, Disk, Top Processes, Active Ports)
        let tel = SystemTelemetry()
        tel.primeBaselines()
        _ = tel.readTopProcesses(limit: 12, sortBy: .cpu)
        var cpuSamples: [Double] = []
        var netSamples: [Double] = []
        var diskSamples: [Double] = []
        var latestCPU = CPUSnapshot.empty
        var latestNet = NetworkSnapshot.empty
        var latestDisk = DiskIOSnapshot.empty

        for _ in 0..<8 {
            try? await Task.sleep(for: .milliseconds(120))
            if let snap = tel.readCPUSnapshot() {
                latestCPU = snap
                cpuSamples.append(snap.totalPercent)
            }
            if let net = tel.readNetworkSnapshot() {
                latestNet = net
                netSamples.append(net.totalBytesPerSec)
            }
            if let d = tel.readDiskIOSnapshot() {
                latestDisk = d
                diskSamples.append(d.totalBytesPerSec)
            }
        }
        vm.telemetry.cpu = latestCPU
        vm.telemetry.hasCPUReading = !cpuSamples.isEmpty
        if !cpuSamples.isEmpty {
            let avg = cpuSamples.reduce(0, +) / Double(cpuSamples.count)
            vm.telemetry.cpuHistory = (0..<36).map { i in
                if i >= 36 - cpuSamples.count {
                    return cpuSamples[i - (36 - cpuSamples.count)]
                }
                return max(4, min(92, avg + sin(Double(i) * 0.42) * 5.0))
            }
        }
        vm.telemetry.network = latestNet
        vm.telemetry.networkHistory = netSamples
        vm.telemetry.diskIO = latestDisk
        vm.telemetry.diskIOHistory = diskSamples
        vm.telemetry.memory = tel.readMemorySnapshot()
        vm.telemetry.storage = tel.readStorageOverview()
        vm.telemetry.battery = tel.readBatterySnapshot()
        vm.telemetry.thermal = tel.readThermalSeverity()
        vm.telemetry.topProcesses = tel.readTopProcesses(limit: 12, sortBy: .cpu)
        vm.telemetry.listeningPorts = tel.readListeningPorts()
        vm.telemetry.monitorLedgerTab = .cpu

        // Collapse Smart Care groups initially so Smart Care opens super clean, then expands smoothly
        for i in vm.cleanup.smartCareGroups.indices {
            vm.cleanup.smartCareGroups[i].isExpanded = false
        }

        // 2. Open a real visible centered Luster window so the user sees the recording live
        let winSize = NSSize(width: 1120, height: 700)
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(
            x: screenFrame.midX - winSize.width * 0.5,
            y: screenFrame.midY - winSize.height * 0.5
        )
        let window = NSWindow(
            contentRect: NSRect(origin: origin, size: winSize),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(red: 0.969, green: 0.957, blue: 0.929, alpha: 1)

        let host = NSHostingView(rootView: MainView(vm: vm).frame(width: winSize.width, height: winSize.height))
        host.frame = NSRect(origin: .zero, size: winSize)
        window.contentView = host
        for existing in NSApp.windows where existing !== window {
            existing.orderOut(nil)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(350))

        // 3. Configure Hardware H.264 AVAssetWriter (1920x1080 @ 30fps)
        try? FileManager.default.removeItem(at: outputURL)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: 30
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false
        let pixelAttrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: pixelAttrs
        )
        guard writer.canAdd(input) else {
            throw NSError(domain: "PromoRecorder", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot add AVAssetWriterInput"])
        }
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "PromoRecorder", code: 2)
        }
        writer.startSession(atSourceTime: .zero)

        let totalDuration: Double = 32.0
        let totalFrames = Int(totalDuration * Double(fps))

        // Track one-shot choreography triggers
        var didExpandSmartCare = false
        var didOpenSpaceLens = false
        var didDrillSpaceLens = false
        var didOpenDevJunk = false
        var didOpenMonitor = false
        var didSwitchToPorts = false
        var didFlipToBlackboard = false
        var didCollapseSidebar = false
        var didExpandSidebar = false
        var didOpenCommandPalette = false

        var darkBlend: CGFloat = 0.0
        var lastTickSecond = -1

        for frame in 0..<totalFrames {
            let t = Double(frame) / Double(fps)

            // Live choreography cues
            if t >= 4.4 && !didExpandSmartCare {
                didExpandSmartCare = true
                if let idx = vm.cleanup.smartCareGroups.firstIndex(where: { !$0.items.isEmpty }) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                        vm.cleanup.smartCareGroups[idx].isExpanded = true
                    }
                }
            }
            if t >= 7.6 && !didOpenSpaceLens {
                didOpenSpaceLens = true
                vm.selectedTab = .spaceLens
                vm.spaceLens.displayMode = .treemap
            }
            if t >= 10.6 && !didDrillSpaceLens {
                didDrillSpaceLens = true
                if let drillTarget {
                    Task { await vm.scanSpaceLens(at: drillTarget, pushStack: true) }
                }
            }
            if t >= 14.0 && !didOpenDevJunk {
                didOpenDevJunk = true
                vm.selectedTab = .devJunk
                if let devIdx = vm.cleanup.devJunkGroups.firstIndex(where: { !$0.items.isEmpty }) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                        vm.cleanup.devJunkGroups[devIdx].isExpanded = true
                    }
                }
            }
            if t >= 17.6 && !didOpenMonitor {
                didOpenMonitor = true
                vm.selectedTab = .monitor
                vm.telemetry.monitorLedgerTab = .cpu
            }
            if t >= 20.0 && !didSwitchToPorts {
                didSwitchToPorts = true
                vm.telemetry.monitorLedgerTab = .ports
            }
            if t >= 22.8 && !didFlipToBlackboard {
                didFlipToBlackboard = true
                vm.prefs.surfaceMode = .blackboard
                window.appearance = NSAppearance(named: .darkAqua)
                window.backgroundColor = NSColor(red: 0.090, green: 0.102, blue: 0.098, alpha: 1)
            }
            if t >= 24.6 && !didCollapseSidebar {
                didCollapseSidebar = true
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    vm.isSidebarCollapsed = true
                }
            }
            if t >= 26.0 && !didExpandSidebar {
                didExpandSidebar = true
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    vm.isSidebarCollapsed = false
                }
            }
            if t >= 26.8 && !didOpenCommandPalette {
                didOpenCommandPalette = true
                withAnimation(.easeOut(duration: 0.16)) {
                    vm.isShowingCommandPalette = true
                }
            }

            // Gently tick CPU telemetry once per second during Monitor scene so waveform feels alive
            let sec = Int(t)
            if t >= 17.6 && t < 28.5 && sec != lastTickSecond {
                lastTickSecond = sec
                if let snap = tel.readCPUSnapshot() {
                    vm.telemetry.cpu = snap
                    vm.telemetry.cpuHistory.append(snap.totalPercent)
                    if vm.telemetry.cpuHistory.count > 36 {
                        vm.telemetry.cpuHistory.removeFirst()
                    }
                }
            }

            // Smoothly transition studio background darkBlend (0 = Paper, 1 = Blackboard)
            let targetDark: CGFloat = (t >= 22.8) ? 1.0 : 0.0
            darkBlend += (targetDark - darkBlend) * 0.14

            // Let SwiftUI advance live animations & TimelineView for one real frame slice
            if t >= 2.2 && t < 29.0 {
                try? await Task.sleep(for: .milliseconds(26))
                host.layoutSubtreeIfNeeded()
            }

            let appImage: CGImage? = (t >= 2.1 && t <= 29.3) ? captureView(host) : nil

            while !input.isReadyForMoreMediaData {
                try? await Task.sleep(for: .milliseconds(4))
            }

            guard let pool = adaptor.pixelBufferPool else { continue }
            var pbOut: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOut)
            guard let pb = pbOut else { continue }

            renderStudioFrame(
                into: pb,
                time: t,
                darkBlend: darkBlend,
                appImage: appImage
            )

            let pts = CMTime(value: CMTimeValue(frame), timescale: fps)
            adaptor.append(pb, withPresentationTime: pts)
        }

        input.markAsFinished()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            writer.finishWriting { cont.resume() }
        }
        window.orderOut(nil)
    }

    private static func captureView(_ view: NSView) -> CGImage? {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.cgImage
    }

    private static func caption(for t: Double) -> CaptionSpec? {
        switch t {
        case 2.8..<7.5:
            return CaptionSpec(eyebrow: "01 / SMART CARE", headline: "Live Mac vitals, running-app guards & Trash-first cleanup")
        case 7.6..<13.9:
            return CaptionSpec(eyebrow: "02 / SPACE LENS", headline: "Click-to-drill Squarified Treemap with pixel-mosaic reveal")
        case 14.0..<17.5:
            return CaptionSpec(eyebrow: "03 / DEVELOPER JUNK", headline: "Docker Desktop, Ollama & HuggingFace LLMs, Xcode & build caches")
        case 17.6..<22.7:
            return CaptionSpec(eyebrow: "04 / LIVE MONITOR & ACTIVE PORTS", headline: "Mach CPU oscilloscope + native libproc TCP ports with one-click stop")
        case 22.8..<28.6:
            return CaptionSpec(eyebrow: "05 / ADAPTIVE STUDIO", headline: "Paper by day, Blackboard by night · Collapsible rail & ⌘K Palette")
        default:
            return nil
        }
    }

    private static func easeOutCubic(_ x: Double) -> CGFloat {
        let c = min(1.0, max(0.0, x))
        return CGFloat(1.0 - pow(1.0 - c, 3.0))
    }

    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }

    private static func renderStudioFrame(
        into pb: CVPixelBuffer,
        time t: Double,
        darkBlend: CGFloat,
        appImage: CGImage?
    ) {
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }

        let cs = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pb),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
            space: cs,
            bitmapInfo: bitmapInfo
        ) else { return }

        ctx.interpolationQuality = .high
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        // Flip to top-left origin for effortless layout math
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)

        // 1. Minimalist Studio Backdrop (smoothly blends Archival Cotton Paper <-> Matte Blackboard)
        let bgR = lerp(0.953, 0.067, darkBlend)
        let bgG = lerp(0.941, 0.078, darkBlend)
        let bgB = lerp(0.914, 0.075, darkBlend)
        ctx.setFillColor(red: bgR, green: bgG, blue: bgB, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Subtle architectural drafting hairline frame around 1920x1080 canvas
        let lineAlpha: CGFloat = lerp(0.09, 0.10, darkBlend)
        let lineGray: CGFloat = lerp(0.10, 0.94, darkBlend)
        ctx.setStrokeColor(red: lineGray, green: lineGray, blue: lineGray, alpha: lineAlpha)
        ctx.setLineWidth(1.0)
        ctx.stroke(CGRect(x: 36, y: 30, width: CGFloat(width) - 72, height: CGFloat(height) - 60))

        let inkColor = NSColor(
            red: lerp(0.10, 0.94, darkBlend),
            green: lerp(0.10, 0.925, darkBlend),
            blue: lerp(0.09, 0.89, darkBlend),
            alpha: 1.0
        )
        let mutedColor = NSColor(
            red: lerp(0.42, 0.62, darkBlend),
            green: lerp(0.40, 0.63, darkBlend),
            blue: lerp(0.36, 0.60, darkBlend),
            alpha: 1.0
        )
        let accentColor = NSColor(
            red: lerp(0.68, 0.90, darkBlend),
            green: lerp(0.49, 0.71, darkBlend),
            blue: lerp(0.14, 0.40, darkBlend),
            alpha: 1.0
        )

        // 2. Opening Title Card (0.0s -> 2.7s)
        if t < 2.8 {
            let fadeIn = easeOutCubic(t / 0.65)
            let fadeOut: CGFloat = t > 2.0 ? max(0, 1.0 - easeOutCubic((t - 2.0) / 0.75)) : 1.0
            let alpha = fadeIn * fadeOut

            if alpha > 0.01 {
                ctx.saveGState()
                ctx.setAlpha(alpha)
                drawLusterMark(
                    in: ctx,
                    center: CGPoint(x: CGFloat(width) * 0.5, y: 425),
                    radius: 42,
                    ringColor: inkColor,
                    gleamColor: accentColor,
                    progress: min(1.0, CGFloat(t / 0.9))
                )
                drawCenteredText(
                    "Luster",
                    y: 492,
                    font: NSFont(name: "Georgia", size: 78) ?? NSFont.systemFont(ofSize: 78),
                    color: inkColor,
                    in: ctx
                )
                drawCenteredText(
                    "Calm Mac care, built native.",
                    y: 590,
                    font: NSFont(name: "Georgia-Italic", size: 28) ?? NSFont.systemFont(ofSize: 28),
                    color: mutedColor,
                    in: ctx
                )
                drawCenteredText(
                    "VERSION 3.1  ·  MACOS 14+ UNIVERSAL  ·  ATELIER ASTRA",
                    y: 652,
                    font: NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold),
                    color: accentColor,
                    in: ctx
                )
                ctx.restoreGState()
            }
        }

        // 3. Live App Window Showcase (2.2s -> 29.2s)
        if let appImage, t >= 2.1 && t <= 29.3 {
            let enter = easeOutCubic((t - 2.1) / 0.75)
            let exit: CGFloat = t > 28.4 ? max(0, 1.0 - easeOutCubic((t - 28.4) / 0.85)) : 1.0
            let alpha = enter * exit
            let liftY: CGFloat = (1.0 - enter) * 28.0 + (1.0 - exit) * -18.0

            let winW: CGFloat = 1440
            let winH: CGFloat = 900
            let winRect = CGRect(
                x: (CGFloat(width) - winW) * 0.5,
                y: 58 + liftY,
                width: winW,
                height: winH
            )
            let cornerRadius: CGFloat = 14

            ctx.saveGState()
            ctx.setAlpha(alpha)

            // Realistic ambient window shadow
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: 18),
                blur: 42,
                color: CGColor(red: 0, green: 0, blue: 0, alpha: lerp(0.16, 0.52, darkBlend))
            )
            let windowPath = CGPath(roundedRect: winRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            ctx.setFillColor(red: bgR, green: bgG, blue: bgB, alpha: 1.0)
            ctx.addPath(windowPath)
            ctx.fillPath()
            ctx.restoreGState()

            // Clip & draw live Retina app image (unflip Y locally for CGImage)
            ctx.saveGState()
            ctx.addPath(windowPath)
            ctx.clip()
            ctx.translateBy(x: winRect.minX, y: winRect.maxY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(appImage, in: CGRect(x: 0, y: 0, width: winRect.width, height: winRect.height))
            ctx.restoreGState()

            // Crisp macOS traffic light dots in top-left window chrome
            let tlY = winRect.minY + 18
            let dots: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (winRect.minX + 20, 1.0, 0.373, 0.341),
                (winRect.minX + 41, 0.996, 0.737, 0.180),
                (winRect.minX + 62, 0.157, 0.784, 0.251)
            ]
            for (dx, r, g, b) in dots {
                ctx.setFillColor(red: r, green: g, blue: b, alpha: 0.95)
                ctx.fillEllipse(in: CGRect(x: dx - 6, y: tlY - 6, width: 12, height: 12))
            }

            // Crisp 1px window border
            ctx.setStrokeColor(red: lineGray, green: lineGray, blue: lineGray, alpha: lerp(0.18, 0.22, darkBlend))
            ctx.setLineWidth(1.0)
            ctx.addPath(windowPath)
            ctx.strokePath()

            // Bottom editorial scene caption
            if let cap = caption(for: t) {
                drawCenteredText(
                    cap.eyebrow,
                    y: 974,
                    font: NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold),
                    color: accentColor,
                    in: ctx
                )
                drawCenteredText(
                    cap.headline,
                    y: 996,
                    font: NSFont(name: "Georgia", size: 22) ?? NSFont.systemFont(ofSize: 22),
                    color: inkColor,
                    in: ctx
                )
            }

            ctx.restoreGState()
        }

        // 4. Closing End Card (28.7s -> 32.0s)
        if t >= 28.6 {
            let enter = easeOutCubic((t - 28.6) / 0.75)
            let tailFade: CGFloat = t > 31.1 ? max(0, 1.0 - easeOutCubic((t - 31.1) / 0.85)) : 1.0
            let alpha = enter * tailFade

            if alpha > 0.01 {
                ctx.saveGState()
                ctx.setAlpha(alpha)
                drawLusterMark(
                    in: ctx,
                    center: CGPoint(x: CGFloat(width) * 0.5, y: 365),
                    radius: 36,
                    ringColor: inkColor,
                    gleamColor: accentColor,
                    progress: 1.0
                )
                drawCenteredText(
                    "Luster 3.1",
                    y: 424,
                    font: NSFont(name: "Georgia", size: 68) ?? NSFont.systemFont(ofSize: 68),
                    color: inkColor,
                    in: ctx
                )
                drawCenteredText(
                    "Open-source macOS storage, dev & live port studio.",
                    y: 514,
                    font: NSFont(name: "Georgia-Italic", size: 24) ?? NSFont.systemFont(ofSize: 24),
                    color: mutedColor,
                    in: ctx
                )

                // Clean pill showing Homebrew install command
                let pillRect = CGRect(x: (CGFloat(width) - 660) * 0.5, y: 576, width: 660, height: 54)
                let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
                ctx.setFillColor(red: lineGray, green: lineGray, blue: lineGray, alpha: 0.07)
                ctx.addPath(pillPath)
                ctx.fillPath()
                ctx.setStrokeColor(red: lineGray, green: lineGray, blue: lineGray, alpha: 0.22)
                ctx.setLineWidth(1.0)
                ctx.addPath(pillPath)
                ctx.strokePath()

                drawCenteredText(
                    "brew install --cask atelier-astra/tap/luster",
                    y: 593,
                    font: NSFont.monospacedSystemFont(ofSize: 18, weight: .medium),
                    color: inkColor,
                    in: ctx
                )
                drawCenteredText(
                    "atelier-astra.github.io/luster   ·   github.com/atelier-astra/luster",
                    y: 662,
                    font: NSFont.monospacedSystemFont(ofSize: 14, weight: .medium),
                    color: accentColor,
                    in: ctx
                )
                ctx.restoreGState()
            }
        }
    }

    private static func drawLusterMark(
        in ctx: CGContext,
        center: CGPoint,
        radius: CGFloat,
        ringColor: NSColor,
        gleamColor: NSColor,
        progress: CGFloat
    ) {
        ctx.saveGState()
        // Open M2 storage ring (leaves gap at top-right for 4-point ochre gleam)
        let startAngle: CGFloat = -.pi * 0.02
        let fullSweep: CGFloat = .pi * 1.62
        let endAngle = startAngle + fullSweep * max(0.05, min(1.0, progress))
        ctx.setStrokeColor(ringColor.cgColor)
        ctx.setLineWidth(radius * 0.16)
        ctx.setLineCap(.round)
        ctx.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        ctx.strokePath()

        // 4-point Luster gleam star at top-right gap
        let gx = center.x + radius * 0.68
        let gy = center.y - radius * 0.68
        let rOut = radius * 0.44 * max(0.2, min(1.0, progress))
        let rIn = rOut * 0.26
        let star = CGMutablePath()
        for i in 0..<8 {
            let ang = CGFloat(i) * (.pi / 4.0) - .pi / 2.0
            let rr = (i % 2 == 0) ? rOut : rIn
            let pt = CGPoint(x: gx + cos(ang) * rr, y: gy + sin(ang) * rr)
            if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        ctx.setFillColor(gleamColor.cgColor)
        ctx.addPath(star)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func drawCenteredText(
        _ text: String,
        y: CGFloat,
        font: NSFont,
        color: NSColor,
        in ctx: CGContext
    ) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let size = attributed.size()
        let x = (CGFloat(width) - size.width) * 0.5

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        attributed.draw(at: NSPoint(x: x, y: y))
        NSGraphicsContext.restoreGraphicsState()
    }
}
