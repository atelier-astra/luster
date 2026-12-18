import LusterCore
import SwiftUI

/// Shared Horological Scanner + Reviewable Category Cleanup Studio used by both Smart Care and Developer Junk.
/// Surfaces actionable categories first (collapsing 0 KB spotless rows), provides Recommended/None quick controls,
/// Never-Clean exclusions, stale project age badges (>30d), official CLI pruners, and Simulator Runtimes.
struct JunkCleanupStudioView: View {
    let vm: LusterViewModel
    let isDevMode: Bool

    @State private var confirmCleanAlert = false
    @State private var runtimeToDelete: SimulatorRuntimeItem?
    @State private var showRuntimesExpanded = false
    @State private var showDockerExpanded = false
    @State private var showLLMExpanded = false
    @State private var confirmPruneVolumesAlert = false
    @State private var volumeToDelete: DockerVolumeItem?
    @State private var llmItemToDelete: LocalLLMItem?
    @State private var showSpotlessCategories = false

    private var theme: LusterThemeID { vm.prefs.themeID }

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

    private var selectedCount: Int {
        selectedItems.count
    }

    private var includesTrashItems: Bool {
        selectedItems.contains { $0.category == .trashBin }
    }

    private var selectionRatio: Double {
        guard totalBytes > 0 else { return 0.04 }
        return Double(selectedBytes) / Double(max(1, totalBytes))
    }

    var body: some View {
        HStack(spacing: 16) {
            summaryColumn
                .frame(width: 304)

            categoriesColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                Text("Luster will permanently remove \(rt.displayName) (\(ByteFormat.string(rt.sizeBytes))) via xcrun simctl runtime delete. You can re-download it from Xcode Settings anytime.")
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
        return "\(countText) totaling \(sizeText) will be safely moved to Trash (with instant Undo in the banner)."
    }

    // MARK: - Left Horology Dial Column

    private var summaryColumn: some View {
        let ringAccent = vm.telemetry.storage.isLowSpace && !isDevMode
            ? LusterSemantic.coral
            : theme.accent

        return VStack(spacing: 15) {
            VStack(spacing: 3) {
                Text(isDevMode ? "DEVELOPER JUNK" : "SMART CARE")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(2.6)
                    .foregroundStyle(theme.accent.opacity(0.88))
                Text(isDevMode ? "Build Caches & SDKs" : "System Hygiene")
                    .font(.system(size: 20, design: .serif))
                    .foregroundStyle(Color.white)
            }

            Spacer(minLength: 4)

            // Central Swiss Horology Ring
            ZStack {
                HorologyGaugeRing(
                    progress: selectionRatio,
                    accent: ringAccent,
                    secondaryAccent: theme.secondaryAccent,
                    diameter: 176,
                    isScanning: isScanning || isCleaning
                )

                VStack(spacing: 3) {
                    if isScanning {
                        Text("Scanning…")
                            .font(.system(size: 18, weight: .light, design: .serif))
                            .foregroundStyle(Color.white)
                        Text(scanStage)
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .frame(maxWidth: 132)
                    } else if isCleaning {
                        Text("Polishing…")
                            .font(.system(size: 18, weight: .light, design: .serif))
                            .foregroundStyle(theme.accent)
                        Text("Safely reclaiming")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.5))
                    } else {
                        Text(ByteFormat.string(selectedBytes))
                            .font(.system(size: 26, weight: .ultraLight))
                            .monospacedDigit()
                            .foregroundStyle(Color.white)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(selectedCount > 0 ? "selected to clean" : (totalBytes > 0 ? "opt-in available" : "all spotless"))
                            .font(.system(size: 11, design: .serif))
                            .italic()
                            .foregroundStyle(Color.white.opacity(0.56))
                        if totalBytes > 0 {
                            Text("\(Int((selectionRatio * 100).rounded()))% OF FOUND")
                                .font(.system(size: 8.5, weight: .semibold))
                                .tracking(1.1)
                                .monospacedDigit()
                                .foregroundStyle(ringAccent.opacity(0.85))
                                .padding(.top, 2)
                        }
                    }
                }
                .padding(.horizontal, 18)
            }
            .frame(height: 202)

            // Mini Storage & Lifetime Metrics (Semantic Colors!)
            VStack(spacing: 8) {
                HStack {
                    metricPill(
                        label: "Free Disk",
                        value: ByteFormat.compactGB(vm.telemetry.storage.availableBytes),
                        tint: vm.telemetry.storage.isLowSpace ? LusterSemantic.coral : theme.accent
                    )
                    metricPill(
                        label: "Found",
                        value: ByteFormat.string(totalBytes),
                        tint: LusterSemantic.amber
                    )
                }
                HStack {
                    metricPill(
                        label: "Purgeable",
                        value: ByteFormat.compactGB(vm.telemetry.storage.purgeableBytes),
                        tint: Color.white.opacity(0.75)
                    )
                    metricPill(
                        label: "Lifetime Freed",
                        value: ByteFormat.string(vm.prefs.totalReclaimedAllTime),
                        tint: LusterSemantic.emerald
                    )
                }
            }

            Spacer(minLength: 4)

            // Safety Mode Indicator
            HStack(spacing: 6) {
                Image(systemName: vm.prefs.moveToTrashOnly ? "shield.checkered" : "bolt.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(vm.prefs.moveToTrashOnly ? LusterSemantic.emerald : LusterSemantic.amber)
                Text(vm.prefs.moveToTrashOnly ? "Safe Mode · Moves to Trash first" : "Direct Evict · Permanent delete")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.62))
            }

            // Primary Action Buttons with Tactile Press Feedback
            VStack(spacing: 8) {
                Button {
                    confirmCleanAlert = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: selectedCount > 0 ? "sparkles" : "checkmark.seal")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(selectedCount > 0 ? "Clean \(ByteFormat.string(selectedBytes))" : "Nothing Selected")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(selectedCount > 0 ? Color(red: 0.04, green: 0.06, blue: 0.10) : Color.white.opacity(0.45))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(
                        Capsule()
                            .fill(
                                selectedCount > 0
                                    ? LinearGradient(colors: [Color.white, theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
                                    : LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                    )
                    .shadow(color: selectedCount > 0 ? theme.accent.opacity(0.45) : .clear, radius: 12, y: 3)
                }
                .buttonStyle(LusterTactileButtonStyle())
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
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                        Text(isScanning ? "Scanning…" : "Rescan Mac")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(Color.white.opacity(0.86))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.14)
                }
                .buttonStyle(LusterTactileButtonStyle())
                .disabled(isScanning || isCleaning)
            }
        }
        .padding(20)
        .frame(maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: theme.accent, fillOpacity: 0.24, elevated: true)
    }

    private func metricPill(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 8.5, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Color.white.opacity(0.44))
            Text(value)
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
                )
        )
    }

    // MARK: - Right Actionable Category List + Dev Power Tools

    private var categoriesColumn: some View {
        let totalItemCount = groups.reduce(0) { $0 + $1.items.count }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isDevMode ? "Toolchain & Build Caches" : "Reclaimable Categories")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Text("Actionable folders sorted largest first · Right-click any item to exclude forever")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.48))
                }
                Spacer()

                if isDevMode && vm.cleanup.staleProjectArtifactCount > 0 {
                    Button {
                        vm.selectStaleProjects(olderThanDays: 30)
                    } label: {
                        Label("Idle >30d (\(vm.cleanup.staleProjectArtifactCount))", systemImage: "clock.badge.checkmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(LusterSemantic.amber)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(LusterSemantic.amber.opacity(0.16)))
                    }
                    .buttonStyle(LusterTactileButtonStyle())
                    .help("Select project build artifacts untouched for over 30 days")
                }

                if hasScanned && totalItemCount > 0 {
                    HStack(spacing: 2) {
                        Button {
                            vm.cleanup.selectRecommended(inDev: isDevMode)
                        } label: {
                            Text("Safe")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.82))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .help("Select recommended safe items")

                        Divider().frame(height: 11).overlay(Color.white.opacity(0.15))

                        Button {
                            vm.cleanup.deselectAll(inDev: isDevMode)
                        } label: {
                            Text("None")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.55))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .help("Clear all selections")
                    }
                    .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.12)

                    Text("\(ByteFormat.count(totalItemCount, singular: "item"))")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(theme.accent.opacity(0.14)))
                }
            }
            .padding(.horizontal, 4)

            ScrollView {
                LazyVStack(spacing: 9) {
                    if isDevMode && !vm.cleanup.toolchainTools.isEmpty {
                        toolchainPrunersStrip
                    }

                    if isDevMode && !vm.cleanup.simulatorRuntimes.isEmpty {
                        simulatorRuntimesCard
                    }

                    if isDevMode && vm.cleanup.dockerOverview.isDaemonRunning {
                        dockerInspectorCard
                    }

                    if isDevMode && !vm.cleanup.localLLMOverview.isEmpty {
                        localLLMInspectorCard
                    }

                    // 1. Actionable non-empty categories sorted largest first!
                    ForEach(activeGroups) { group in
                        categoryCard(group)
                    }

                    if hasScanned && activeGroups.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(LusterSemantic.emerald)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(isDevMode ? "All scanned build caches are spotless" : "Your Mac caches are spotless")
                                    .font(.system(size: 13.5, design: .serif))
                                    .foregroundStyle(Color.white.opacity(0.92))
                                Text("Nothing reclaimable detected across \(cleanGroups.count) scanned categories.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.white.opacity(0.48))
                            }
                            Spacer()
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(LusterSemantic.emerald.opacity(0.08))
                                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(LusterSemantic.emerald.opacity(0.24), lineWidth: 0.8))
                        )
                    }

                    // 2. Compact collapsible footer for 0 KB spotless categories
                    if !cleanGroups.isEmpty {
                        spotlessFooter
                    }

                    if !hasScanned && !isScanning {
                        Text("Click Rescan Mac to inspect reclaimable space.")
                            .font(.system(size: 13, design: .serif))
                            .italic()
                            .foregroundStyle(Color.white.opacity(0.5))
                            .padding(.top, 40)
                    }
                }
                .padding(.trailing, 4)
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: theme.secondaryAccent, fillOpacity: 0.20, elevated: true)
    }

    private var spotlessFooter: some View {
        VStack(spacing: 6) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    showSpotlessCategories.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(LusterSemantic.emerald.opacity(0.75))
                    Text("\(ByteFormat.count(cleanGroups.count, singular: "spotless category", plural: "spotless categories")) · 0 KB")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.52))
                    Spacer()
                    Image(systemName: showSpotlessCategories ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.40))
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.025))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.65))
                )
            }
            .buttonStyle(.plain)

            if showSpotlessCategories {
                ForEach(cleanGroups) { group in
                    categoryCard(group)
                }
            }
        }
    }

    // MARK: - Dev Mode: Official CLI Toolchain Pruners

    private var toolchainPrunersStrip: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("OFFICIAL TOOLCHAIN PRUNERS")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(theme.accent.opacity(0.80))
                .padding(.horizontal, 2)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(vm.cleanup.toolchainTools) { tool in
                    let running = vm.cleanup.runningToolchainAction == tool.kind
                    Button {
                        Task { await vm.runToolchainAction(tool.kind) }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: tool.kind.icon)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(tool.isAvailable ? theme.accent : Color.white.opacity(0.32))
                                .frame(width: 26, height: 26)
                                .background(RoundedRectangle(cornerRadius: 8).fill((tool.isAvailable ? theme.accent : Color.white).opacity(0.12)))

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(tool.kind.title)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(Color.white.opacity(tool.isAvailable ? 0.92 : 0.42))
                                        .lineLimit(1)
                                    if let badge = tool.detailBadge {
                                        let badgeColor: Color = tool.isAvailable
                                            ? (badge.contains("dead") ? LusterSemantic.amber : LusterSemantic.emerald)
                                            : Color.white.opacity(0.40)
                                        Text(badge)
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(badgeColor)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(badgeColor.opacity(0.14)))
                                    }
                                }
                                Text(tool.kind.subtitle)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.40))
                                    .lineLimit(1)
                            }
                            Spacer()
                            if running {
                                ProgressView().controlSize(.small)
                            } else if tool.isAvailable {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(theme.accent.opacity(0.85))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .glassRowSurface(cornerRadius: 12, accent: tool.isAvailable ? theme.accent : .white)
                    }
                    .buttonStyle(LusterTactileButtonStyle(scaleAmount: 0.985))
                    .disabled(!tool.isAvailable || vm.cleanup.runningToolchainAction != nil)
                }
            }
        }
        .padding(.bottom, 2)
    }

    // MARK: - Dev Mode: Simulator Runtimes Inspector

    private var simulatorRuntimesCard: some View {
        let totalRuntimeBytes = vm.cleanup.simulatorRuntimes.reduce(Int64(0)) { $0 + $1.sizeBytes }

        return VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    showRuntimesExpanded.toggle()
                }
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "cpu.fill")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(LusterSemantic.sky)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(LusterSemantic.sky.opacity(0.14)))

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("Xcode Simulator Runtimes")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.94))
                            Text("SIMCTL")
                                .font(.system(size: 8.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(LusterSemantic.sky)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(LusterSemantic.sky.opacity(0.16)))
                        }
                        Text("\(ByteFormat.count(vm.cleanup.simulatorRuntimes.count, singular: "installed runtime")) · Inspect & safely delete unused OS images")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(ByteFormat.string(totalRuntimeBytes))
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                    Image(systemName: showRuntimesExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .frame(width: 20)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showRuntimesExpanded {
                Divider().overlay(Color.white.opacity(0.07))
                VStack(spacing: 0) {
                    ForEach(vm.cleanup.simulatorRuntimes) { rt in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(rt.displayName)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.90))
                                Text("\(rt.state) · \(rt.id)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.38))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Text(ByteFormat.string(rt.sizeBytes))
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.75))

                            if vm.cleanup.deletingRuntimeID == rt.id {
                                ProgressView().controlSize(.small)
                            } else if rt.isDeletable {
                                Button {
                                    runtimeToDelete = rt
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10))
                                        .foregroundStyle(LusterSemantic.coral)
                                        .frame(width: 22, height: 22)
                                        .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .help("Delete Simulator Runtime via simctl…")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(showRuntimesExpanded ? 0.065 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(LusterSemantic.sky.opacity(0.24), lineWidth: 0.8)
                )
        )
    }

    // MARK: - Dev Mode: Docker Engine / OrbStack / Colima Inspector

    private var dockerInspectorCard: some View {
        let docker = vm.cleanup.dockerOverview

        return VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    showDockerExpanded.toggle()
                }
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(LusterSemantic.sky)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(LusterSemantic.sky.opacity(0.14)))

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("Docker Inspector")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.94))
                            Text(docker.runtimeLabel.uppercased())
                                .font(.system(size: 8.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(LusterSemantic.sky)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(LusterSemantic.sky.opacity(0.16)))
                            if docker.runningContainers.count > 0 {
                                Text("\(docker.runningContainers.count) running")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(LusterSemantic.emerald)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(LusterSemantic.emerald.opacity(0.14)))
                            }
                        }
                        Text("\(ByteFormat.count(docker.images.count, singular: "image")) · \(ByteFormat.count(docker.containers.count, singular: "container")) · \(ByteFormat.count(docker.volumes.count, singular: "volume")) · \(ByteFormat.string(docker.totalReclaimableBytes)) reclaimable")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.46))
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(ByteFormat.string(docker.totalUsedBytes))
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                    Image(systemName: showDockerExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .frame(width: 20)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showDockerExpanded {
                Divider().overlay(Color.white.opacity(0.07))
                VStack(alignment: .leading, spacing: 10) {
                    // 1. Live docker system df summary tiles
                    if !docker.diskSummary.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(docker.diskSummary) { row in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.type.uppercased())
                                        .font(.system(size: 8, weight: .bold))
                                        .tracking(0.8)
                                        .foregroundStyle(Color.white.opacity(0.42))
                                    Text(ByteFormat.string(row.sizeBytes))
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.white.opacity(0.92))
                                    Text(row.reclaimableBytes > 0 ? "\(ByteFormat.string(row.reclaimableBytes)) freeable" : "0 KB freeable")
                                        .font(.system(size: 9))
                                        .monospacedDigit()
                                        .foregroundStyle(row.reclaimableBytes > 0 ? LusterSemantic.amber : Color.white.opacity(0.36))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
                            }
                        }
                    }

                    // 2. Containers (Stop / Kill / Remove)
                    if !docker.containers.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CONTAINERS (\(docker.containers.count))")
                                .font(.system(size: 8.5, weight: .bold))
                                .tracking(1.1)
                                .foregroundStyle(Color.white.opacity(0.45))

                            ForEach(docker.containers) { c in
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(c.isRunning ? LusterSemantic.emerald : Color.white.opacity(0.28))
                                        .frame(width: 6, height: 6)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.name)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.90))
                                            .lineLimit(1)
                                        Text("\(c.image) · \(c.status)")
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(Color.white.opacity(0.42))
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if c.sizeBytes > 0 {
                                        Text(ByteFormat.string(c.sizeBytes))
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(Color.white.opacity(0.68))
                                    }
                                    if vm.cleanup.busyDockerID == c.id {
                                        ProgressView().controlSize(.small)
                                    } else if c.isRunning {
                                        Button("Stop") {
                                            Task { await vm.stopOrKillDockerContainer(c, forceKill: false) }
                                        }
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(LusterSemantic.amber)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(LusterSemantic.amber.opacity(0.14)))
                                        .buttonStyle(.plain)

                                        Button("Kill") {
                                            Task { await vm.stopOrKillDockerContainer(c, forceKill: true) }
                                        }
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(LusterSemantic.coral)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(LusterSemantic.coral.opacity(0.14)))
                                        .buttonStyle(.plain)
                                        .help("Force-kill hung container (docker kill)")
                                    } else {
                                        Button {
                                            Task { await vm.removeDockerContainer(c) }
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 10))
                                                .foregroundStyle(LusterSemantic.coral)
                                                .frame(width: 22, height: 22)
                                                .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Remove stopped container")
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }

                    // 3. Images (Dangling & Unused Tagged Images)
                    if !docker.images.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("IMAGES (\(docker.images.count))")
                                .font(.system(size: 8.5, weight: .bold))
                                .tracking(1.1)
                                .foregroundStyle(Color.white.opacity(0.45))

                            ForEach(docker.images) { img in
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 5) {
                                            Text(img.displayName)
                                                .font(.system(size: 11.5, weight: .medium))
                                                .foregroundStyle(Color.white.opacity(0.90))
                                                .lineLimit(1)
                                            if img.isDangling {
                                                Text("DANGLING")
                                                    .font(.system(size: 8, weight: .bold))
                                                    .foregroundStyle(LusterSemantic.amber)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(Capsule().fill(LusterSemantic.amber.opacity(0.14)))
                                            } else if img.isInUse {
                                                Text("IN USE")
                                                    .font(.system(size: 8, weight: .bold))
                                                    .foregroundStyle(LusterSemantic.emerald)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(Capsule().fill(LusterSemantic.emerald.opacity(0.14)))
                                            }
                                        }
                                        Text("\(img.shortID) · \(img.createdSince)")
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(Color.white.opacity(0.38))
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(ByteFormat.string(img.sizeBytes))
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.white.opacity(0.75))
                                    if vm.cleanup.busyDockerID == img.id {
                                        ProgressView().controlSize(.small)
                                    } else if !img.isInUse {
                                        Button {
                                            Task { await vm.removeDockerImage(img) }
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 10))
                                                .foregroundStyle(LusterSemantic.coral)
                                                .frame(width: 22, height: 22)
                                                .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Remove unused Docker image (docker rmi)")
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }

                    // 4. Local Volumes (Strictly Opt-In with Data Warning)
                    if !docker.volumes.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                HStack(spacing: 5) {
                                    Text("VOLUMES (\(docker.volumes.count))")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .tracking(1.1)
                                        .foregroundStyle(Color.white.opacity(0.45))
                                    Text("OPT-IN · MAY HOLD DB DATA")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(LusterSemantic.amber)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(LusterSemantic.amber.opacity(0.14)))
                                }
                                Spacer()
                                if !docker.unusedVolumes.isEmpty {
                                    Button {
                                        confirmPruneVolumesAlert = true
                                    } label: {
                                        Text(vm.cleanup.isPruningDockerVolumes ? "Pruning…" : "Prune Unused Volumes")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(LusterSemantic.amber)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(LusterSemantic.amber.opacity(0.14)))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(vm.cleanup.isPruningDockerVolumes)
                                }
                            }

                            ForEach(docker.volumes) { vol in
                                HStack(spacing: 8) {
                                    Text(vol.name)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(Color.white.opacity(0.84))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    if vol.isInUse {
                                        Text("MOUNTED")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundStyle(LusterSemantic.emerald)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(LusterSemantic.emerald.opacity(0.14)))
                                    }
                                    Spacer()
                                    Text(ByteFormat.string(vol.sizeBytes))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.white.opacity(0.68))
                                    if vm.cleanup.busyDockerID == vol.name {
                                        ProgressView().controlSize(.small)
                                    } else if !vol.isInUse {
                                        Button {
                                            volumeToDelete = vol
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 10))
                                                .foregroundStyle(LusterSemantic.coral)
                                                .frame(width: 22, height: 22)
                                                .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Delete unused Docker volume…")
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    if !docker.hasInspectableItems {
                        Text("Docker is spotless — 0 images, 0 containers, and 0 volumes.")
                            .font(.system(size: 11, design: .serif))
                            .italic()
                            .foregroundStyle(Color.white.opacity(0.48))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(showDockerExpanded ? 0.065 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(LusterSemantic.sky.opacity(0.24), lineWidth: 0.8)
                )
        )
    }

    // MARK: - Dev Mode: Local LLM Models & Dead Weights Inspector

    private var localLLMInspectorCard: some View {
        let llms = vm.cleanup.localLLMOverview

        return VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    showLLMExpanded.toggle()
                }
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(LusterSemantic.violet)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(LusterSemantic.violet.opacity(0.16)))

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("Local LLM Models & Dead Weights")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.94))
                            if llms.deadBytes > 0 {
                                Text("\(ByteFormat.string(llms.deadBytes)) dead")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(LusterSemantic.amber)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(LusterSemantic.amber.opacity(0.16)))
                            }
                            if !llms.staleModels.isEmpty {
                                Text("\(llms.staleModels.count) idle >45d")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(LusterSemantic.violet)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(LusterSemantic.violet.opacity(0.16)))
                            }
                        }
                        Text("\(llms.detectedProviders.map(\.title).joined(separator: " · ")) · \(ByteFormat.count(llms.installedModels.count, singular: "model")) · \(ByteFormat.count(llms.deadItems.count, singular: "dead blob/partial"))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.46))
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(ByteFormat.string(llms.totalBytes))
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                    Image(systemName: showLLMExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .frame(width: 20)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showLLMExpanded {
                Divider().overlay(Color.white.opacity(0.07))
                VStack(alignment: .leading, spacing: 8) {
                    if !llms.deadItems.isEmpty {
                        HStack {
                            Label("\(ByteFormat.count(llms.deadItems.count, singular: "dead partial / orphan blob")) · \(ByteFormat.string(llms.deadBytes)) safe to reclaim", systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(LusterSemantic.amber)
                            Spacer()
                            Button {
                                Task { await vm.pruneDeadLLMFiles() }
                            } label: {
                                Text(vm.cleanup.isPruningDeadLLMFiles ? "Cleaning…" : "Prune Dead Files")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(LusterSemantic.amber))
                            }
                            .buttonStyle(LusterTactileButtonStyle())
                            .disabled(vm.cleanup.isPruningDeadLLMFiles)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 10).fill(LusterSemantic.amber.opacity(0.10)))
                    }

                    ForEach(llms.items) { item in
                        localLLMRow(item)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(showLLMExpanded ? 0.065 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(LusterSemantic.violet.opacity(0.26), lineWidth: 0.8)
                )
        )
    }

    private func localLLMRow(_ item: LocalLLMItem) -> some View {
        let badgeColor = item.health.isDeadJunk ? LusterSemantic.amber : LusterSemantic.violet
        let badgeText: String? = if let label = item.health.badgeLabel {
            (item.health == .staleModel && item.idleDays != nil) ? "IDLE \(item.idleDays!)D" : label
        } else {
            nil
        }

        return HStack(spacing: 9) {
            Image(systemName: item.provider.icon)
                .font(.system(size: 11.5))
                .foregroundStyle(badgeColor)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(item.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .lineLimit(1)
                    Text(item.provider.title.uppercased())
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                    if let badgeText {
                        Text(badgeText)
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(badgeColor)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(badgeColor.opacity(0.16)))
                    }
                }
                Text(item.detail)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.40))
                    .lineLimit(1)
            }
            Spacer()
            Text(ByteFormat.string(item.sizeBytes))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.78))

            if !item.path.isEmpty {
                Button {
                    vm.revealInFinder(item.path)
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.52))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")
            }

            if vm.cleanup.busyLLMItemID == item.id {
                ProgressView().controlSize(.small)
            } else {
                Button {
                    if item.health.isDeadJunk {
                        Task { await vm.removeLocalLLMItem(item) }
                    } else {
                        llmItemToDelete = item
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10))
                        .foregroundStyle(LusterSemantic.coral)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .help(item.health.isDeadJunk ? "Remove dead file" : "Remove local LLM model…")
            }
        }
        .padding(.vertical, 3)
    }

    // MARK: - Expandable Category Card

    private func categoryCard(_ group: CleanCategoryGroup) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Button {
                    vm.cleanup.toggleCategorySelection(group.kind, inDev: isDevMode)
                } label: {
                    Image(systemName: group.allSelected ? "checkmark.circle.fill" : (group.selectedCount > 0 ? "minus.circle.fill" : "circle"))
                        .font(.system(size: 16))
                        .foregroundStyle(group.selectedCount > 0 ? theme.accent : Color.white.opacity(0.30))
                }
                .buttonStyle(.plain)
                .disabled(group.items.isEmpty)
                .accessibilityLabel("Toggle \(group.kind.title)")

                Button {
                    guard !group.items.isEmpty else { return }
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        vm.cleanup.toggleCategoryExpanded(group.kind, inDev: isDevMode)
                    }
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: group.kind.icon)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(group.totalBytes > 0 ? theme.accent : Color.white.opacity(0.32))
                            .frame(width: 30, height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(theme.accent.opacity(group.totalBytes > 0 ? 0.14 : 0.05))
                            )

                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 6) {
                                Text(group.kind.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(group.items.isEmpty ? 0.45 : 0.94))
                                if !group.kind.defaultSelected && !group.items.isEmpty {
                                    Text("OPT-IN")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .tracking(0.8)
                                        .foregroundStyle(LusterSemantic.amber)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(LusterSemantic.amber.opacity(0.16)))
                                }
                            }
                            Text(
                                group.items.isEmpty
                                    ? "Clean · 0 items"
                                    : "\(ByteFormat.count(group.items.count, singular: "item")) · \(group.kind.subtitle)"
                            )
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .lineLimit(1)
                        }

                        Spacer()

                        Text(ByteFormat.string(group.totalBytes))
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(group.selectedBytes > 0 ? Color.white : Color.white.opacity(0.42))

                        if !group.items.isEmpty {
                            Image(systemName: group.isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.46))
                                .frame(width: 20)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(group.items.isEmpty)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)

            if group.isExpanded && !group.items.isEmpty {
                Divider().overlay(Color.white.opacity(0.07))
                LazyVStack(spacing: 0) {
                    ForEach(group.items) { item in
                        HStack(spacing: 9) {
                            Button {
                                vm.cleanup.toggleItemSelection(itemID: item.id, category: group.kind, inDev: isDevMode)
                            } label: {
                                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 13))
                                    .foregroundStyle(item.isSelected ? theme.accent : Color.white.opacity(0.28))
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 1.5) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(Color.white.opacity(0.88))
                                        .lineLimit(1)
                                    if item.category == .projectBuildArtifacts, let days = item.idleDays, days >= 7 {
                                        Text("\(days)d idle")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .monospacedDigit()
                                            .foregroundStyle(days >= 30 ? LusterSemantic.amber : Color.white.opacity(0.55))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill((days >= 30 ? LusterSemantic.amber : Color.white).opacity(0.14)))
                                    }
                                    if let warning = item.warningNote {
                                        Text(warning)
                                            .font(.system(size: 9, weight: .medium))
                                            .foregroundStyle(LusterSemantic.amber)
                                            .padding(.horizontal, 5.5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(LusterSemantic.amber.opacity(0.14)))
                                            .lineLimit(1)
                                    }
                                }
                                Text(ByteFormat.abbreviateHome(item.path))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.36))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Text(ByteFormat.string(item.sizeBytes, approximate: item.isApproximate))
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.72))

                            Button {
                                vm.excludeFromScans(path: item.path, name: item.name)
                            } label: {
                                Image(systemName: "eye.slash")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(Color.white.opacity(0.45))
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Color.white.opacity(0.05)))
                            }
                            .buttonStyle(.plain)
                            .help("Never Clean — exclude from future scans")

                            Button {
                                vm.revealInFinder(item.path)
                            } label: {
                                Image(systemName: "folder")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.white.opacity(0.55))
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .help("Reveal in Finder")
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .contextMenu {
                            Button("Reveal in Finder") {
                                vm.revealInFinder(item.path)
                            }
                            Button("Never Clean (Exclude from Future Scans)") {
                                vm.excludeFromScans(path: item.path, name: item.name)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(group.isExpanded ? 0.065 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(
                            group.selectedBytes > 0 ? theme.accent.opacity(0.28) : Color.white.opacity(0.07),
                            lineWidth: 0.8
                        )
                )
        )
    }
}
