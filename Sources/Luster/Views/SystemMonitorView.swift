import AppKit
import LusterCore
import SwiftUI

/// Live Darwin/Mach/IOKit System Telemetry (CPU w/ horological grid, Memory stacked composition bar,
/// Network & Disk I/O, APFS Storage, Top Processes w/ app icons) + Real Maintenance & APFS Snapshots Timeline.
struct SystemMonitorView: View {
    let vm: LusterViewModel
    @Namespace private var procSortNamespace

    private var theme: LusterThemeID { vm.prefs.themeID }

    private var pressureColor: Color {
        switch vm.telemetry.memory.pressureLevel {
        case .normal: LusterSemantic.emerald
        case .warn: LusterSemantic.amber
        case .critical: LusterSemantic.coral
        }
    }

    private var thermalColor: Color {
        switch vm.telemetry.thermal {
        case .nominal: LusterSemantic.emerald
        case .fair: LusterSemantic.amber
        case .serious: Color(red: 1.0, green: 0.52, blue: 0.34)
        case .critical: LusterSemantic.coral
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            // Top Row: 3 Horological Glass Telemetry Cards (CPU, Memory, Storage & Hardware)
            HStack(spacing: 12) {
                cpuCard
                memoryCard
                hardwareCard
            }
            .frame(height: 222)

            // Middle Row: Compact Live Network & Disk I/O Throughput Strip
            HStack(spacing: 12) {
                throughputCard(
                    title: "NETWORK I/O",
                    primaryLabel: "↓ " + ByteFormat.rate(vm.telemetry.network.downloadBytesPerSec),
                    secondaryLabel: "↑ " + ByteFormat.rate(vm.telemetry.network.uploadBytesPerSec),
                    samples: vm.telemetry.networkHistory,
                    tint: LusterSemantic.sky,
                    icon: "network"
                )
                throughputCard(
                    title: "DISK I/O",
                    primaryLabel: "R " + ByteFormat.rate(vm.telemetry.diskIO.readBytesPerSec),
                    secondaryLabel: "W " + ByteFormat.rate(vm.telemetry.diskIO.writeBytesPerSec),
                    samples: vm.telemetry.diskIOHistory,
                    tint: LusterSemantic.amber,
                    icon: "internaldrive"
                )
            }
            .frame(height: 58)

            // Bottom Row: Live Top Processes + Quick Maintenance
            HStack(spacing: 12) {
                topProcessesCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                maintenanceCard
                    .frame(width: 344)
                    .frame(maxHeight: .infinity)
            }
        }
        .onAppear {
            Task { await vm.telemetry.refreshTopProcessesNow() }
        }
        .sheet(isPresented: Bindable(vm.telemetry).showSnapshotsSheet) {
            apfsSnapshotsSheet
        }
    }

    // MARK: - Live Network / Disk Throughput Strip Card

    private func throughputCard(
        title: String,
        primaryLabel: String,
        secondaryLabel: String,
        samples: [Double],
        tint: Color,
        icon: String
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(tint.opacity(0.14)))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(tint.opacity(0.85))
                HStack(spacing: 10) {
                    Text(primaryLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                    Text(secondaryLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.62))
                }
            }

            Spacer(minLength: 8)

            Canvas { ctx, size in
                guard samples.count >= 2 else { return }
                let maxVal = max(10_000.0, samples.max() ?? 10_000.0)
                let maxCount = 24
                let stepX = size.width / CGFloat(max(1, maxCount - 1))
                let startX = size.width - CGFloat(samples.count - 1) * stepX
                var path = Path()
                for (i, val) in samples.enumerated() {
                    let x = startX + CGFloat(i) * stepX
                    let norm = min(1.0, max(0.05, val / maxVal))
                    let y = size.height - CGFloat(norm) * (size.height - 4) - 2
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                ctx.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 112, height: 26)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: tint, fillOpacity: 0.18, elevated: true)
    }

    // MARK: - Top Telemetry Cards

    private var cpuCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("CPU LOAD")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(theme.accent.opacity(0.85))
                    Text(vm.telemetry.hasCPUReading ? "\(Int(vm.telemetry.cpu.totalPercent.rounded()))%" : "—")
                        .font(.system(size: 28, weight: .ultraLight))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(vm.telemetry.systemInfo.coreCount) Cores")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.80))
                    Text(
                        vm.telemetry.hasCPUReading
                            ? "User \(Int(vm.telemetry.cpu.userPercent.rounded()))% · Sys \(Int(vm.telemetry.cpu.systemPercent.rounded()))%"
                            : "Sampling…"
                    )
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(Color.white.opacity(0.45))
                }
            }

            // Live CPU Sparkline with Horological 25% / 50% / 75% Hairline Reference Grid
            ZStack(alignment: .topTrailing) {
                Canvas { ctx, size in
                    // Subtle horizontal reference hairlines at 25%, 50%, 75%
                    for pct in [0.25, 0.50, 0.75] {
                        let y = size.height - CGFloat(pct) * (size.height - 6) - 3
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(
                            grid,
                            with: .color(Color.white.opacity(0.065)),
                            style: StrokeStyle(lineWidth: 0.65, dash: [2.5, 3.5])
                        )
                    }

                    let pts = vm.telemetry.cpuHistory
                    guard pts.count >= 2 else { return }
                    var line = Path()
                    var area = Path()
                    let maxSamples = 36
                    let stepX = size.width / CGFloat(max(1, maxSamples - 1))
                    let startX = size.width - CGFloat(pts.count - 1) * stepX

                    for (i, val) in pts.enumerated() {
                        let x = startX + CGFloat(i) * stepX
                        let y = size.height - (CGFloat(min(100, max(2, val))) / 100.0) * (size.height - 6) - 3
                        if i == 0 {
                            line.move(to: CGPoint(x: x, y: y))
                            area.move(to: CGPoint(x: x, y: size.height))
                            area.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            line.addLine(to: CGPoint(x: x, y: y))
                            area.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    area.addLine(to: CGPoint(x: size.width, y: size.height))
                    area.closeSubpath()

                    ctx.fill(
                        area,
                        with: .linearGradient(
                            Gradient(colors: [theme.accent.opacity(0.32), theme.accent.opacity(0.02)]),
                            startPoint: CGPoint(x: 0, y: 0),
                            endPoint: CGPoint(x: 0, y: size.height)
                        )
                    )
                    ctx.stroke(line, with: .color(theme.accent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }

                VStack {
                    Text("75%")
                    Spacer()
                    Text("50%")
                    Spacer()
                    Text("25%")
                }
                .font(.system(size: 7.5, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.24))
                .padding(.vertical, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 2)

            Text(vm.telemetry.systemInfo.chipName)
                .font(.system(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.50))
                .lineLimit(1)
        }
        .padding(15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: theme.accent, fillOpacity: 0.22, elevated: true)
    }

    private var memoryCard: some View {
        let mem = vm.telemetry.memory
        let total = Double(max(1, mem.totalBytes))

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("MEMORY")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(1.8)
                            .foregroundStyle(theme.secondaryAccent.opacity(0.88))
                        Text(mem.pressureLevel.label.uppercased())
                            .font(.system(size: 8, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(pressureColor)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(pressureColor.opacity(0.16)))
                    }
                    Text("\(Int((mem.usedFraction * 100).rounded()))%")
                        .font(.system(size: 28, weight: .ultraLight))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                }
                Spacer()
                ZStack {
                    HorologyGaugeRing(
                        progress: mem.usedFraction,
                        accent: pressureColor == LusterSemantic.emerald ? theme.accent : pressureColor,
                        secondaryAccent: LusterSemantic.amber,
                        diameter: 56
                    )
                    Text("\(vm.telemetry.systemInfo.memoryGB)G")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                .frame(width: 72, height: 72)
            }

            // 4-Segment Stacked Memory Composition Bar
            GeometryReader { g in
                let gap: CGFloat = 2
                let usable = max(1, g.size.width - gap * 3)
                HStack(spacing: gap) {
                    Capsule().fill(theme.accent)
                        .frame(width: max(3, usable * CGFloat(Double(mem.appBytes) / total)))
                    Capsule().fill(LusterSemantic.amber)
                        .frame(width: max(3, usable * CGFloat(Double(mem.wiredBytes) / total)))
                    Capsule().fill(LusterSemantic.violet)
                        .frame(width: max(3, usable * CGFloat(Double(mem.compressedBytes) / total)))
                    Capsule().fill(LusterSemantic.emerald.opacity(0.55))
                        .frame(width: max(3, usable * CGFloat(Double(mem.freeBytes) / total)))
                }
            }
            .frame(height: 5)
            .padding(.bottom, 2)

            VStack(spacing: 4) {
                memRow("App Memory", bytes: mem.appBytes, color: theme.accent)
                memRow("Wired", bytes: mem.wiredBytes, color: LusterSemantic.amber)
                memRow("Compressed", bytes: mem.compressedBytes, color: LusterSemantic.violet)
                memRow("Available", bytes: mem.freeBytes, color: LusterSemantic.emerald)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: theme.secondaryAccent, fillOpacity: 0.22, elevated: true)
    }

    private func memRow(_ label: String, bytes: Int64, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.66))
            Spacer()
            Text(ByteFormat.memory(bytes))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.90))
        }
    }

    private var hardwareCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("STORAGE & HEALTH")
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(1.8)
                .foregroundStyle(LusterSemantic.emerald)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(ByteFormat.compactGB(vm.telemetry.storage.availableBytes) + " free")
                        .font(.system(size: 18, weight: .light))
                        .monospacedDigit()
                        .foregroundStyle(vm.telemetry.storage.isLowSpace ? LusterSemantic.coral : Color.white)
                    Spacer()
                    Text("of " + ByteFormat.compactGB(vm.telemetry.storage.totalBytes))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.48))
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: vm.telemetry.storage.isLowSpace
                                        ? [LusterSemantic.amber, LusterSemantic.coral]
                                        : [theme.accent, LusterSemantic.emerald],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, g.size.width * CGFloat(vm.telemetry.storage.usedFraction)))
                    }
                }
                .frame(height: 6)
            }

            Divider().overlay(Color.white.opacity(0.08))

            VStack(spacing: 5.5) {
                statLine(icon: "thermometer.medium", label: "Thermal", value: vm.telemetry.thermal.shortLabel, valueColor: thermalColor)
                statLine(icon: "clock", label: "Uptime", value: ByteFormat.uptimeString(vm.telemetry.systemInfo.uptimeSeconds))
                statLine(
                    icon: vm.telemetry.battery.hasBattery ? (vm.telemetry.battery.isCharging ? "battery.100.bolt" : "battery.75") : "desktopcomputer",
                    label: vm.telemetry.battery.hasBattery ? "Battery" : "Power",
                    value: vm.telemetry.battery.hasBattery ? "\(vm.telemetry.battery.percent)%\(vm.telemetry.battery.isCharging ? " · Charging" : "")" : "AC Power"
                )
                statLine(icon: "apple.logo", label: "System", value: vm.telemetry.systemInfo.osVersion)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: LusterSemantic.emerald, fillOpacity: 0.22, elevated: true)
    }

    private func statLine(icon: String, label: String, value: String, valueColor: Color = Color.white.opacity(0.88)) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.accent.opacity(0.85))
                .frame(width: 16)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
        }
    }

    // MARK: - Bottom Row: Top Processes (with Real App Icons) & Maintenance

    private var topProcessesCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Top Active Processes")
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(Color.white)
                Spacer()
                HStack(spacing: 3) {
                    ForEach(ProcessSortMode.allCases) { mode in
                        let active = vm.telemetry.processSortMode == mode
                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                                vm.telemetry.processSortMode = mode
                            }
                            Task { await vm.telemetry.refreshTopProcessesNow() }
                        } label: {
                            Text("By \(mode.title)")
                                .font(.system(size: 10, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? Color.white : Color.white.opacity(0.50))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background {
                                    if active {
                                        Capsule()
                                            .fill(theme.accent.opacity(0.24))
                                            .matchedGeometryEffect(id: "proc-sort-pill", in: procSortNamespace)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2.5)
                .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.14)
            }

            ScrollView {
                VStack(spacing: 5.5) {
                    ForEach(vm.telemetry.topProcesses) { proc in
                        let runningApp = NSRunningApplication(processIdentifier: proc.id)
                        let cpuTint: Color = proc.cpuPercent > 40
                            ? LusterSemantic.coral
                            : (proc.cpuPercent > 15 ? LusterSemantic.amber : theme.accent)

                        HStack(spacing: 9) {
                            Group {
                                if let bundlePath = runningApp?.bundleURL?.path {
                                    Image(nsImage: vm.apps.icon(for: bundlePath))
                                        .resizable()
                                        .frame(width: 18, height: 18)
                                } else {
                                    Image(systemName: "gearshape.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.white.opacity(0.38))
                                        .frame(width: 18, height: 18)
                                }
                            }

                            Text(proc.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.92))
                                .lineLimit(1)

                            Text("PID \(String(proc.id))")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.35))

                            Spacer()

                            Text(String(format: "%.1f%% CPU", proc.cpuPercent))
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(cpuTint)
                                .frame(width: 74, alignment: .trailing)

                            Text(String(format: "%.0f MB", proc.memoryMB))
                                .font(.system(size: 11, weight: vm.telemetry.processSortMode == .memory ? .semibold : .regular))
                                .monospacedDigit()
                                .foregroundStyle(vm.telemetry.processSortMode == .memory ? LusterSemantic.amber : Color.white.opacity(0.68))
                                .frame(width: 64, alignment: .trailing)

                            Group {
                                if runningApp != nil && proc.id != ProcessInfo.processInfo.processIdentifier {
                                    Button {
                                        Task { await vm.quitProcess(proc) }
                                    } label: {
                                        Image(systemName: "xmark.circle")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color.white.opacity(0.45))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Gracefully quit \(proc.name)")
                                } else {
                                    Color.clear
                                }
                            }
                            .frame(width: 16, height: 16)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6.5)
                        .glassRowSurface(cornerRadius: 11, accent: theme.accent)
                    }
                }
            }
        }
        .padding(16)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.accent, fillOpacity: 0.20, elevated: true)
    }

    private var maintenanceCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Quick Maintenance")
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(Color.white)

            ScrollView {
                VStack(spacing: 6.5) {
                    // Dedicated Empty Trash Maintenance Card
                    Button {
                        vm.showEmptyTrashConfirmation = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: vm.cleanup.trashItemCount > 0 ? "trash.fill" : "trash")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(vm.cleanup.trashItemCount > 0 ? LusterSemantic.amber : Color.white.opacity(0.4))
                                .frame(width: 28, height: 28)
                                .background(RoundedRectangle(cornerRadius: 8).fill((vm.cleanup.trashItemCount > 0 ? LusterSemantic.amber : Color.white).opacity(0.14)))

                            VStack(alignment: .leading, spacing: 1) {
                                Text("Empty Trash")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(vm.cleanup.trashItemCount > 0 ? 0.94 : 0.55))
                                Text(
                                    vm.cleanup.trashItemCount > 0
                                        ? "\(ByteFormat.count(vm.cleanup.trashItemCount, singular: "item")) · \(ByteFormat.string(vm.cleanup.trashBytes)) waiting"
                                        : "Trash is already spotless"
                                )
                                .font(.system(size: 9.5))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.48))
                                .lineLimit(1)
                            }

                            Spacer()

                            if vm.cleanup.isEmptyingTrash {
                                ProgressView().controlSize(.small)
                            } else if vm.cleanup.trashItemCount > 0 {
                                Text("Empty")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(LusterSemantic.amber))
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7.5)
                        .glassRowSurface(
                            cornerRadius: 12,
                            isHighlighted: false,
                            accent: vm.cleanup.trashItemCount > 0 ? LusterSemantic.amber : .white
                        )
                    }
                    .buttonStyle(LusterTactileButtonStyle(scaleAmount: 0.985))
                    .disabled(vm.cleanup.trashItemCount == 0 || vm.cleanup.isEmptyingTrash)

                    ForEach(MaintenanceTaskKind.allCases) { task in
                        let running = vm.telemetry.runningMaintenanceTask == task
                        let completedAt = vm.telemetry.completedMaintenanceTasks[task]

                        Button {
                            Task { await vm.runMaintenance(task) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: task.icon)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(theme.accent)
                                    .frame(width: 28, height: 28)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(theme.accent.opacity(0.14)))

                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 5) {
                                        Text(task.title)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(Color.white.opacity(0.92))
                                        if completedAt != nil {
                                            Text("DONE")
                                                .font(.system(size: 7.5, weight: .bold))
                                                .tracking(0.6)
                                                .foregroundStyle(LusterSemantic.emerald)
                                                .padding(.horizontal, 4.5)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(LusterSemantic.emerald.opacity(0.16)))
                                        }
                                    }
                                    Text(task.subtitle)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(Color.white.opacity(0.48))
                                        .lineLimit(1)
                                }

                                Spacer()

                                if running {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: task == .inspectLocalSnapshots ? "chevron.right.circle.fill" : "play.circle.fill")
                                        .font(.system(size: 15))
                                        .foregroundStyle(theme.accent.opacity(0.85))
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7.5)
                            .glassRowSurface(cornerRadius: 12, accent: theme.accent)
                        }
                        .buttonStyle(LusterTactileButtonStyle(scaleAmount: 0.985))
                        .disabled(vm.telemetry.runningMaintenanceTask != nil)
                    }
                }
            }
        }
        .padding(16)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.secondaryAccent, fillOpacity: 0.20, elevated: true)
    }

    // MARK: - APFS Local Snapshots Timeline Sheet

    private var apfsSnapshotsSheet: some View {
        ZStack {
            LinearGradient(
                colors: [theme.baseTop, theme.baseMid, theme.baseBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("APFS Local Snapshots")
                            .font(.system(size: 18, design: .serif))
                            .foregroundStyle(Color.white)
                        Text("Purgeable space currently reported by macOS: \(ByteFormat.compactGB(vm.telemetry.storage.purgeableBytes))")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.accent)
                    }
                    Spacer()
                    Button {
                        vm.telemetry.showSnapshotsSheet = false
                    } label: {
                        Text("Done")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.22)
                    }
                    .buttonStyle(LusterTactileButtonStyle())
                    .keyboardShortcut(.cancelAction)
                }

                Divider().overlay(Color.white.opacity(0.08))

                if vm.telemetry.isLoadingSnapshots {
                    Spacer()
                    HStack {
                        Spacer()
                        ProgressView("Reading APFS snapshot timeline…")
                        Spacer()
                    }
                    Spacer()
                } else if vm.telemetry.apfsSnapshots.isEmpty {
                    Spacer()
                    VStack(spacing: 6) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 26))
                            .foregroundStyle(LusterSemantic.emerald)
                        Text("No local Time Machine snapshots on /")
                            .font(.system(size: 13.5, design: .serif))
                            .foregroundStyle(Color.white.opacity(0.85))
                        Text("APFS purgeable space is only holding standard macOS caches.")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.48))
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 7) {
                            ForEach(vm.telemetry.apfsSnapshots) { snap in
                                HStack(spacing: 10) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .font(.system(size: 13))
                                        .foregroundStyle(LusterSemantic.amber)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(snap.date?.formatted(date: .abbreviated, time: .shortened) ?? snap.timestampString)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(Color.white.opacity(0.92))
                                        Text(snap.id)
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(Color.white.opacity(0.42))
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.05)))
                            }
                        }
                    }
                }

                HStack {
                    Button {
                        Task { await vm.telemetry.refreshAPFSSnapshots() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.14)
                    }
                    .buttonStyle(LusterTactileButtonStyle())

                    Spacer()

                    Button {
                        Task { await vm.thinAPFSSnapshots() }
                    } label: {
                        HStack(spacing: 6) {
                            if vm.telemetry.isThinningSnapshots {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "scissors")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(vm.telemetry.isThinningSnapshots ? "Thinning…" : "Thin Local Snapshots")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(theme.accent))
                    }
                    .buttonStyle(LusterTactileButtonStyle())
                    .disabled(vm.telemetry.apfsSnapshots.isEmpty || vm.telemetry.isThinningSnapshots)
                }
            }
            .padding(20)
        }
        .frame(width: 480, height: 380)
        .preferredColorScheme(.dark)
    }
}
