import AppKit
import LusterCore
import SwiftUI

/// Live macOS Menu Bar Health Companion styled in unified Paper & Blackboard.
struct MenuBarPopoverView: View {
    let vm: LusterViewModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var systemColorScheme

    private var palette: StudioPalette {
        StudioPalette.resolve(vm.prefs.surfaceMode, systemScheme: systemColorScheme)
    }

    private var thermalColor: Color {
        switch vm.telemetry.thermal {
        case .nominal: palette.sage
        case .fair: palette.amber
        case .serious, .critical: palette.terracotta
        }
    }

    var body: some View {
        ZStack {
            palette.canvas
            StudioGrainOverlay(isDark: palette.isDark)

            VStack(spacing: 12) {
                HStack(spacing: 9) {
                    StudioLusterMark(size: 19, color: palette.inkPrimary, gleamColor: palette.amber)
                    VStack(alignment: .leading, spacing: 0.5) {
                        Text("Luster")
                            .font(.system(size: 16, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                        Text("MAC HEALTH")
                            .font(.system(size: 8, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    Spacer()
                    StudioStampBadge(text: vm.telemetry.thermal.shortLabel.uppercased(), tint: thermalColor)
                }

                Rectangle().fill(palette.hairline).frame(height: 1)

                // 3 Crisp Hairline-Divided Telemetry Metrics
                HStack(spacing: 0) {
                    miniMetric(
                        title: "FREE DISK",
                        value: ByteFormat.compactGB(vm.telemetry.storage.availableBytes),
                        tint: vm.telemetry.storage.isLowSpace ? palette.terracotta : palette.inkPrimary
                    )
                    Rectangle().fill(palette.hairline).frame(width: 1, height: 34)
                    miniMetric(
                        title: "MEMORY",
                        value: "\(Int((vm.telemetry.memory.usedFraction * 100).rounded()))%",
                        tint: vm.telemetry.memory.pressureLevel == .normal ? palette.sage : palette.amber
                    )
                    Rectangle().fill(palette.hairline).frame(width: 1, height: 34)
                    miniMetric(
                        title: "CPU",
                        value: vm.telemetry.hasCPUReading ? "\(Int(vm.telemetry.cpu.totalPercent.rounded()))%" : "—",
                        tint: palette.inkPrimary
                    )
                }

                // Drafting Storage Bar + Live Network Micro-Row
                VStack(spacing: 5) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 1.5).fill(palette.hairline)
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(vm.telemetry.storage.isLowSpace ? palette.terracotta : palette.sage)
                                .frame(width: max(6, g.size.width * CGFloat(vm.telemetry.storage.usedFraction)))
                        }
                    }
                    .frame(height: 4)

                    HStack {
                        Text("\(ByteFormat.compactGB(vm.telemetry.storage.usedBytes)) / \(ByteFormat.compactGB(vm.telemetry.storage.totalBytes))")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        HStack(spacing: 6) {
                            Text("↓ " + ByteFormat.rate(vm.telemetry.network.downloadBytesPerSec))
                            Text("↑ " + ByteFormat.rate(vm.telemetry.network.uploadBytesPerSec))
                        }
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(palette.slate)
                    }
                }

                Rectangle().fill(palette.hairline).frame(height: 1)

                // Selected to Clean Action Row
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("SELECTED TO CLEAN")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(palette.inkTertiary)
                        Text(ByteFormat.string(vm.cleanup.smartCareSelectedBytes))
                            .font(.system(size: 20, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Spacer()
                    Button {
                        Task { await vm.runSmartCareScan() }
                    } label: {
                        Text(vm.cleanup.isScanningSmartCare ? "Scanning…" : "Scan Now")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.ctaInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(palette.ctaFill))
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(vm.cleanup.isScanningSmartCare)
                }

                // Joined 5-Module Jump Strip
                HStack(spacing: 0) {
                    quickTabJump(.smartCare, label: "Care")
                    Rectangle().fill(palette.hairline).frame(width: 0.75)
                    quickTabJump(.spaceLens, label: "Lens")
                    Rectangle().fill(palette.hairline).frame(width: 0.75)
                    quickTabJump(.devJunk, label: "Dev")
                    Rectangle().fill(palette.hairline).frame(width: 0.75)
                    quickTabJump(.apps, label: "Apps")
                    Rectangle().fill(palette.hairline).frame(width: 0.75)
                    quickTabJump(.monitor, label: "Monitor")
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(palette.hairlineStrong, lineWidth: 0.8))
                .clipShape(RoundedRectangle(cornerRadius: 6))

                Rectangle().fill(palette.hairline).frame(height: 1)

                // Footer Controls
                HStack(spacing: 8) {
                    Button {
                        openMainStudioWindow()
                        vm.showEmptyTrashConfirmation = true
                    } label: {
                        Label(
                            vm.cleanup.trashItemCount > 0 ? "Trash \(ByteFormat.string(vm.cleanup.trashBytes))" : "Trash",
                            systemImage: "trash"
                        )
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(vm.cleanup.trashItemCount > 0 ? palette.terracotta : palette.inkTertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(vm.cleanup.trashItemCount > 0 ? palette.terracotta.opacity(0.5) : palette.hairline, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(vm.cleanup.trashItemCount == 0)

                    Button {
                        Task { await vm.runMaintenance(.flushDNS) }
                    } label: {
                        Label("Flush DNS", systemImage: "network")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.8))
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(vm.telemetry.runningMaintenanceTask != nil)

                    Spacer()

                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Text("Quit")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .frame(width: 344)
        .preferredColorScheme(palette.preferredColorScheme)
    }

    private func quickTabJump(_ tab: LusterTab, label: String) -> some View {
        Button {
            vm.isShowingSettings = false
            vm.selectedTab = tab
            openMainStudioWindow()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(palette.inkPrimary)
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openMainStudioWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func miniMetric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }
}
