import LusterCore
import SwiftUI

/// Full-width Paper & Blackboard editorial cleanup ledger used by both Smart Care and Developer Junk.
/// Features a serif hero readout, precision tick-mark DraftingRulerMeter, joined toolchain index strip,
/// Docker Inspector, Local LLM Dead Weights Inspector, Simulator Runtimes, and flat hairline-ruled rows.
struct JunkCleanupStudioView: View {
    let vm: LusterViewModel
    let isDevMode: Bool
    let palette: StudioPalette

    @State private var confirmCleanAlert = false
    @State private var runtimeToDelete: SimulatorRuntimeItem?
    @State private var showRuntimesExpanded = false
    @State private var showDockerExpanded = false
    @State private var showLLMExpanded = false
    @State private var confirmPruneVolumesAlert = false
    @State private var volumeToDelete: DockerVolumeItem?
    @State private var llmItemToDelete: LocalLLMItem?
    @State private var showSpotlessCategories = false

    private var groups: [CleanCategoryGroup] {
        isDevMode ? vm.cleanup.devJunkGroups : vm.cleanup.smartCareGroups
    }

    private var activeGroups: [CleanCategoryGroup] {
        groups.filter { !$0.items.isEmpty }.sorted { $0.totalBytes > $1.totalBytes }
    }

    private var cleanGroups: [CleanCategoryGroup] {
        groups.filter { $0.items.isEmpty }
    }

    private var isScanning: Bool {
        isDevMode ? vm.cleanup.isScanningDevJunk : vm.cleanup.isScanningSmartCare
    }

    private var scanStage: String {
        isDevMode ? vm.cleanup.devJunkScanStage : vm.cleanup.smartCareScanStage
    }

    private var isCleaning: Bool {
        isDevMode ? vm.cleanup.isCleaningDevJunk : vm.cleanup.isCleaningSmartCare
    }

    private var hasScanned: Bool {
        isDevMode ? vm.cleanup.hasScannedDevJunk : vm.cleanup.hasScannedSmartCare
    }

    private var totalBytes: Int64 {
        isDevMode ? vm.cleanup.devJunkTotalBytes : vm.cleanup.smartCareTotalBytes
    }

    private var selectedBytes: Int64 {
        isDevMode ? vm.cleanup.devJunkSelectedBytes : vm.cleanup.smartCareSelectedBytes
    }

    private var selectedItems: [CleanableItem] {
        isDevMode ? vm.cleanup.devJunkSelectedItems : vm.cleanup.smartCareSelectedItems
    }

    private var selectedCount: Int { selectedItems.count }

    private var includesTrashItems: Bool {
        selectedItems.contains { $0.category == .trashBin }
    }

    /// Combines file junk + safe dead Docker + dead Local LLM bytes for Dev Mode's hero metric.
    private var heroDisplayBytes: Int64 {
        if selectedBytes > 0 { return selectedBytes }
        if isDevMode {
            return totalBytes + vm.cleanup.dockerOverview.safeDeadReclaimableBytes + vm.cleanup.localLLMOverview.deadBytes
        }
        return totalBytes
    }

    private var rulerSegments: [DraftingRulerMeter.Segment] {
        let denom = max(Int64(1), totalBytes)
        if activeGroups.isEmpty {
            let used = vm.telemetry.storage.usedFraction
            return [
                .init(id: "disk-used", fraction: used, color: palette.sage.opacity(0.65))
            ]
        }
        let colors = [palette.amber, palette.sage, palette.terracotta, palette.slate, palette.plum]
        return Array(activeGroups.prefix(4).enumerated()).map { idx, g in
            DraftingRulerMeter.Segment(
                id: g.kind.rawValue,
                fraction: Double(g.totalBytes) / Double(denom),
                color: colors[idx % colors.count]
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heroHeaderBand
                .padding(.horizontal, 28)
                .padding(.top, 26)
                .padding(.bottom, 16)

            Rectangle().fill(palette.hairline).frame(height: 1)

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isDevMode {
                        devToolchainIndexStrip
                            .padding(.horizontal, 28)
                            .padding(.top, 16)
                            .padding(.bottom, 10)
                    }

                    // Toolbar Strip (Safe / None / Idle >30d / Item count)
                    ledgerFilterBar
                        .padding(.horizontal, 28)
                        .padding(.vertical, 10)

                    Rectangle().fill(palette.hairline).frame(height: 0.85)
                        .padding(.horizontal, 28)

                    if isDevMode && vm.cleanup.dockerOverview.isDaemonRunning {
                        dockerInspectorSection
                            .padding(.horizontal, 28)
                    }

                    if isDevMode && !vm.cleanup.localLLMOverview.isEmpty {
                        localLLMInspectorSection
                            .padding(.horizontal, 28)
                    }

                    if isDevMode && !vm.cleanup.simulatorRuntimes.isEmpty {
                        simulatorRuntimesSection
                            .padding(.horizontal, 28)
                    }

                    // Actionable non-empty categories sorted largest first
                    ForEach(activeGroups) { group in
                        categoryLedgerSection(group)
                            .padding(.horizontal, 28)
                    }

                    if hasScanned && activeGroups.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.sage)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(isDevMode ? "All scanned build caches are spotless" : "Your Mac caches are spotless")
                                    .font(.system(size: 14, design: .serif))
                                    .foregroundStyle(palette.inkPrimary)
                                Text("Nothing reclaimable detected across \(cleanGroups.count) scanned categories.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 20)
                    }

                    // Collapsible spotless footer
                    if !cleanGroups.isEmpty {
                        spotlessFooter
                            .padding(.horizontal, 28)
                            .padding(.top, 10)
                            .padding(.bottom, 24)
                    }

                    if !hasScanned && !isScanning {
                        Text("Click Rescan to inspect reclaimable space.")
                            .font(.system(size: 13.5, design: .serif))
                            .italic()
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 28)
                            .padding(.top, 36)
                    }
                }
                .padding(.bottom, 28)
            }
        }
        .onAppear {
            if isDevMode && !vm.cleanup.hasScannedDevJunk && !vm.cleanup.isScanningDevJunk {
                Task { await vm.runDevJunkScan() }
            }
        }
        .alert(
            vm.prefs.moveToTrashOnly ? "Move Selected Items to Trash?" : "Permanently Remove Selected Items?",
            isPresented: $confirmCleanAlert
        ) {
            Button("Cancel", role: .cancel) {}
            Button(vm.prefs.moveToTrashOnly ? "Move to Trash" : "Clean Now", role: .destructive) {
                Task { await vm.cleanSelected(inDev: isDevMode) }
            }
        } message: {
            Text(cleanAlertMessage)
        }
        .alert("Delete Simulator Runtime?", isPresented: Binding(
            get: { runtimeToDelete != nil },
            set: { if !$0 { runtimeToDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) { runtimeToDelete = nil }
            Button("Delete Runtime", role: .destructive) {
                if let rt = runtimeToDelete {
                    runtimeToDelete = nil
                    Task { await vm.deleteSimulatorRuntime(rt) }
                }
            }
        } message: {
            if let rt = runtimeToDelete {
                Text("Permanently remove \(rt.displayName) (\(ByteFormat.string(rt.sizeBytes))) via xcrun simctl runtime delete? You can re-download it from Xcode Settings anytime.")
            }
        }
        .alert("Prune Unused Docker Volumes?", isPresented: $confirmPruneVolumesAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Prune Volumes", role: .destructive) {
                Task { await vm.pruneUnusedDockerVolumes() }
            }
        } message: {
            Text("Unused Docker volumes may still hold local database or app state (such as Postgres or Redis data). This permanently removes all volumes not attached to a container.")
        }
        .alert("Delete Docker Volume?", isPresented: Binding(
            get: { volumeToDelete != nil },
            set: { if !$0 { volumeToDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) { volumeToDelete = nil }
            Button("Delete Volume", role: .destructive) {
                if let vol = volumeToDelete {
                    volumeToDelete = nil
                    Task { await vm.removeDockerVolume(vol) }
                }
            }
        } message: {
            if let vol = volumeToDelete {
                Text("Permanently delete Docker volume “\(vol.name)” (\(ByteFormat.string(vol.sizeBytes)))? Volumes may contain database or app data.")
            }
        }
        .alert("Remove Local LLM Model?", isPresented: Binding(
            get: { llmItemToDelete != nil },
            set: { if !$0 { llmItemToDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) { llmItemToDelete = nil }
            Button(vm.prefs.moveToTrashOnly ? "Remove / Trash" : "Delete Model", role: .destructive) {
                if let item = llmItemToDelete {
                    llmItemToDelete = nil
                    Task { await vm.removeLocalLLMItem(item) }
                }
            }
        } message: {
            if let item = llmItemToDelete {
                Text("Remove \(item.provider.title) model “\(item.name)” (\(ByteFormat.string(item.sizeBytes)))? You can re-pull it anytime.")
            }
        }
    }

    private var cleanAlertMessage: String {
        let countText = ByteFormat.count(selectedCount, singular: "item")
        let sizeText = ByteFormat.string(selectedBytes)
        if !vm.prefs.moveToTrashOnly {
            return "\(countText) totaling \(sizeText) will be permanently deleted."
        }
        if includesTrashItems {
            return "\(countText) totaling \(sizeText) will be moved to Trash, and selected Trash items will be permanently emptied."
        }
        return "\(countText) totaling \(sizeText) will be safely moved to Trash (with instant ⌘Z Undo)."
    }

    // MARK: - Top Editorial Hero Band & Drafting Ruler

    private var heroHeaderBand: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isDevMode ? "DEVELOPER JUNK" : "SMART CARE")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(palette.inkTertiary)

                    HStack(alignment: .center, spacing: 12) {
                        Text(isScanning ? "Scanning…" : (isCleaning ? "Cleaning…" : ByteFormat.string(heroDisplayBytes)))
                            .font(.system(size: 40, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkPrimary)
                            .studioNumericRoll(value: heroDisplayBytes, enabled: vm.prefs.subtleMotionEnabled)

                        if isScanning || isCleaning {
                            StudioOrbIndicator(
                                kind: isCleaning ? .cleaning : .scanning,
                                palette: palette,
                                size: 24,
                                enabled: vm.prefs.subtleMotionEnabled
                            )
                            .padding(.leading, 2)
                            .offset(y: 1)
                        }
                    }

                    Text(heroSubtitle)
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkSecondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        confirmCleanAlert = true
                    } label: {
                        HStack(spacing: 7) {
                            if isCleaning {
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 15, enabled: vm.prefs.subtleMotionEnabled)
                            }
                            Text(isCleaning ? "Cleaning…" : (selectedCount > 0 ? "Clean \(ByteFormat.string(selectedBytes))" : "Clean Selected"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(selectedCount > 0 ? palette.ctaInk : palette.inkTertiary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(selectedCount > 0 ? palette.ctaFill : palette.surfaceSubtle)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(selectedCount > 0 ? palette.ctaFill : palette.hairline, lineWidth: 0.9)
                                )
                        )
                        .studioBorderBeam(
                            active: isCleaning,
                            enabled: vm.prefs.subtleMotionEnabled,
                            cornerRadius: 6,
                            tint: palette.amber,
                            secondaryTint: palette.sage,
                            lineWidth: 1.35,
                            duration: 1.8
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(selectedCount == 0 || isScanning || isCleaning)

                    Button {
                        Task {
                            if isDevMode {
                                await vm.runDevJunkScan()
                            } else {
                                await vm.runSmartCareScan()
                            }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            if isScanning {
                                StudioOrbIndicator(kind: .scanning, palette: palette, size: 15, enabled: vm.prefs.subtleMotionEnabled)
                            }
                            Text(isScanning ? "Scanning…" : "Rescan")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.clear)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(palette.hairlineStrong, lineWidth: 0.9)
                                )
                        )
                        .studioBorderBeam(
                            active: isScanning,
                            enabled: vm.prefs.subtleMotionEnabled,
                            cornerRadius: 6,
                            tint: palette.amber,
                            secondaryTint: palette.inkPrimary,
                            lineWidth: 1.25,
                            duration: 2.0
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(isScanning || isCleaning)
                }
            }

            // Full-width precision drafting tick-mark ruler
            DraftingRulerMeter(
                segments: rulerSegments,
                palette: palette,
                isScanning: isScanning
            )

            // Quiet inline monospace metrics footer beneath ruler
            HStack(spacing: 18) {
                inlineStat("FREE DISK", value: ByteFormat.compactGB(vm.telemetry.storage.availableBytes), tint: vm.telemetry.storage.isLowSpace ? palette.terracotta : palette.inkPrimary)
                inlineStat("FOUND", value: ByteFormat.string(totalBytes), tint: totalBytes > 0 ? palette.amber : palette.inkSecondary)
                inlineStat("PURGEABLE", value: ByteFormat.compactGB(vm.telemetry.storage.purgeableBytes), tint: palette.inkSecondary)
                inlineStat("LIFETIME FREED", value: ByteFormat.string(vm.prefs.totalReclaimedAllTime), tint: palette.sage)
                Spacer()
                Text(vm.prefs.moveToTrashOnly ? "Trash-first · ⌘Z Undo" : "Direct permanent delete")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
    }

    private var heroSubtitle: String {
        if isScanning { return scanStage }
        if selectedCount > 0 {
            return "\(ByteFormat.count(selectedCount, singular: "item")) selected to clear · \(vm.prefs.moveToTrashOnly ? "Trash-first safe mode" : "Permanent evict mode")"
        }
        if totalBytes > 0 {
            return isDevMode ? "opt-in developer artifacts available · review below" : "opt-in caches available · review below"
        }
        return "spotless across all scanned directories"
    }

    private func inlineStat(_ label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
        }
    }

    // MARK: - Dev Mode: Joined Chalk/Ink-Outlined Toolchain Index Strip

    private var devToolchainIndexStrip: some View {
        let tools = vm.cleanup.toolchainTools
        let deadLLMBytes = vm.cleanup.localLLMOverview.deadBytes
        let deadLLMCount = vm.cleanup.localLLMOverview.deadItems.count

        return HStack(spacing: 0) {
            ForEach(Array(tools.enumerated()), id: \.element.id) { idx, tool in
                let running = vm.cleanup.runningToolchainAction == tool.kind
                let badge = tool.detailBadge ?? (tool.isAvailable ? "Ready" : "Not installed")
                Button {
                    Task { await vm.runToolchainAction(tool.kind) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            if running {
                                StudioOrbIndicator(kind: .working, palette: palette, size: 13, enabled: vm.prefs.subtleMotionEnabled)
                            }
                            Text(tool.kind.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(tool.isAvailable ? palette.inkPrimary : palette.inkTertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.88)
                        }
                        Text(badge)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(
                                tool.isAvailable
                                    ? (badge.contains("dead") || badge.contains("reclaimable") ? palette.amber : palette.inkSecondary)
                                    : palette.inkTertiary
                            )
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!tool.isAvailable || vm.cleanup.runningToolchainAction != nil)
                .help(tool.kind.subtitle)

                if idx < tools.count - 1 || deadLLMCount > 0 {
                    Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)
                }
            }

            if deadLLMCount > 0 {
                Button {
                    Task { await vm.pruneDeadLLMFiles() }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            if vm.cleanup.isPruningDeadLLMFiles {
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 13, enabled: vm.prefs.subtleMotionEnabled)
                            }
                            Text("Dead Local LLMs")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                        }
                        Text(ByteFormat.string(deadLLMBytes))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(palette.amber)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(vm.cleanup.isPruningDeadLLMFiles)
                .help("Remove orphaned Ollama blobs & interrupted LLM downloads")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(palette.surfaceSubtle)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(palette.hairlineStrong, lineWidth: 0.85)
        )
        .studioBorderBeam(
            active: vm.cleanup.runningToolchainAction != nil || vm.cleanup.isPruningDeadLLMFiles,
            enabled: vm.prefs.subtleMotionEnabled,
            cornerRadius: 6,
            tint: palette.amber,
            secondaryTint: palette.sage,
            lineWidth: 1.25,
            duration: 2.2
        )
    }

    // MARK: - Ledger Controls Row

    private var ledgerFilterBar: some View {
        let totalItemCount = groups.reduce(0) { $0 + $1.items.count }

        return HStack(spacing: 10) {
            Text(isDevMode ? "RECLAIMABLE TOOLCHAINS & BUILD CACHES" : "RECLAIMABLE CATEGORIES")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(palette.inkTertiary)

            Text("·  Right-click any item to exclude")
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkTertiary)

            Spacer()

            if isDevMode && vm.cleanup.staleProjectArtifactCount > 0 {
                Button {
                    vm.selectStaleProjects(olderThanDays: 30)
                } label: {
                    Text("Select Idle >30d (\(vm.cleanup.staleProjectArtifactCount))")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.amber.opacity(0.45), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 0) {
                Button("Safe") {
                    vm.cleanup.selectRecommended(inDev: isDevMode)
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .buttonStyle(.plain)

                Rectangle().fill(palette.hairlineStrong).frame(width: 0.75, height: 12)

                Button("None") {
                    vm.cleanup.deselectAll(inDev: isDevMode)
                }
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .buttonStyle(.plain)
            }
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.hairlineStrong, lineWidth: 0.8))

            Text(ByteFormat.count(totalItemCount, singular: "item"))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
        }
    }

    // MARK: - Flat Hairline-Ruled Category Section

    private func categoryLedgerSection(_ group: CleanCategoryGroup) -> some View {
        let checkState: StudioCheckbox.CheckState = group.allSelected
            ? .checked
            : (group.selectedCount > 0 ? .partial : .unchecked)

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                StudioCheckbox(state: checkState, palette: palette) {
                    vm.cleanup.toggleCategorySelection(group.kind, inDev: isDevMode)
                }
                .disabled(group.items.isEmpty)

                Button {
                    withAnimation(vm.prefs.subtleMotionEnabled ? .spring(response: 0.28, dampingFraction: 0.88) : .easeOut(duration: 0.14)) {
                        vm.cleanup.toggleCategoryExpanded(group.kind, inDev: isDevMode)
                    }
                } label: {
                    HStack(spacing: 9) {
                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 7) {
                                Text(group.kind.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(palette.inkPrimary)

                                if !group.kind.defaultSelected && !group.items.isEmpty {
                                    StudioStampBadge(text: "OPT-IN", tint: palette.amber)
                                } else if group.selectedCount > 0 {
                                    StudioStampBadge(text: "SAFE", tint: palette.sage)
                                }
                            }
                            Text("\(ByteFormat.count(group.items.count, singular: "item")) · \(group.kind.subtitle)")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text(ByteFormat.string(group.totalBytes))
                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)

                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .rotationEffect(.degrees(group.isExpanded ? 180 : 0))
                            .frame(width: 18)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 11)
            .studioLedgerRow(palette: palette)

            if group.isExpanded && !group.items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(group.items) { item in
                        cleanableItemRow(item, category: group.kind)
                    }
                }
                .transition(.opacity.combined(with: .offset(y: -4)))
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)
        }
    }

    private func cleanableItemRow(_ item: CleanableItem, category: CleanCategoryKind) -> some View {
        HStack(spacing: 10) {
            StudioCheckbox(state: item.isSelected ? .checked : .unchecked, palette: palette) {
                vm.cleanup.toggleItemSelection(itemID: item.id, category: category, inDev: isDevMode)
            }
            .padding(.leading, 22)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let warn = item.warningNote {
                        StudioStampBadge(text: warn.uppercased(), tint: palette.amber)
                    }

                    if let days = item.idleDays, days >= 30 {
                        StudioStampBadge(text: "IDLE \(days)D", tint: palette.slate)
                    }
                }
                Text(ByteFormat.abbreviateHome(item.path))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(ByteFormat.string(item.sizeBytes, approximate: item.isApproximate))
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 4) {
                Button {
                    QuickLookCoordinator.shared.preview(path: item.path)
                } label: {
                    Image(systemName: "eye")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Quick Look Preview")

                Button {
                    vm.revealInFinder(item.path)
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")

                Button {
                    vm.excludeFromScans(path: item.path, name: item.name)
                } label: {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Never Clean (exclude forever)")
            }
        }
        .padding(.vertical, 7)
        .studioLedgerRow(palette: palette)
        .contextMenu {
            Button("Quick Look Preview") { QuickLookCoordinator.shared.preview(path: item.path) }
            Button("Reveal in Finder") { vm.revealInFinder(item.path) }
            Divider()
            Button("Never Clean This Path") { vm.excludeFromScans(path: item.path, name: item.name) }
        }
    }

    // MARK: - Dev Mode: Docker Engine / OrbStack / Colima Inspector

    private var dockerInspectorSection: some View {
        let docker = vm.cleanup.dockerOverview

        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) { showDockerExpanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "cube.box")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.slate)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("Docker Inspector")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                            StudioStampBadge(text: docker.runtimeLabel.uppercased(), tint: palette.slate)
                            if docker.runningContainers.count > 0 {
                                StudioStampBadge(text: "\(docker.runningContainers.count) RUNNING", tint: palette.sage)
                            }
                        }
                        Text("\(ByteFormat.count(docker.images.count, singular: "image")) · \(ByteFormat.count(docker.containers.count, singular: "container")) · \(ByteFormat.count(docker.volumes.count, singular: "volume")) · \(ByteFormat.string(docker.totalReclaimableBytes)) reclaimable")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(ByteFormat.string(docker.totalUsedBytes))
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: showDockerExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 18)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .studioLedgerRow(palette: palette)

            if showDockerExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    if !docker.diskSummary.isEmpty {
                        HStack(spacing: 0) {
                            ForEach(Array(docker.diskSummary.enumerated()), id: \.element.id) { idx, row in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.type.uppercased())
                                        .font(.system(size: 8, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(palette.inkTertiary)
                                    Text(ByteFormat.string(row.sizeBytes))
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(palette.inkPrimary)
                                    Text(row.reclaimableBytes > 0 ? "\(ByteFormat.string(row.reclaimableBytes)) freeable" : "0 KB freeable")
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(row.reclaimableBytes > 0 ? palette.amber : palette.inkTertiary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)

                                if idx < docker.diskSummary.count - 1 {
                                    Rectangle().fill(palette.hairline).frame(width: 0.75)
                                }
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairline, lineWidth: 0.8))
                    }

                    if !docker.containers.isEmpty {
                        dockerSubheader("CONTAINERS (\(docker.containers.count))")
                        ForEach(docker.containers) { c in dockerContainerRow(c) }
                    }

                    if !docker.images.isEmpty {
                        dockerSubheader("IMAGES (\(docker.images.count))")
                        ForEach(docker.images) { img in dockerImageRow(img) }
                    }

                    if !docker.volumes.isEmpty {
                        HStack {
                            HStack(spacing: 6) {
                                dockerSubheader("VOLUMES (\(docker.volumes.count))")
                                StudioStampBadge(text: "OPT-IN · MAY HOLD DB DATA", tint: palette.amber)
                            }
                            Spacer()
                            if !docker.unusedVolumes.isEmpty {
                                Button(vm.cleanup.isPruningDockerVolumes ? "Pruning…" : "Prune Unused Volumes") {
                                    confirmPruneVolumesAlert = true
                                }
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.amber)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.amber.opacity(0.5), lineWidth: 0.8))
                                .buttonStyle(.plain)
                                .disabled(vm.cleanup.isPruningDockerVolumes)
                            }
                        }
                        ForEach(docker.volumes) { vol in dockerVolumeRow(vol) }
                    }

                    if !docker.hasInspectableItems {
                        Text("Docker is spotless — 0 images, 0 containers, and 0 volumes.")
                            .font(.system(size: 11.5, design: .serif))
                            .italic()
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
                .padding(.leading, 32)
                .padding(.bottom, 12)
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)
        }
    }

    private func dockerSubheader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
            .tracking(1.0)
            .foregroundStyle(palette.inkTertiary)
    }

    private func dockerContainerRow(_ c: DockerContainerItem) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(c.isRunning ? palette.sage : palette.inkTertiary)
                .frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text(c.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text("\(c.image) · \(c.status)")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            Spacer()
            if c.sizeBytes > 0 {
                Text(ByteFormat.string(c.sizeBytes))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
            }
            if vm.cleanup.busyDockerID == c.id {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
            } else if c.isRunning {
                Button("Stop") { Task { await vm.stopOrKillDockerContainer(c, forceKill: false) } }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.amber)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.amber.opacity(0.45), lineWidth: 0.75))
                    .buttonStyle(.plain)
                Button("Kill") { Task { await vm.stopOrKillDockerContainer(c, forceKill: true) } }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.terracotta)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.terracotta.opacity(0.45), lineWidth: 0.75))
                    .buttonStyle(.plain)
            } else {
                Button { Task { await vm.removeDockerContainer(c) } } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Remove stopped container")
            }
        }
        .padding(.vertical, 3)
    }

    private func dockerImageRow(_ img: DockerImageItem) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(img.displayName)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if img.isDangling {
                        StudioStampBadge(text: "DEAD", tint: palette.amber)
                    } else if img.isInUse {
                        StudioStampBadge(text: "IN USE", tint: palette.sage)
                    }
                }
                Text("\(img.shortID) · \(img.createdSince)")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
            }
            Spacer()
            Text(ByteFormat.string(img.sizeBytes))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
            if vm.cleanup.busyDockerID == img.id {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
            } else if !img.isInUse {
                Button { Task { await vm.removeDockerImage(img) } } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Remove unused Docker image (docker rmi)")
            }
        }
        .padding(.vertical, 3)
    }

    private func dockerVolumeRow(_ vol: DockerVolumeItem) -> some View {
        HStack(spacing: 8) {
            Text(vol.name)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            if vol.isInUse {
                StudioStampBadge(text: "MOUNTED", tint: palette.sage)
            }
            Spacer()
            Text(ByteFormat.string(vol.sizeBytes))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
            if vm.cleanup.busyDockerID == vol.name {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
            } else if !vol.isInUse {
                Button { volumeToDelete = vol } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Delete unused Docker volume…")
            }
        }
        .padding(.vertical, 2.5)
    }

    // MARK: - Dev Mode: Local LLM Models & Dead Weights Inspector

    private var localLLMInspectorSection: some View {
        let llms = vm.cleanup.localLLMOverview

        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) { showLLMExpanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.plum)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("Local LLM Models & Dead Weights")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                            if llms.deadBytes > 0 {
                                StudioStampBadge(text: "\(ByteFormat.string(llms.deadBytes)) DEAD", tint: palette.amber)
                            }
                            if !llms.staleModels.isEmpty {
                                StudioStampBadge(text: "\(llms.staleModels.count) IDLE >45D", tint: palette.plum)
                            }
                        }
                        Text("\(llms.detectedProviders.map(\.title).joined(separator: " · ")) · \(ByteFormat.count(llms.installedModels.count, singular: "model")) · \(ByteFormat.count(llms.deadItems.count, singular: "dead blob/partial"))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(ByteFormat.string(llms.totalBytes))
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: showLLMExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 18)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .studioLedgerRow(palette: palette)

            if showLLMExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    if !llms.deadItems.isEmpty {
                        HStack {
                            Text("\(ByteFormat.count(llms.deadItems.count, singular: "dead partial / orphan blob")) · \(ByteFormat.string(llms.deadBytes)) safe to reclaim")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.amber)
                            Spacer()
                            Button {
                                Task { await vm.pruneDeadLLMFiles() }
                            } label: {
                                Text(vm.cleanup.isPruningDeadLLMFiles ? "Cleaning…" : "Prune Dead Files")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(palette.ctaInk)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(RoundedRectangle(cornerRadius: 4).fill(palette.ctaFill))
                            }
                            .buttonStyle(StudioTactileButtonStyle())
                            .disabled(vm.cleanup.isPruningDeadLLMFiles)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.amber.opacity(0.45), lineWidth: 0.8))
                    }

                    ForEach(llms.items) { item in
                        localLLMRow(item)
                    }
                }
                .padding(.leading, 32)
                .padding(.bottom, 12)
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)
        }
    }

    private func localLLMRow(_ item: LocalLLMItem) -> some View {
        let badgeColor = item.health.isDeadJunk ? palette.amber : palette.plum
        let badgeText: String? = if let label = item.health.badgeLabel {
            (item.health == .staleModel && item.idleDays != nil) ? "IDLE \(item.idleDays!)D" : label
        } else {
            nil
        }

        return HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    StudioStampBadge(text: item.provider.title.uppercased(), tint: palette.inkSecondary)
                    if let badgeText {
                        StudioStampBadge(text: badgeText, tint: badgeColor)
                    }
                }
                Text(item.detail)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            Spacer()
            Text(ByteFormat.string(item.sizeBytes))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)

            if !item.path.isEmpty {
                Button { vm.revealInFinder(item.path) } label: {
                    Image(systemName: "folder").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")
            }

            if vm.cleanup.busyLLMItemID == item.id {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
            } else {
                Button {
                    if item.health.isDeadJunk {
                        Task { await vm.removeLocalLLMItem(item) }
                    } else {
                        llmItemToDelete = item
                    }
                } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(item.health.isDeadJunk ? "Remove dead file" : "Remove local LLM model…")
            }
        }
        .padding(.vertical, 3.5)
    }

    // MARK: - Dev Mode: Simulator Runtimes Section

    private var simulatorRuntimesSection: some View {
        let totalRuntimeBytes = vm.cleanup.simulatorRuntimes.reduce(Int64(0)) { $0 + $1.sizeBytes }

        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) { showRuntimesExpanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "cpu")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.slate)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("Xcode Simulator Runtimes")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                            StudioStampBadge(text: "SIMCTL", tint: palette.slate)
                        }
                        Text("\(ByteFormat.count(vm.cleanup.simulatorRuntimes.count, singular: "installed runtime")) · Inspect & delete unused OS images")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Text(ByteFormat.string(totalRuntimeBytes))
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: showRuntimesExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 18)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .studioLedgerRow(palette: palette)

            if showRuntimesExpanded {
                VStack(spacing: 4) {
                    ForEach(vm.cleanup.simulatorRuntimes) { rt in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(rt.displayName)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                Text("\(rt.state) · \(rt.id)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Text(ByteFormat.string(rt.sizeBytes))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                            if vm.cleanup.deletingRuntimeID == rt.id {
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 14, enabled: vm.prefs.subtleMotionEnabled)
                            } else if rt.isDeletable {
                                Button { runtimeToDelete = rt } label: {
                                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(.leading, 32)
                .padding(.bottom, 10)
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)
        }
    }

    // MARK: - Collapsible Spotless Footer

    private var spotlessFooter: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    showSpotlessCategories.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.sage)
                    Text("\(ByteFormat.count(cleanGroups.count, singular: "spotless category", plural: "spotless categories")) · 0 KB")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    Image(systemName: showSpotlessCategories ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showSpotlessCategories {
                ForEach(cleanGroups) { group in
                    categoryLedgerSection(group)
                }
            }
        }
    }
}
