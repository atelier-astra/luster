import AppKit
import SwiftUI

/// Live macOS Menu Bar Health Companion for Luster.
struct MenuBarPopoverView: View {
    @Bindable var vm: LusterViewModel

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [vm.themeID.baseTop, vm.themeID.baseMid, vm.themeID.baseBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 13) {
                HStack(spacing: 10) {
                    AtelierAstraMark(size: 24)
                    VStack(alignment: .leading, spacing: 0.5) {
                        Text("Luster")
                            .font(.system(size: 15, design: .serif))
                            .foregroundStyle(Color.white)
                        Text("MAC HEALTH · BY ATELIER ASTRA")
                            .font(.system(size: 7.5, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(vm.themeID.accent.opacity(0.80))
                    }
                    Spacer()
                    Text(vm.thermalLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color(red: 0.35, green: 0.90, blue: 0.65))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(red: 0.35, green: 0.90, blue: 0.65).opacity(0.14)))
                }

                // 3 Compact Telemetry Tiles
                HStack(spacing: 8) {
                    miniMetric(title: "FREE DISK", value: ByteFormat.compactGB(vm.storage.availableBytes), tint: vm.themeID.accent)
                    miniMetric(title: "MEMORY", value: "\(Int((vm.memory.usedFraction * 100).rounded()))%", tint: vm.themeID.secondaryAccent)
                    miniMetric(title: "CPU", value: "\(Int(vm.cpu.totalPercent.rounded()))%", tint: Color.white)
                }

                // Reclaimable Banner
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Reclaimable Junk")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.65))
                        Text(ByteFormat.string(vm.smartCareSelectedBytes))
                            .font(.system(size: 18, weight: .light))
                            .monospacedDigit()
                            .foregroundStyle(Color.white)
                    }
                    Spacer()
                    Button {
                        Task { await vm.runSmartCareScan() }
                    } label: {
                        Text(vm.isScanningSmartCare ? "Scanning…" : "Scan Now")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(vm.themeID.accent))
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.16)

                Divider().overlay(Color.white.opacity(0.08))

                HStack(spacing: 6) {
                    Button {
                        vm.showMainWindow()
                    } label: {
                        Label("Studio", systemImage: "macwindow")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.90))
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 6)
                            .liquidGlass(in: Capsule(), tint: vm.themeID.accent, fillOpacity: 0.16)
                    }
                    .buttonStyle(.plain)

                    Button {
                        vm.showMainWindow()
                        vm.showEmptyTrashConfirmation = true
                    } label: {
                        Label(vm.trashItemCount > 0 ? "Trash \(ByteFormat.string(vm.trashBytes))" : "Trash", systemImage: "trash")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(vm.trashItemCount > 0 ? vm.themeID.secondaryAccent : Color.white.opacity(0.45))
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 6)
                            .liquidGlass(in: Capsule(), tint: vm.trashItemCount > 0 ? vm.themeID.secondaryAccent : .white, fillOpacity: 0.14)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.trashItemCount == 0)

                    Button {
                        Task { await vm.runMaintenance(.flushDNS) }
                    } label: {
                        Label("DNS", systemImage: "network")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.80))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.12)
                    }
                    .buttonStyle(.plain)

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
            .padding(16)
        }
        .frame(width: 318)
        .preferredColorScheme(.dark)
    }

    private func miniMetric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(Color.white.opacity(0.45))
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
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
