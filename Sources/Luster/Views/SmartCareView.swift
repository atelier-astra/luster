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
    @State private var showPodmanExpanded = false
    @State private var showLLMExpanded = false
    @State private var volumePruneEngine: ContainerEngineKind?
    @State private var volumeToDelete: (volume: DockerVolumeItem, engine: ContainerEngineKind)?
    @State private var machineToDelete: PodmanMachineItem?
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

    private var lastScanAt: Date? {
        isDevMode ? vm.cleanup.lastDevJunkScanAt : vm.cleanup.lastSmartCareScanAt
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

    /// Combines file junk + safe dead Docker/Podman + dead Local LLM bytes for Dev Mode's hero metric.
    private var heroDisplayBytes: Int64 {
        if selectedBytes > 0 { return selectedBytes }
        if isDevMode {
            return totalBytes
                + vm.cleanup.dockerOverview.safeDeadReclaimableBytes
                + vm.cleanup.podmanOverview.safeDeadReclaimableBytes
                + vm.cleanup.localLLMOverview.deadBytes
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
                    } else {
                        smartCareVitalsIndexStrip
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
                        containerInspectorSection(vm.cleanup.dockerOverview, isExpanded: $showDockerExpanded)
                            .padding(.horizontal, 28)
                    }

                    if isDevMode && (vm.cleanup.podmanOverview.isDaemonRunning || !vm.cleanup.podmanOverview.machines.isEmpty) {
                        containerInspectorSection(vm.cleanup.podmanOverview, isExpanded: $showPodmanExpanded)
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
                            .padding(.bottom, isDevMode ? 24 : 12)
                    }

                    if !hasScanned && !isScanning {
                        Text("Click Rescan to inspect reclaimable space.")
                            .font(.system(size: 13.5, design: .serif))
                            .italic()
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 28)
                            .padding(.top, 20)
                            .padding(.bottom, 12)
                    }

                    if !isDevMode {
                        smartCareInsightsSection
                            .padding(.horizontal, 28)
                            .padding(.top, 14)

                        smartCareBottomSplit
                            .padding(.horizontal, 28)
                            .padding(.top, 18)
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
        .alert(
            "Prune Unused \(volumePruneEngine?.title ?? "Container") Volumes?",
            isPresented: Binding(
                get: { volumePruneEngine != nil },
                set: { if !$0 { volumePruneEngine = nil } }
            ),
            presenting: volumePruneEngine
        ) { engine in
            Button("Cancel", role: .cancel) { volumePruneEngine = nil }
            Button("Prune Volumes", role: .destructive) {
                let target = engine
                volumePruneEngine = nil
                Task { await vm.pruneUnusedDockerVolumes(engine: target) }
            }
        } message: { engine in
            Text("Unused \(engine.title) volumes may still hold local database or app state (such as Postgres or Redis data). This permanently removes all volumes not attached to a container.")
        }
        .alert(
            "Delete \(volumeToDelete?.engine.title ?? "Container") Volume?",
            isPresented: Binding(
                get: { volumeToDelete != nil },
                set: { if !$0 { volumeToDelete = nil } }
            ),
            presenting: volumeToDelete
        ) { target in
            Button("Cancel", role: .cancel) { volumeToDelete = nil }
            Button("Delete Volume", role: .destructive) {
                let pair = target
                volumeToDelete = nil
                Task { await vm.removeDockerVolume(pair.volume, engine: pair.engine) }
            }
        } message: { target in
            Text("Permanently delete \(target.engine.title) volume “\(target.volume.name)” (\(ByteFormat.string(target.volume.sizeBytes)))? Volumes may contain database or app data.")
        }
        .alert(
            "Remove Podman Machine?",
            isPresented: Binding(
                get: { machineToDelete != nil },
                set: { if !$0 { machineToDelete = nil } }
            ),
            presenting: machineToDelete
        ) { machine in
            Button("Cancel", role: .cancel) { machineToDelete = nil }
            Button("Remove Machine", role: .destructive) {
                let target = machine
                machineToDelete = nil
                Task { await vm.removePodmanMachine(target) }
            }
        } message: { machine in
            Text("Permanently remove Podman VM “\(machine.name)” (\(ByteFormat.string(machine.diskBytes)) on disk) via podman machine rm -f? All images, containers, and volumes inside this VM will be deleted.")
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
                    HStack(spacing: 7) {
                        Text(isDevMode ? "DEVELOPER JUNK" : "SMART CARE")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .tracking(1.4)
                            .foregroundStyle(palette.inkTertiary)

                        if let lastScan = lastScanAt, !isScanning {
                            TimelineView(.everyMinute) { ctx in
                                Text("· Updated \(ByteFormat.relativeUpdated(since: lastScan, now: ctx.date))")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                        }
                    }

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
                                size: 30,
                                enabled: vm.prefs.subtleMotionEnabled
                            )
                            .padding(.leading, 4)
                            .offset(y: 2)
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
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 17, enabled: vm.prefs.subtleMotionEnabled)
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
                                StudioOrbIndicator(kind: .scanning, palette: palette, size: 17, enabled: vm.prefs.subtleMotionEnabled)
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
                    .help(isDevMode ? "Rescan developer caches, Docker, Podman & local LLMs" : "Rescan caches & logs (⌘R) · Auto-refresh: \(vm.prefs.smartCareAutoRefresh.title)")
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

    // MARK: - Smart Care: Live Mac Vitals Index Strip

    private var smartCareVitalsIndexStrip: some View {
        let cpuText: String = vm.telemetry.hasCPUReading
            ? "\(Int(vm.telemetry.cpu.totalPercent.rounded()))% · \(vm.telemetry.thermal.shortLabel)"
            : "Sampling…"
        let cpuColor: Color = switch vm.telemetry.thermal {
        case .nominal: palette.sage
        case .fair: palette.amber
        case .serious, .critical: palette.terracotta
        }

        let memPct = Int((vm.telemetry.memory.usedFraction * 100).rounded())
        let memText = "\(memPct)% · \(vm.telemetry.memory.pressureLevel.label)"
        let memColor: Color = switch vm.telemetry.memory.pressureLevel {
        case .normal: palette.sage
        case .warn: palette.amber
        case .critical: palette.terracotta
        }

        let portCount = vm.telemetry.listeningPorts.count
        let lanExposed = vm.telemetry.listeningPorts.contains(where: \.isExposedToNetwork)
        let portsText = portCount > 0 ? "\(portCount) listening" : "No listeners"
        let portsColor: Color = lanExposed ? palette.amber : (portCount > 0 ? palette.inkPrimary : palette.inkSecondary)

        let hasTrash = vm.cleanup.trashItemCount > 0
        let fourthTitle = hasTrash ? "Trash Bin" : "APFS Purgeable"
        let fourthValue = hasTrash
            ? "\(ByteFormat.string(vm.cleanup.trashBytes)) · Empty"
            : "\(ByteFormat.compactGB(vm.telemetry.storage.purgeableBytes)) snapshots"
        let fourthColor: Color = hasTrash
            ? palette.terracotta
            : (vm.telemetry.storage.purgeableBytes > 2_000_000_000 ? palette.amber : palette.inkSecondary)

        return HStack(spacing: 0) {
            vitalsCell(title: "CPU & Thermal", value: cpuText, valueColor: cpuColor, help: "Open Live Monitor CPU telemetry (⌘5)") {
                vm.isShowingSettings = false
                vm.selectedTab = .monitor
                Task { await vm.telemetry.selectMonitorLedgerTab(.cpu) }
            }

            Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)

            vitalsCell(title: "Memory Pressure", value: memText, valueColor: memColor, help: "Open Live Monitor Memory breakdown (⌘5)") {
                vm.isShowingSettings = false
                vm.selectedTab = .monitor
                Task { await vm.telemetry.selectMonitorLedgerTab(.memory) }
            }

            Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)

            vitalsCell(title: "Active Ports", value: portsText, valueColor: portsColor, help: "Inspect listening TCP ports & stop local servers") {
                vm.isShowingSettings = false
                vm.selectedTab = .monitor
                Task { await vm.telemetry.selectMonitorLedgerTab(.ports) }
            }

            Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)

            vitalsCell(
                title: fourthTitle,
                value: fourthValue,
                valueColor: fourthColor,
                help: hasTrash ? "Empty Trash permanently" : "Inspect local APFS Time Machine snapshots"
            ) {
                if hasTrash {
                    vm.showEmptyTrashConfirmation = true
                } else {
                    vm.isShowingSettings = false
                    vm.selectedTab = .monitor
                    Task { await vm.runMaintenance(.inspectLocalSnapshots) }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(palette.surfaceSubtle)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(palette.hairlineStrong, lineWidth: 0.85)
        )
    }

    private func vitalsCell(
        title: String,
        value: String,
        valueColor: Color,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                Text(value)
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 7.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Smart Care: Cross-Studio Insights & Bottom Split

    private var smartCareInsightsSection: some View {
        let devReclaimable = vm.cleanup.devJunkTotalBytes
            + vm.cleanup.dockerOverview.safeDeadReclaimableBytes
            + vm.cleanup.podmanOverview.safeDeadReclaimableBytes
            + vm.cleanup.localLLMOverview.deadBytes
        let devSubtitle: String = vm.cleanup.hasScannedDevJunk
            ? (devReclaimable > 0
                ? "\(ByteFormat.string(devReclaimable)) reclaimable across Docker, Podman, Local LLMs, Xcode & project builds"
                : "Developer toolchains, containers & local LLM stores look spotless")
            : "Inspect Docker & Podman images, Ollama orphan blobs, Xcode DerivedData & stale builds"

        let dupBytes = vm.spaceLens.duplicatesTotalReclaimableBytes
        let lensSubtitle: String = vm.spaceLens.hasScannedDuplicates && dupBytes > 0
            ? "\(ByteFormat.string(dupBytes)) in \(ByteFormat.count(vm.spaceLens.duplicateGroups.count, singular: "exact duplicate set")) · plus visual Treemap"
            : "Explore folder treemap, hunt files over 50 MB, and verify exact SHA-256 duplicates"

        let appsSubtitle: String = vm.apps.hasScanned
            ? "\(ByteFormat.count(vm.apps.installedApps.count, singular: "app")) · \(ByteFormat.count(vm.apps.orphanedLeftovers.count, singular: "orphaned leftover")) · \(ByteFormat.count(vm.apps.launchAgents.count, singular: "launch agent"))"
            : "Audit installed app footprints, orphaned Library leftovers & background login agents"

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("STUDIO CARE OPPORTUNITIES")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                Text("Jump directly to specialized tools")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.bottom, 8)

            Rectangle().fill(palette.hairline).frame(height: 0.85)

            if !vm.cleanup.hasFullDiskAccess {
                insightRow(
                    icon: "lock.shield",
                    iconTint: palette.amber,
                    title: "Unlock Full Disk Access",
                    subtitle: "Allows Luster to inspect Safari caches, Mail previews & local iOS device backups",
                    badge: "RECOMMENDED",
                    badgeTint: palette.amber,
                    actionLabel: "Grant Access"
                ) {
                    vm.openFullDiskAccessSettings()
                }
                Rectangle().fill(palette.hairline).frame(height: 0.75)
            }

            insightRow(
                icon: "hammer",
                iconTint: devReclaimable > 0 ? palette.amber : palette.slate,
                title: "Developer Junk, Containers & Local LLMs",
                subtitle: devSubtitle,
                badge: devReclaimable > 0 ? ByteFormat.string(devReclaimable) : nil,
                badgeTint: palette.amber,
                actionLabel: vm.cleanup.hasScannedDevJunk ? "Open Dev Junk" : "Scan Dev Junk"
            ) {
                vm.isShowingSettings = false
                vm.selectedTab = .devJunk
                if !vm.cleanup.hasScannedDevJunk && !vm.cleanup.isScanningDevJunk {
                    Task { await vm.runDevJunkScan() }
                }
            }
            Rectangle().fill(palette.hairline).frame(height: 0.75)

            insightRow(
                icon: "chart.pie",
                iconTint: dupBytes > 0 ? palette.amber : palette.plum,
                title: "Space Lens & Exact Duplicates",
                subtitle: lensSubtitle,
                badge: dupBytes > 0 ? ByteFormat.string(dupBytes) : nil,
                badgeTint: palette.amber,
                actionLabel: "Open Space Lens"
            ) {
                vm.isShowingSettings = false
                vm.selectedTab = .spaceLens
            }
            Rectangle().fill(palette.hairline).frame(height: 0.75)

            insightRow(
                icon: "square.grid.2x2",
                iconTint: vm.apps.orphanedLeftovers.isEmpty ? palette.sage : palette.amber,
                title: "Apps, Leftovers & Launch Agents",
                subtitle: appsSubtitle,
                badge: vm.apps.orphanedLeftovers.isEmpty ? nil : "\(vm.apps.orphanedLeftovers.count) LEFTOVERS",
                badgeTint: palette.amber,
                actionLabel: "Audit Apps"
            ) {
                vm.isShowingSettings = false
                vm.selectedTab = .apps
            }
            Rectangle().fill(palette.hairline).frame(height: 0.75)
        }
    }

    private func insightRow(
        icon: String,
        iconTint: Color,
        title: String,
        subtitle: String,
        badge: String?,
        badgeTint: Color,
        actionLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 12.5))
                    .foregroundStyle(iconTint)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        if let badge {
                            StudioStampBadge(text: badge, tint: badgeTint)
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    Text(actionLabel)
                        .font(.system(size: 10.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(palette.inkSecondary)
            }
            .padding(.vertical, 9.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .studioLedgerRow(palette: palette)
    }

    private var smartCareBottomSplit: some View {
        let quickTasks: [MaintenanceTaskKind] = [.flushDNS, .resetQuickLook, .inspectLocalSnapshots]

        return HStack(alignment: .top, spacing: 16) {
            // Left Card: Recent Cleanups Ledger
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("RECENT CLEANUPS")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    if !vm.prefs.cleanupHistory.isEmpty {
                        Button {
                            vm.isShowingSettings = true
                        } label: {
                            Text("All (\(vm.prefs.cleanupHistory.count))")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 8)

                Rectangle().fill(palette.hairline).frame(height: 0.75)

                if vm.prefs.cleanupHistory.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No cleanups recorded yet")
                            .font(.system(size: 12.5, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Every Trash-first cleanup logs here with instant ⌘Z restore support.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 16)
                } else {
                    ForEach(Array(vm.prefs.cleanupHistory.prefix(4).enumerated()), id: \.element.id) { idx, rec in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(rec.summary)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Text(rec.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            Spacer(minLength: 4)
                            StudioStampBadge(
                                text: rec.wasPermanent ? "FREED" : "TRASH",
                                tint: rec.wasPermanent ? palette.sage : palette.slate
                            )
                            Text(ByteFormat.string(rec.reclaimedBytes))
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                        }
                        .padding(.vertical, 7.5)
                        if idx < min(4, vm.prefs.cleanupHistory.count) - 1 {
                            Rectangle().fill(palette.hairline).frame(height: 0.7)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.surfaceSubtle)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.8)
                    )
            )

            // Right Card: Everyday Quick Tunes
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("EVERYDAY QUICK TUNES")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    Button {
                        vm.isShowingSettings = false
                        vm.selectedTab = .monitor
                    } label: {
                        Text("Monitor →")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 8)

                Rectangle().fill(palette.hairline).frame(height: 0.75)

                ForEach(Array(quickTasks.enumerated()), id: \.element.id) { idx, task in
                    let running = vm.telemetry.runningMaintenanceTask == task
                    let done = vm.telemetry.completedMaintenanceTasks[task] != nil

                    Button {
                        if task == .inspectLocalSnapshots {
                            vm.isShowingSettings = false
                            vm.selectedTab = .monitor
                        }
                        Task { await vm.runMaintenance(task) }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: task.icon)
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.inkSecondary)
                                .frame(width: 16)

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(task.title)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                    if done {
                                        StudioStampBadge(text: "DONE", tint: palette.sage)
                                    }
                                }
                                Text(
                                    task == .inspectLocalSnapshots
                                        ? "\(ByteFormat.compactGB(vm.telemetry.storage.purgeableBytes)) purgeable reported by macOS"
                                        : task.subtitle
                                )
                                .font(.system(size: 9.5))
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            if running {
                                StudioOrbIndicator(kind: .working, palette: palette, size: 16, enabled: vm.prefs.subtleMotionEnabled)
                            } else {
                                Image(systemName: task == .inspectLocalSnapshots ? "chevron.right" : "play")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.telemetry.runningMaintenanceTask != nil)
                    .studioLedgerRow(palette: palette)

                    if idx < quickTasks.count - 1 {
                        Rectangle().fill(palette.hairline).frame(height: 0.7)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.surfaceSubtle)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.8)
                    )
            )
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
                                StudioOrbIndicator(kind: .working, palette: palette, size: 16, enabled: vm.prefs.subtleMotionEnabled)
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
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 16, enabled: vm.prefs.subtleMotionEnabled)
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

    // MARK: - Dev Mode: Unified Docker & Podman Container Inspector

    private func containerInspectorSection(_ overview: DockerOverview, isExpanded: Binding<Bool>) -> some View {
        let engine = overview.engine
        let engineTint = engine == .podman ? palette.plum : palette.slate
        let engineIcon = engine == .podman ? "shippingbox.circle" : "cube.box"

        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) { isExpanded.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: engineIcon)
                        .font(.system(size: 13))
                        .foregroundStyle(engineTint)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text(engine.inspectorTitle)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                            StudioStampBadge(text: overview.runtimeLabel.uppercased(), tint: engineTint)
                            if overview.runningContainers.count > 0 {
                                StudioStampBadge(text: "\(overview.runningContainers.count) RUNNING", tint: palette.sage)
                            } else if !overview.isDaemonRunning && !overview.machines.isEmpty {
                                StudioStampBadge(text: "VM STOPPED", tint: palette.amber)
                            }
                        }
                        Text(
                            overview.isDaemonRunning
                                ? "\(ByteFormat.count(overview.images.count, singular: "image")) · \(ByteFormat.count(overview.containers.count, singular: "container")) · \(ByteFormat.count(overview.volumes.count, singular: "volume")) · \(ByteFormat.string(overview.totalReclaimableBytes)) reclaimable"
                                : "\(ByteFormat.count(overview.machines.count, singular: "Podman VM")) · \(overview.machines.first?.lastUp ?? "Stopped") · Remove idle VM to reclaim disk"
                        )
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(ByteFormat.string(overview.totalUsedBytes))
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: isExpanded.wrappedValue ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 18)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .studioLedgerRow(palette: palette)

            if isExpanded.wrappedValue {
                VStack(alignment: .leading, spacing: 10) {
                    if !overview.diskSummary.isEmpty {
                        HStack(spacing: 0) {
                            ForEach(Array(overview.diskSummary.enumerated()), id: \.element.id) { idx, row in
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

                                if idx < overview.diskSummary.count - 1 {
                                    Rectangle().fill(palette.hairline).frame(width: 0.75)
                                }
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairline, lineWidth: 0.8))
                    }

                    if !overview.machines.isEmpty {
                        dockerSubheader("PODMAN MACHINES (\(overview.machines.count))")
                        ForEach(overview.machines) { m in podmanMachineRow(m) }
                    }

                    if !overview.containers.isEmpty {
                        dockerSubheader("CONTAINERS (\(overview.containers.count))")
                        ForEach(overview.containers) { c in dockerContainerRow(c, engine: engine) }
                    }

                    if !overview.images.isEmpty {
                        dockerSubheader("IMAGES (\(overview.images.count))")
                        ForEach(overview.images) { img in dockerImageRow(img, engine: engine) }
                    }

                    if !overview.volumes.isEmpty {
                        HStack {
                            HStack(spacing: 6) {
                                dockerSubheader("VOLUMES (\(overview.volumes.count))")
                                StudioStampBadge(text: "OPT-IN · MAY HOLD DB DATA", tint: palette.amber)
                            }
                            Spacer()
                            if !overview.unusedVolumes.isEmpty {
                                Button(vm.cleanup.isPruningDockerVolumes ? "Pruning…" : "Prune Unused Volumes") {
                                    volumePruneEngine = engine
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
                        ForEach(overview.volumes) { vol in dockerVolumeRow(vol, engine: engine) }
                    }

                    if !overview.hasInspectableItems {
                        Text("\(engine.title) is spotless — 0 images, 0 containers, and 0 volumes.")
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

    private func podmanMachineRow(_ machine: PodmanMachineItem) -> some View {
        let busyKey = vm.cleanup.containerBusyKey(engine: .podman, id: "machine:\(machine.name)")
        return HStack(spacing: 8) {
            Circle()
                .fill(machine.isRunning ? palette.sage : palette.amber)
                .frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(machine.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    StudioStampBadge(text: machine.vmType.uppercased(), tint: palette.plum)
                    StudioStampBadge(
                        text: machine.isRunning ? "RUNNING" : "STOPPED",
                        tint: machine.isRunning ? palette.sage : palette.amber
                    )
                }
                Text(machine.lastUp)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
            }
            Spacer()
            if machine.diskBytes > 0 {
                Text(ByteFormat.string(machine.diskBytes))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
            }
            if vm.cleanup.busyDockerID == busyKey {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 18, enabled: vm.prefs.subtleMotionEnabled)
            } else {
                if machine.isRunning {
                    Button("Stop") { Task { await vm.stopPodmanMachine(machine) } }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.amber)
                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.amber.opacity(0.45), lineWidth: 0.75))
                        .buttonStyle(.plain)
                }
                Button { machineToDelete = machine } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Remove Podman machine (podman machine rm -f)…")
            }
        }
        .padding(.vertical, 3)
    }

    private func dockerContainerRow(_ c: DockerContainerItem, engine: ContainerEngineKind) -> some View {
        let busyKey = vm.cleanup.containerBusyKey(engine: engine, id: c.id)
        return HStack(spacing: 8) {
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
            if vm.cleanup.busyDockerID == busyKey {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 18, enabled: vm.prefs.subtleMotionEnabled)
            } else if c.isRunning {
                Button("Stop") { Task { await vm.stopOrKillDockerContainer(c, forceKill: false, engine: engine) } }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.amber)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.amber.opacity(0.45), lineWidth: 0.75))
                    .buttonStyle(.plain)
                Button("Kill") { Task { await vm.stopOrKillDockerContainer(c, forceKill: true, engine: engine) } }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.terracotta)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.terracotta.opacity(0.45), lineWidth: 0.75))
                    .buttonStyle(.plain)
            } else {
                Button { Task { await vm.removeDockerContainer(c, engine: engine) } } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Remove stopped \(engine.title) container")
            }
        }
        .padding(.vertical, 3)
    }

    private func dockerImageRow(_ img: DockerImageItem, engine: ContainerEngineKind) -> some View {
        let busyKey = vm.cleanup.containerBusyKey(engine: engine, id: img.id)
        return HStack(spacing: 8) {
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
                Text("\(img.shortID)\(img.createdSince.isEmpty ? "" : " · \(img.createdSince)")")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
            }
            Spacer()
            Text(ByteFormat.string(img.sizeBytes))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
            if vm.cleanup.busyDockerID == busyKey {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 18, enabled: vm.prefs.subtleMotionEnabled)
            } else if !img.isInUse {
                Button { Task { await vm.removeDockerImage(img, engine: engine) } } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Remove unused \(engine.title) image (\(engine.cliName) rmi)")
            }
        }
        .padding(.vertical, 3)
    }

    private func dockerVolumeRow(_ vol: DockerVolumeItem, engine: ContainerEngineKind) -> some View {
        let busyKey = vm.cleanup.containerBusyKey(engine: engine, id: vol.name)
        return HStack(spacing: 8) {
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
            if vm.cleanup.busyDockerID == busyKey {
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 18, enabled: vm.prefs.subtleMotionEnabled)
            } else if !vol.isInUse {
                Button { volumeToDelete = (vol, engine) } label: {
                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Delete unused \(engine.title) volume…")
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
                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 18, enabled: vm.prefs.subtleMotionEnabled)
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
                                StudioOrbIndicator(kind: .cleaning, palette: palette, size: 18, enabled: vm.prefs.subtleMotionEnabled)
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
