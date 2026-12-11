import SwiftUI

/// Live Darwin/Mach System Telemetry (CPU, Memory, APFS Storage, Battery, Top Processes) + One-Click Maintenance.
struct SystemMonitorView: View {
    @Bindable var vm: LusterViewModel

    var body: some View {
        VStack(spacing: 14) {
            // Top Row: 3 Horological Glass Telemetry Cards (CPU, Memory, Storage & Hardware)
            HStack(spacing: 14) {
                cpuCard
                memoryCard
                hardwareCard
            }
            .frame(height: 226)

            // Bottom Row: Live Top Processes + One-Click Maintenance Actions
            HStack(spacing: 14) {
                topProcessesCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                maintenanceCard
                    .frame(width: 340)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private var cpuCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("CPU LOAD")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(vm.themeID.accent.opacity(0.85))
                    Text("\(Int(vm.cpu.totalPercent.rounded()))%")
                        .font(.system(size: 30, weight: .ultraLight))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(vm.systemInfo.coreCount) Cores")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.80))
                    Text("User \(Int(vm.cpu.userPercent.rounded()))% · Sys \(Int(vm.cpu.systemPercent.rounded()))%")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }

            // Live 36-sample CPU Sparkline
            Canvas { ctx, size in
                let pts = vm.cpuHistory
                guard pts.count >= 2 else { return }
                var line = Path()
                var area = Path()
                for (i, val) in pts.enumerated() {
                    let x = (CGFloat(i) / CGFloat(pts.count - 1)) * size.width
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
                        Gradient(colors: [vm.themeID.accent.opacity(0.32), vm.themeID.accent.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                ctx.stroke(line, with: .color(vm.themeID.accent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 4)

            Text(vm.systemInfo.chipName)
                .font(.system(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.50))
                .lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.22)
    }

    private var memoryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("MEMORY PRESSURE")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(vm.themeID.secondaryAccent.opacity(0.88))
                    Text("\(Int((vm.memory.usedFraction * 100).rounded()))%")
                        .font(.system(size: 30, weight: .ultraLight))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                }
                Spacer()
                ZStack {
                    HorologyGaugeRing(
                        progress: vm.memory.usedFraction,
                        accent: vm.themeID.secondaryAccent,
                        secondaryAccent: vm.themeID.accent,
                        diameter: 62
                    )
                    Text("\(vm.systemInfo.memoryGB)G")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                .frame(width: 78, height: 78)
            }

            VStack(spacing: 5) {
                memRow("Active", bytes: vm.memory.activeBytes, color: vm.themeID.accent)
                memRow("Wired", bytes: vm.memory.wiredBytes, color: vm.themeID.secondaryAccent)
                memRow("Compressed", bytes: vm.memory.compressedBytes, color: Color(red: 0.68, green: 0.58, blue: 1.0))
                memRow("Available", bytes: vm.memory.freeBytes, color: Color(red: 0.35, green: 0.90, blue: 0.65))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: vm.themeID.secondaryAccent, fillOpacity: 0.22)
    }

    private func memRow(_ label: String, bytes: Int64, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.66))
            Spacer()
            Text(ByteFormat.compactGB(bytes))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.90))
        }
    }

    private var hardwareCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("STORAGE & HEALTH")
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(1.8)
                .foregroundStyle(Color(red: 0.35, green: 0.90, blue: 0.65))

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(ByteFormat.compactGB(vm.storage.availableBytes) + " free")
                        .font(.system(size: 18, weight: .light))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                    Spacer()
                    Text("of " + ByteFormat.compactGB(vm.storage.totalBytes))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.48))
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(LinearGradient(colors: [vm.themeID.accent, vm.themeID.secondaryAccent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(8, g.size.width * CGFloat(vm.storage.usedFraction)))
                    }
                }
                .frame(height: 6)
            }

            Divider().overlay(Color.white.opacity(0.08))

            VStack(spacing: 6) {
                statLine(icon: "thermometer.medium", label: "Thermal", value: vm.thermalLabel)
                statLine(icon: "clock", label: "Uptime", value: ByteFormat.uptimeString(vm.systemInfo.uptimeSeconds))
                statLine(
                    icon: vm.battery.hasBattery ? (vm.battery.isCharging ? "battery.100.bolt" : "battery.75") : "desktopcomputer",
                    label: vm.battery.hasBattery ? "Battery" : "Power",
                    value: vm.battery.hasBattery ? "\(vm.battery.percent)%\(vm.battery.isCharging ? " · Charging" : "")" : "AC Power"
                )
                statLine(icon: "apple.logo", label: "System", value: vm.systemInfo.osVersion)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: Color(red: 0.35, green: 0.90, blue: 0.65), fillOpacity: 0.22)
    }

    private func statLine(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 10.5))
                .foregroundStyle(vm.themeID.accent.opacity(0.85))
                .frame(width: 16)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.88))
                .lineLimit(1)
        }
    }

    private var topProcessesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Top Active Processes")
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(Color.white)
                Spacer()
                Text("Live CPU & Memory")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.45))
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(vm.topProcesses) { proc in
                        HStack(spacing: 10) {
                            Text(proc.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.92))
                                .lineLimit(1)

                            Text("PID \(String(proc.id))")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.36))

                            Spacer()

                            Text(String(format: "%.1f%% CPU", proc.cpuPercent))
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(proc.cpuPercent > 25 ? vm.themeID.secondaryAccent : vm.themeID.accent)
                                .frame(width: 74, alignment: .trailing)

                            Text(String(format: "%.0f MB", proc.memoryMB))
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.68))
                                .frame(width: 64, alignment: .trailing)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7.5)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Color.white.opacity(0.04))
                        )
                    }
                }
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.20)
    }

    private var maintenanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Maintenance")
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(Color.white)

            // Dedicated Empty Trash Maintenance Card
            Button {
                vm.showEmptyTrashConfirmation = true
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: vm.trashItemCount > 0 ? "trash.fill" : "trash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(vm.trashItemCount > 0 ? vm.themeID.secondaryAccent : Color.white.opacity(0.4))
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill((vm.trashItemCount > 0 ? vm.themeID.secondaryAccent : Color.white).opacity(0.14)))

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("Empty Trash")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(vm.trashItemCount > 0 ? 0.94 : 0.55))
                        Text(vm.trashItemCount > 0 ? "\(vm.trashItemCount) items · \(ByteFormat.string(vm.trashBytes)) waiting" : "Trash is already spotless")
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.48))
                            .lineLimit(1)
                    }

                    Spacer()

                    if vm.isEmptyingTrash {
                        ProgressView().controlSize(.small)
                    } else if vm.trashItemCount > 0 {
                        Text("Empty")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(vm.themeID.secondaryAccent))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder((vm.trashItemCount > 0 ? vm.themeID.secondaryAccent : Color.white).opacity(vm.trashItemCount > 0 ? 0.28 : 0.08), lineWidth: 0.75)
                        )
                )
            }
            .buttonStyle(.plain)
            .disabled(vm.trashItemCount == 0 || vm.isEmptyingTrash)

            ForEach(MaintenanceTaskKind.allCases) { task in
                let running = vm.runningMaintenanceTask == task
                Button {
                    Task { await vm.runMaintenance(task) }
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: task.icon)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(vm.themeID.accent)
                            .frame(width: 30, height: 30)
                            .background(RoundedRectangle(cornerRadius: 9).fill(vm.themeID.accent.opacity(0.14)))

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(task.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.92))
                            Text(task.subtitle)
                                .font(.system(size: 10))
                                .foregroundStyle(Color.white.opacity(0.48))
                                .lineLimit(1)
                        }

                        Spacer()

                        if running {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(vm.themeID.accent.opacity(0.85))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Color.white.opacity(0.045))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                            )
                    )
                }
                .buttonStyle(.plain)
                .disabled(vm.runningMaintenanceTask != nil)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.secondaryAccent, fillOpacity: 0.20)
    }
}
