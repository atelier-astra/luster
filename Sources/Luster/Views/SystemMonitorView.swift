import AppKit
import LusterCore
import SwiftUI

/// Live Darwin/Mach/IOKit System Telemetry styled as a precision Paper & Blackboard oscilloscope ledger:
/// CPU waveform grid, Memory Pressure stacked GiB ruler, Storage & Hardware specs, Network & Disk I/O,
/// in-process `libproc` Top Processes, Quick Maintenance, and APFS Local Snapshots sheet.
struct SystemMonitorView: View {
    let vm: LusterViewModel
    let palette: StudioPalette

    private var pressureColor: Color {
        switch vm.telemetry.memory.pressureLevel {
        case .normal: palette.sage
        case .warn: palette.amber
        case .critical: palette.terracotta
        }
    }

    private var thermalColor: Color {
        switch vm.telemetry.thermal {
        case .nominal: palette.sage
        case .fair: palette.amber
        case .serious, .critical: palette.terracotta
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Telemetry Band: 3 Hairline-Divided Precision Columns (CPU · Memory · Storage & Health)
            HStack(spacing: 0) {
                cpuColumn
                Rectangle().fill(palette.hairline).frame(width: 1)
                memoryColumn
                Rectangle().fill(palette.hairline).frame(width: 1)
                hardwareColumn
            }
            .frame(height: 226)

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Middle Row: Compact Network I/O & Disk I/O Oscilloscope Strip
            HStack(spacing: 0) {
                throughputCell(
                    title: "NETWORK I/O",
                    primary: "↓ " + ByteFormat.rate(vm.telemetry.network.downloadBytesPerSec),
                    secondary: "↑ " + ByteFormat.rate(vm.telemetry.network.uploadBytesPerSec),
                    samples: vm.telemetry.networkHistory,
                    tint: palette.slate
                )
                Rectangle().fill(palette.hairline).frame(width: 1)
                throughputCell(
                    title: "DISK I/O",
                    primary: "R " + ByteFormat.rate(vm.telemetry.diskIO.readBytesPerSec),
                    secondary: "W " + ByteFormat.rate(vm.telemetry.diskIO.writeBytesPerSec),
                    samples: vm.telemetry.diskIOHistory,
                    tint: palette.amber
                )
            }
            .frame(height: 58)

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Bottom Split: Top Active Processes (left) + Quick Maintenance (right)
            HStack(spacing: 0) {
                topProcessesPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle().fill(palette.hairline).frame(width: 1)
                maintenancePanel
                    .frame(width: 318)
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

    // MARK: - Top Columns

    private var cpuColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("CPU LOAD")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(palette.inkTertiary)
                    Text(vm.telemetry.hasCPUReading ? "\(Int(vm.telemetry.cpu.totalPercent.rounded()))%" : "—")
                        .font(.system(size: 32, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkPrimary)
                        .studioNumericRoll(value: Int(vm.telemetry.cpu.totalPercent.rounded()), enabled: vm.prefs.subtleMotionEnabled)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(vm.telemetry.systemInfo.coreCount) Cores")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                    Text(
                        vm.telemetry.hasCPUReading
                            ? "U \(Int(vm.telemetry.cpu.userPercent.rounded()))% · S \(Int(vm.telemetry.cpu.systemPercent.rounded()))%"
                            : "Sampling…"
                    )
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                }
            }

            // Oscilloscope CPU Waveform with 25% / 50% / 75% Ruled Grid
            ZStack(alignment: .topTrailing) {
                Canvas { ctx, size in
                    for pct in [0.25, 0.50, 0.75] {
                        let y = size.height - CGFloat(pct) * (size.height - 6) - 3
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(grid, with: .color(palette.hairline), style: StrokeStyle(lineWidth: 0.7, dash: [2.5, 3]))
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

                    ctx.fill(area, with: .color(palette.sage.opacity(palette.isDark ? 0.14 : 0.12)))
                    ctx.stroke(line, with: .color(palette.sage), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                }

                VStack {
                    Text("75%")
                    Spacer()
                    Text("50%")
                    Spacer()
                    Text("25%")
                }
                .font(.system(size: 7.5, design: .monospaced))
                .foregroundStyle(palette.inkTertiary)
                .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Text(vm.telemetry.systemInfo.chipName)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var memoryColumn: some View {
        let mem = vm.telemetry.memory
        let total = Double(max(1, mem.totalBytes))

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("MEMORY")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .tracking(1.2)
                            .foregroundStyle(palette.inkTertiary)
                        StudioStampBadge(text: mem.pressureLevel.label.uppercased(), tint: pressureColor)
                    }
                    Text("\(Int((mem.usedFraction * 100).rounded()))%")
                        .font(.system(size: 32, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkPrimary)
                        .studioNumericRoll(value: Int((mem.usedFraction * 100).rounded()), enabled: vm.prefs.subtleMotionEnabled)
                }
                Spacer()
                Text("\(vm.telemetry.systemInfo.memoryGB) GB")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
            }

            DraftingRulerMeter(
                segments: [
                    .init(id: "app", fraction: Double(mem.appBytes) / total, color: palette.slate),
                    .init(id: "wired", fraction: Double(mem.wiredBytes) / total, color: palette.amber),
                    .init(id: "compressed", fraction: Double(mem.compressedBytes) / total, color: palette.plum),
                    .init(id: "free", fraction: Double(mem.freeBytes) / total, color: palette.sage.opacity(0.45))
                ],
                palette: palette,
                tickCount: 28
            )

            VStack(spacing: 4.5) {
                memRow("App Memory", bytes: mem.appBytes, color: palette.slate)
                memRow("Wired", bytes: mem.wiredBytes, color: palette.amber)
                memRow("Compressed", bytes: mem.compressedBytes, color: palette.plum)
                memRow("Available", bytes: mem.freeBytes, color: palette.sage)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func memRow(_ label: String, bytes: Int64, color: Color) -> some View {
        HStack(spacing: 7) {
            Rectangle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Text(ByteFormat.memory(bytes))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
        }
    }

    private var hardwareColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("STORAGE & HEALTH")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                Text("of " + ByteFormat.compactGB(vm.telemetry.storage.totalBytes))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(ByteFormat.compactGB(vm.telemetry.storage.availableBytes))
                        .font(.system(size: 28, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(vm.telemetry.storage.isLowSpace ? palette.terracotta : palette.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .studioNumericRoll(value: vm.telemetry.storage.availableBytes, enabled: vm.prefs.subtleMotionEnabled)
                    Text("free")
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkSecondary)
                }

                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(palette.hairline)
                        Rectangle()
                            .fill(vm.telemetry.storage.isLowSpace ? palette.terracotta : palette.sage)
                            .frame(width: max(6, g.size.width * CGFloat(vm.telemetry.storage.usedFraction)))
                    }
                }
                .frame(height: 5)
            }

            Rectangle().fill(palette.hairline).frame(height: 0.75).padding(.vertical, 2)

            VStack(spacing: 5.5) {
                statLine(label: "Thermal", value: vm.telemetry.thermal.shortLabel, valueColor: thermalColor)
                statLine(label: "Uptime", value: ByteFormat.uptimeString(vm.telemetry.systemInfo.uptimeSeconds))
                statLine(
                    label: vm.telemetry.battery.hasBattery ? "Battery" : "Power",
                    value: vm.telemetry.battery.hasBattery ? "\(vm.telemetry.battery.percent)%\(vm.telemetry.battery.isCharging ? " · Charging" : "")" : "AC Power"
                )
                statLine(label: "System", value: vm.telemetry.systemInfo.osVersion)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statLine(label: String, value: String, valueColor: Color? = nil) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(valueColor ?? palette.inkPrimary)
                .lineLimit(1)
        }
    }

    // MARK: - Network & Disk Throughput Strip

    private func throughputCell(title: String, primary: String, secondary: String, samples: [Double], tint: Color) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(palette.inkTertiary)
                HStack(spacing: 10) {
                    Text(primary)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                    Text(secondary)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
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
                ctx.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 112, height: 24)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Bottom Panels: Top Processes & Quick Maintenance

    private var topProcessesPanel: some View {
        let sortBinding = Binding<ProcessSortMode>(
            get: { vm.telemetry.processSortMode },
            set: { mode in
                vm.telemetry.processSortMode = mode
                Task { await vm.telemetry.refreshTopProcessesNow() }
            }
        )

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Top Active Processes")
                    .font(.system(size: 16, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                StudioSegmentedControl(
                    items: ProcessSortMode.allCases,
                    selection: sortBinding,
                    title: { "By \($0.title)" },
                    palette: palette,
                    compact: true
                )
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(vm.telemetry.topProcesses) { proc in
                        processRow(proc)
                        Rectangle().fill(palette.hairline).frame(height: 0.75)
                    }
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }

    private func processRow(_ proc: ProcessSnapshot) -> some View {
        let runningApp = NSRunningApplication(processIdentifier: proc.id)
        let cpuTint: Color = proc.cpuPercent > 40
            ? palette.terracotta
            : (proc.cpuPercent > 15 ? palette.amber : palette.sage)

        return HStack(spacing: 9) {
            if let bundlePath = runningApp?.bundleURL?.path {
                Image(nsImage: vm.apps.icon(for: bundlePath))
                    .resizable()
                    .frame(width: 17, height: 17)
            } else {
                Image(systemName: "gearshape")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 17, height: 17)
            }

            Text(proc.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text("PID \(String(proc.id))")
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(palette.inkTertiary)

            Spacer()

            Text(String(format: "%.1f%% CPU", proc.cpuPercent))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(cpuTint)
                .frame(width: 72, alignment: .trailing)

            Text(String(format: "%.0f MB", proc.memoryMB))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(vm.telemetry.processSortMode == .memory ? palette.amber : palette.inkSecondary)
                .frame(width: 60, alignment: .trailing)

            Group {
                if runningApp != nil && proc.id != ProcessInfo.processInfo.processIdentifier {
                    Button { Task { await vm.quitProcess(proc) } } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Gracefully quit \(proc.name)")
                } else {
                    Color.clear
                }
            }
            .frame(width: 16, height: 16)
        }
        .padding(.vertical, 7.5)
        .studioLedgerRow(palette: palette)
    }

    private var maintenancePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Maintenance")
                .font(.system(size: 16, design: .serif))
                .foregroundStyle(palette.inkPrimary)

            Rectangle().fill(palette.hairline).frame(height: 0.85)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    // Empty Trash Row
                    Button {
                        vm.showEmptyTrashConfirmation = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "trash")
                                .font(.system(size: 12))
                                .foregroundStyle(vm.cleanup.trashItemCount > 0 ? palette.terracotta : palette.inkTertiary)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text("Empty Trash")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(vm.cleanup.trashItemCount > 0 ? palette.inkPrimary : palette.inkSecondary)
                                Text(
                                    vm.cleanup.trashItemCount > 0
                                        ? "\(ByteFormat.count(vm.cleanup.trashItemCount, singular: "item")) · \(ByteFormat.string(vm.cleanup.trashBytes))"
                                        : "Trash is already spotless"
                                )
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(palette.inkTertiary)
                            }
                            Spacer()
                            if vm.cleanup.isEmptyingTrash {
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
                            } else if vm.cleanup.trashItemCount > 0 {
                                StudioStampBadge(text: "EMPTY", tint: palette.terracotta)
                            }
                        }
                        .padding(.vertical, 9.5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.cleanup.trashItemCount == 0 || vm.cleanup.isEmptyingTrash)
                    .studioLedgerRow(palette: palette)

                    Rectangle().fill(palette.hairline).frame(height: 0.75)

                    ForEach(MaintenanceTaskKind.allCases) { task in
                        let running = vm.telemetry.runningMaintenanceTask == task
                        let completedAt = vm.telemetry.completedMaintenanceTasks[task]

                        Button {
                            Task { await vm.runMaintenance(task) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: task.icon)
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(width: 18)

                                VStack(alignment: .leading, spacing: 1.5) {
                                    HStack(spacing: 6) {
                                        Text(task.title)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(palette.inkPrimary)
                                        if completedAt != nil {
                                            StudioStampBadge(text: "DONE", tint: palette.sage)
                                        }
                                    }
                                    Text(task.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if running {
                                    StudioOrbIndicator(kind: .working, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
                                } else {
                                    Image(systemName: task == .inspectLocalSnapshots ? "chevron.right" : "play")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(palette.inkSecondary)
                                }
                            }
                            .padding(.vertical, 9.5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(vm.telemetry.runningMaintenanceTask != nil)
                        .studioLedgerRow(palette: palette)

                        Rectangle().fill(palette.hairline).frame(height: 0.75)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    // MARK: - APFS Local Snapshots Timeline Sheet

    private var apfsSnapshotsSheet: some View {
        ZStack {
            palette.canvas.ignoresSafeArea()
            StudioGrainOverlay(isDark: palette.isDark)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("APFS Local Snapshots")
                            .font(.system(size: 20, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Purgeable space currently reported by macOS: \(ByteFormat.compactGB(vm.telemetry.storage.purgeableBytes))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Button { vm.telemetry.showSnapshotsSheet = false } label: {
                        Text("Done")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.ctaInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 5).fill(palette.ctaFill))
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .keyboardShortcut(.cancelAction)
                }

                Rectangle().fill(palette.hairline).frame(height: 1)

                if vm.telemetry.isLoadingSnapshots {
                    Spacer()
                    VStack(spacing: 10) {
                        StudioOrbIndicator(kind: .scanning, palette: palette, size: 30, enabled: vm.prefs.subtleMotionEnabled)
                        Text("Reading APFS snapshot timeline…")
                            .font(.system(size: 13, design: .serif))
                            .italic()
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else if vm.telemetry.apfsSnapshots.isEmpty {
                    Spacer()
                    VStack(spacing: 6) {
                        Text("No local Time Machine snapshots on /")
                            .font(.system(size: 14, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                        Text("APFS purgeable space is only holding standard macOS caches.")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(vm.telemetry.apfsSnapshots) { snap in
                                HStack(spacing: 10) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .font(.system(size: 12))
                                        .foregroundStyle(palette.amber)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(snap.date?.formatted(date: .abbreviated, time: .shortened) ?? snap.timestampString)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(palette.inkPrimary)
                                        Text(snap.id)
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(palette.inkTertiary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                                Rectangle().fill(palette.hairline).frame(height: 0.75)
                            }
                        }
                    }
                }

                HStack {
                    Button { Task { await vm.telemetry.refreshAPFSSnapshots() } } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                    }
                    .buttonStyle(StudioTactileButtonStyle())

                    Spacer()

                    Button { Task { await vm.thinAPFSSnapshots() } } label: {
                        HStack(spacing: 6) {
                            if vm.telemetry.isThinningSnapshots {
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
                            } else {
                                Image(systemName: "scissors").font(.system(size: 11))
                            }
                            Text(vm.telemetry.isThinningSnapshots ? "Thinning…" : "Thin Local Snapshots")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(palette.ctaInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 5).fill(palette.ctaFill))
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(vm.telemetry.apfsSnapshots.isEmpty || vm.telemetry.isThinningSnapshots)
                }
            }
            .padding(22)
        }
        .frame(width: 480, height: 380)
        .preferredColorScheme(palette.preferredColorScheme)
    }
}
