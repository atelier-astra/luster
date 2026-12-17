import AppKit
import LusterCore
import SwiftUI

/// Live macOS Menu Bar Health Companion for Luster — with APFS fill bar, live Network rate, and one-click Studio jumps.
struct MenuBarPopoverView: View {
    let vm: LusterViewModel
    @Environment(\.openWindow) private var openWindow

    private var theme: LusterThemeID { vm.prefs.themeID }

    private var thermalColor: Color {
        switch vm.telemetry.thermal {
        case .nominal: LusterSemantic.emerald
        case .fair: LusterSemantic.amber
        case .serious: Color(red: 1.0, green: 0.50, blue: 0.34)
        case .critical: LusterSemantic.coral
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.baseTop, theme.baseMid, theme.baseBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 12) {
                HStack(spacing: 9) {
                    LusterMark(size: 20, accent: theme.accent)
                    VStack(alignment: .leading, spacing: 0.5) {
                        Text("Luster")
                            .font(.system(size: 15, design: .serif))
                            .foregroundStyle(Color.white.opacity(0.95))
                        Text("MAC HEALTH")
                            .font(.system(size: 7.5, weight: .semibold))
                            .tracking(1.3)
                            .foregroundStyle(Color.white.opacity(0.42))
                    }
                    Spacer()
                    Text(vm.telemetry.thermal.shortLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(thermalColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(thermalColor.opacity(0.14)))
                }

                // 3 Compact Telemetry Tiles
                HStack(spacing: 8) {
                    miniMetric(
                        title: "FREE DISK",
                        value: ByteFormat.compactGB(vm.telemetry.storage.availableBytes),
                        tint: vm.telemetry.storage.isLowSpace ? LusterSemantic.coral : theme.accent
                    )
                    miniMetric(
                        title: "MEMORY",
                        value: "\(Int((vm.telemetry.memory.usedFraction * 100).rounded()))%",
                        tint: vm.telemetry.memory.pressureLevel == .normal ? LusterSemantic.emerald : LusterSemantic.amber
                    )
                    miniMetric(
                        title: "CPU",
                        value: vm.telemetry.hasCPUReading ? "\(Int(vm.telemetry.cpu.totalPercent.rounded()))%" : "—",
                        tint: Color.white
                    )
                }

                // Slim APFS Storage Bar + Live Network Micro-Row
                VStack(spacing: 6) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.09))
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
                    .frame(height: 5)

                    HStack {
                        Text("\(ByteFormat.compactGB(vm.telemetry.storage.usedBytes)) / \(ByteFormat.compactGB(vm.telemetry.storage.totalBytes))")
                            .font(.system(size: 9.5))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.46))
                        Spacer()
                        HStack(spacing: 6) {
                            Text("↓ " + ByteFormat.rate(vm.telemetry.network.downloadBytesPerSec))
                            Text("↑ " + ByteFormat.rate(vm.telemetry.network.uploadBytesPerSec))
                        }
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(LusterSemantic.sky.opacity(0.85))
                    }
                }

                // Reclaimable Banner
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Selected to Clean")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.60))
                        Text(ByteFormat.string(vm.cleanup.smartCareSelectedBytes))
                            .font(.system(size: 18, weight: .light))
                            .monospacedDigit()
                            .foregroundStyle(Color.white)
                    }
                    Spacer()
                    Button {
                        Task { await vm.runSmartCareScan() }
                    } label: {
                        Text(vm.cleanup.isScanningSmartCare ? "Scanning…" : "Scan Now")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(theme.accent))
                    }
                    .buttonStyle(LusterTactileButtonStyle())
                    .disabled(vm.cleanup.isScanningSmartCare)
                }
                .padding(11)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), tint: theme.accent, fillOpacity: 0.16)

                // Quick Jump Bar to Any Studio Module
                HStack(spacing: 6) {
                    quickTabJump(.smartCare, label: "Care")
                    quickTabJump(.spaceLens, label: "Lens")
                    quickTabJump(.devJunk, label: "Dev")
                    quickTabJump(.apps, label: "Apps")
                    quickTabJump(.monitor, label: "Monitor")
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack(spacing: 6) {
                    Button {
                        openMainStudioWindow()
                        vm.showEmptyTrashConfirmation = true
                    } label: {
                        Label(
                            vm.cleanup.trashItemCount > 0 ? "Trash \(ByteFormat.string(vm.cleanup.trashBytes))" : "Trash",
                            systemImage: "trash"
                        )
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(vm.cleanup.trashItemCount > 0 ? LusterSemantic.amber : Color.white.opacity(0.45))
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 5.5)
                        .liquidGlass(in: Capsule(), tint: vm.cleanup.trashItemCount > 0 ? LusterSemantic.amber : .white, fillOpacity: 0.14)
                    }
                    .buttonStyle(LusterTactileButtonStyle())
                    .disabled(vm.cleanup.trashItemCount == 0)

                    Button {
                        Task { await vm.runMaintenance(.flushDNS) }
                    } label: {
                        Label("Flush DNS", systemImage: "network")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.80))
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 5.5)
                            .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.12)
                    }
                    .buttonStyle(LusterTactileButtonStyle())
                    .disabled(vm.telemetry.runningMaintenanceTask != nil)

                    Spacer()

                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Text("Quit")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.50))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(15)
        }
        .frame(width: 344)
        .preferredColorScheme(.dark)
    }

    private func quickTabJump(_ tab: LusterTab, label: String) -> some View {
        Button {
            vm.isShowingSettings = false
            vm.selectedTab = tab
            openMainStudioWindow()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.accent)
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.75))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.65))
            )
        }
        .buttonStyle(LusterTactileButtonStyle())
    }

    private func openMainStudioWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func miniMetric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(Color.white.opacity(0.45))
            Text(value)
                .font(.system(size: 13.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
        )
    }
}
