import AppKit
import Foundation
import Observation
import SwiftUI

/// Slim coordinator holding Luster's focused domain stores, Undo history, Drag-and-Drop routing, and Health Alerts.
@Observable
@MainActor
public final class LusterViewModel {
    // Focused Domain Stores
    public let prefs: PreferencesStore
    public let telemetry: TelemetryStore
    public let cleanup: CleanupStore
    public let spaceLens: SpaceLensStore
    public let apps: AppsStore

    // Top-level Navigation, Undo & Chrome State
    public var selectedTab: LusterTab = .smartCare {
        didSet {
            syncTelemetryContext()
            if selectedTab == .monitor && !isShowingSettings {
                Task { await telemetry.refreshTopProcessesNow() }
            } else if selectedTab == .smartCare && !isShowingSettings && telemetry.isMainWindowVisible {
                maybeAutoRefreshSmartCare(isOnFocusTrigger: true)
            }
        }
    }
    public var isShowingSettings: Bool = false {
        didSet { syncTelemetryContext() }
    }
    public var statusBanner: String?
    public var bannerUndoBatch: UndoBatch?
    public var showEmptyTrashConfirmation: Bool = false
    public var isShowingCommandPalette: Bool = false
    public var isShowingOnboarding: Bool = false
    public var isSidebarCollapsed: Bool = true {
        didSet {
            if !CommandLine.arguments.contains("--export-screenshots") && !CommandLine.arguments.contains("--record-promo") {
                UserDefaults.standard.set(isSidebarCollapsed, forKey: "luster.sidebarCollapsed")
            }
        }
    }
    public var focusAppSearchTrigger: Int = 0

    private let audio = LusterAudioEngine()
    private let notifications = LusterNotificationService()
    private var bannerTask: Task<Void, Never>?

    public init(
        prefs: PreferencesStore = PreferencesStore(),
        telemetry: TelemetryStore = TelemetryStore(),
        cleanup: CleanupStore = CleanupStore(),
        spaceLens: SpaceLensStore = SpaceLensStore(),
        apps: AppsStore = AppsStore()
    ) {
        self.prefs = prefs
        self.telemetry = telemetry
        self.cleanup = cleanup
        self.spaceLens = spaceLens
        self.apps = apps
        syncTelemetryContext()

        telemetry.onTelemetryTick = { [weak self] in
            guard let self else { return }
            self.telemetry.trackNetworkInMenuBar = (self.prefs.menuBarMode == .network)
            self.notifications.evaluateHealthAlerts(
                enabled: self.prefs.healthAlertsEnabled,
                storage: self.telemetry.storage,
                trashBytes: self.cleanup.trashBytes,
                lowDiskThresholdGB: self.prefs.lowDiskAlertThresholdGB
            )
            self.maybeAutoRefreshSmartCare(isOnFocusTrigger: false)
        }

        if !CommandLine.arguments.contains("--export-screenshots") && !CommandLine.arguments.contains("--record-promo") {
            let defaults = UserDefaults.standard
            if defaults.object(forKey: "luster.sidebarCollapsed") != nil {
                self.isSidebarCollapsed = defaults.bool(forKey: "luster.sidebarCollapsed")
            } else {
                self.isSidebarCollapsed = true
            }
            self.isShowingOnboarding = !prefs.hasCompletedOnboarding
            telemetry.startPolling()
            Task { @MainActor [weak self] in
                await self?.runSmartCareScan()
            }
        }
    }

    public func completeOnboarding(rescan: Bool = false) {
        prefs.hasCompletedOnboarding = true
        isShowingOnboarding = false
        if rescan {
            Task { await runSmartCareScan() }
        }
    }

    public func replayOnboarding() {
        isShowingSettings = false
        isShowingCommandPalette = false
        isShowingOnboarding = true
    }

    public var menuBarLabel: String {
        telemetry.menuBarLabel(for: prefs.menuBarMode)
    }

    private func syncTelemetryContext() {
        telemetry.isMonitorTabActive = (!isShowingSettings && selectedTab == .monitor)
        telemetry.trackNetworkInMenuBar = (prefs.menuBarMode == .network)
    }

    public func setMainWindowVisible(_ visible: Bool) {
        telemetry.isMainWindowVisible = visible
        if visible && telemetry.isMonitorTabActive {
            Task { await telemetry.refreshTopProcessesNow() }
        }
        if visible {
            maybeAutoRefreshSmartCare(isOnFocusTrigger: true)
        }
    }

    public func handleAppDidBecomeActive() {
        guard telemetry.isMainWindowVisible else { return }
        maybeAutoRefreshSmartCare(isOnFocusTrigger: true)
    }

    /// Quietly rescans Smart Care when stale (stale-on-focus or user-selected interval) without interrupting
    /// manual checkbox edits, active scans/cleans, or automated capture runs.
    public func maybeAutoRefreshSmartCare(isOnFocusTrigger: Bool) {
        guard !CommandLine.arguments.contains("--export-screenshots"),
              !CommandLine.arguments.contains("--record-promo"),
              !isShowingOnboarding
        else { return }

        guard cleanup.shouldAutoRefreshSmartCare(
            mode: prefs.smartCareAutoRefresh,
            isOnFocusTrigger: isOnFocusTrigger
        ) else { return }

        Task { @MainActor [weak self] in
            await self?.runSmartCareScan(silent: true)
        }
    }

    public func showBanner(_ text: String, undoBatch: UndoBatch? = nil) {
        bannerTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            statusBanner = text
            bannerUndoBatch = undoBatch
        }
        let duration: Double = undoBatch != nil ? 7.5 : 4.0
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self.statusBanner = nil
                self.bannerUndoBatch = nil
            }
        }
    }

    // MARK: - True Undo Restore for Trashed Items

    public func undoLastTrash() async {
        guard let batch = bannerUndoBatch, !batch.entries.isEmpty else { return }
        bannerUndoBatch = nil
        let entries = batch.entries
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.restoreTrashedEntries(entries)
        }.value

        await cleanup.refreshTrashSummary()
        telemetry.refreshStorage()
        spaceLens.invalidateCache()

        if res.restoredCount > 0 {
            if prefs.soundEnabled { audio.playChime(bright: false) }
            showBanner("Restored \(ByteFormat.count(res.restoredCount, singular: "item")) from Trash")
            switch selectedTab {
            case .smartCare:
                await cleanup.runSmartCareScan(excludedPaths: prefs.excludedPathSet)
            case .devJunk:
                await cleanup.runDevJunkScan(projectRoots: prefs.projectRoots, excludedPaths: prefs.excludedPathSet)
            case .spaceLens:
                if spaceLens.displayMode == .duplicates {
                    await spaceLens.scanDuplicates()
                } else {
                    await scanSpaceLens(at: spaceLens.currentURL, pushStack: false, forceRefresh: true)
                }
            case .apps:
                await apps.runScan(excludedPaths: prefs.excludedPathSet)
            case .monitor:
                break
            }
        } else if let err = res.errors.first {
            showBanner("Could not restore: \(err)")
        }
    }

    // MARK: - Exclusions ("Never Clean" Allowlist)

    public func excludeFromScans(path: String, name: String) {
        prefs.addExclusion(path)
        cleanup.removeExcludedPathFromLists(path)
        apps.removeExcludedLeftover(path)
        showBanner("Added \(name) to Never Clean exclusions")
    }

    // MARK: - Drag-and-Drop (Window & Dock Icon)

    public func handleDroppedURLs(_ urls: [URL]) async {
        guard let first = urls.first else { return }
        let url = first.standardizedFileURL
        isShowingSettings = false

        if url.pathExtension.lowercased() == "app" {
            selectedTab = .apps
            if let inspected = await apps.inspectDroppedApp(at: url) {
                showBanner("Inspecting \(inspected.name) (\(ByteFormat.count(inspected.supportArtifacts.count, singular: "support file")))")
            } else {
                showBanner("Could not inspect \(url.lastPathComponent)")
            }
            return
        }

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return }
        let targetDir = isDir.boolValue ? url : url.deletingLastPathComponent()
        selectedTab = .spaceLens
        if spaceLens.displayMode == .duplicates {
            spaceLens.displayMode = .treemap
        }
        spaceLens.backStack.removeAll()
        spaceLens.forwardStack.removeAll()
        await scanSpaceLens(at: targetDir, pushStack: false, forceRefresh: false)
        showBanner("Analyzing \(targetDir.lastPathComponent) in Space Lens")
    }

    // MARK: - 1. Smart Care & Developer Junk Coordination

    public func runSmartCareScan(silent: Bool = false) async {
        await cleanup.runSmartCareScan(excludedPaths: prefs.excludedPathSet)
        telemetry.refreshStorage()
        if !silent && prefs.soundEnabled { audio.playChime(bright: false) }
    }

    public func runDevJunkScan() async {
        await cleanup.runDevJunkScan(projectRoots: prefs.projectRoots, excludedPaths: prefs.excludedPathSet)
        telemetry.refreshStorage()
        if prefs.soundEnabled { audio.playChime(bright: false) }
    }

    public func selectStaleProjects(olderThanDays: Int = 30) {
        let count = cleanup.selectStaleProjectArtifacts(olderThanDays: olderThanDays)
        if count > 0 {
            showBanner("Selected \(ByteFormat.count(count, singular: "idle build folder")) untouched for >\(olderThanDays)d")
        } else {
            showBanner("No project build folders older than \(olderThanDays) days found.")
        }
    }

    public func runToolchainAction(_ kind: DevToolchainActionKind) async {
        guard let res = await cleanup.runToolchainAction(kind) else { return }
        telemetry.refreshStorage()
        if res.success {
            if res.reclaimedBytes > 0 {
                prefs.recordCleanup(
                    permanentBytes: res.reclaimedBytes,
                    trashedBytes: 0,
                    count: 1,
                    summary: kind.title
                )
            }
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner(res.message)
            await cleanup.runDevJunkScan(projectRoots: prefs.projectRoots, excludedPaths: prefs.excludedPathSet)
        } else {
            showBanner("Toolchain notice: \(res.message)")
        }
    }

    public func removeDockerImage(_ image: DockerImageItem, engine: ContainerEngineKind = .docker) async {
        guard let res = await cleanup.removeDockerImage(image, engine: engine) else { return }
        telemetry.refreshStorage()
        if res.success {
            if image.sizeBytes > 0 {
                prefs.recordCleanup(
                    permanentBytes: image.sizeBytes,
                    trashedBytes: 0,
                    count: 1,
                    summary: "\(engine.title) Image · \(image.displayName)"
                )
            }
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner("Removed \(image.displayName) (\(ByteFormat.string(image.sizeBytes)))")
        } else {
            showBanner("\(engine.title) notice: \(res.message)")
        }
    }

    public func stopOrKillDockerContainer(_ container: DockerContainerItem, forceKill: Bool, engine: ContainerEngineKind = .docker) async {
        guard let res = await cleanup.stopOrKillDockerContainer(container, forceKill: forceKill, engine: engine) else { return }
        if res.success {
            if prefs.soundEnabled { audio.playChime(bright: false) }
            showBanner(forceKill ? "Killed \(engine.title) container \(container.name)" : "Stopped \(engine.title) container \(container.name)")
        } else {
            showBanner("\(engine.title) notice: \(res.message)")
        }
    }

    public func removeDockerContainer(_ container: DockerContainerItem, engine: ContainerEngineKind = .docker) async {
        guard let res = await cleanup.removeDockerContainer(container, engine: engine) else { return }
        telemetry.refreshStorage()
        if res.success {
            if container.sizeBytes > 0 {
                prefs.recordCleanup(
                    permanentBytes: container.sizeBytes,
                    trashedBytes: 0,
                    count: 1,
                    summary: "\(engine.title) Container · \(container.name)"
                )
            }
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner("Removed \(engine.title) container \(container.name)")
        } else {
            showBanner("\(engine.title) notice: \(res.message)")
        }
    }

    public func removeDockerVolume(_ volume: DockerVolumeItem, engine: ContainerEngineKind = .docker) async {
        guard let res = await cleanup.removeDockerVolume(volume, engine: engine) else { return }
        telemetry.refreshStorage()
        if res.success {
            if volume.sizeBytes > 0 {
                prefs.recordCleanup(
                    permanentBytes: volume.sizeBytes,
                    trashedBytes: 0,
                    count: 1,
                    summary: "\(engine.title) Volume · \(volume.name)"
                )
            }
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner("Removed \(engine.title) volume \(volume.name)")
        } else {
            showBanner("\(engine.title) notice: \(res.message)")
        }
    }

    public func pruneUnusedDockerVolumes(engine: ContainerEngineKind = .docker) async {
        guard let res = await cleanup.pruneUnusedDockerVolumes(engine: engine) else { return }
        telemetry.refreshStorage()
        if res.success {
            if res.reclaimedBytes > 0 {
                prefs.recordCleanup(
                    permanentBytes: res.reclaimedBytes,
                    trashedBytes: 0,
                    count: 1,
                    summary: "\(engine.title) Unused Volumes"
                )
            }
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner(res.message)
        } else {
            showBanner("\(engine.title) notice: \(res.message)")
        }
    }

    public func stopPodmanMachine(_ machine: PodmanMachineItem) async {
        guard let res = await cleanup.stopPodmanMachine(machine) else { return }
        if res.success {
            if prefs.soundEnabled { audio.playChime(bright: false) }
            showBanner(res.message)
        } else {
            showBanner("Podman notice: \(res.message)")
        }
    }

    public func removePodmanMachine(_ machine: PodmanMachineItem) async {
        guard let res = await cleanup.removePodmanMachine(machine) else { return }
        telemetry.refreshStorage()
        if res.success {
            if machine.diskBytes > 0 {
                prefs.recordCleanup(
                    permanentBytes: machine.diskBytes,
                    trashedBytes: 0,
                    count: 1,
                    summary: "Podman Machine · \(machine.name)"
                )
            }
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner("Removed Podman machine \(machine.name) (\(ByteFormat.string(machine.diskBytes)))")
            await cleanup.runDevJunkScan(projectRoots: prefs.projectRoots, excludedPaths: prefs.excludedPathSet)
        } else {
            showBanner("Podman notice: \(res.message)")
        }
    }

    public func pruneDeadLLMFiles() async {
        guard let res = await cleanup.pruneDeadLLMFiles(
            moveToTrashOnly: prefs.moveToTrashOnly,
            excludedPaths: prefs.excludedPathSet
        ) else { return }

        telemetry.refreshStorage()
        if res.cleanedCount > 0 {
            prefs.recordCleanup(
                permanentBytes: res.permanentBytes,
                trashedBytes: res.movedToTrashBytes,
                count: res.cleanedCount,
                summary: "Dead Local LLM Blobs & Partials"
            )
            if prefs.soundEnabled { audio.playChime(bright: true) }
            let undo = res.trashedEntries.isEmpty ? nil : UndoBatch(entries: res.trashedEntries, label: "Dead LLM files")
            let verb = res.permanentBytes > 0 && res.movedToTrashBytes == 0 ? "Freed" : "Moved to Trash:"
            showBanner("\(verb) \(ByteFormat.string(res.totalHandledBytes)) of dead LLM files", undoBatch: undo)
        } else if let err = res.errors.first {
            showBanner("LLM cleanup notice: \(err)")
        }
    }

    public func removeLocalLLMItem(_ item: LocalLLMItem) async {
        guard let outcome = await cleanup.removeLocalLLMItem(
            item,
            moveToTrashOnly: prefs.moveToTrashOnly,
            excludedPaths: prefs.excludedPathSet
        ) else { return }

        telemetry.refreshStorage()
        if outcome.success {
            if let res = outcome.result {
                prefs.recordCleanup(
                    permanentBytes: res.permanentBytes,
                    trashedBytes: res.movedToTrashBytes,
                    count: res.cleanedCount,
                    summary: "Local LLM · \(item.name)"
                )
                let undo = res.trashedEntries.isEmpty ? nil : UndoBatch(entries: res.trashedEntries, label: item.name)
                if prefs.soundEnabled { audio.playChime(bright: true) }
                showBanner(outcome.message, undoBatch: undo)
            } else {
                if prefs.soundEnabled { audio.playChime(bright: true) }
                showBanner(outcome.message)
            }
        } else {
            showBanner("LLM notice: \(outcome.message)")
        }
    }

    public func deleteSimulatorRuntime(_ runtime: SimulatorRuntimeItem) async {
        guard let res = await cleanup.deleteSimulatorRuntime(runtime) else { return }
        telemetry.refreshStorage()
        if res.success {
            prefs.recordCleanup(
                permanentBytes: runtime.sizeBytes,
                trashedBytes: 0,
                count: 1,
                summary: "Simulator Runtime · \(runtime.displayName)"
            )
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner("Removed \(runtime.displayName) (\(ByteFormat.string(runtime.sizeBytes)))")
        } else {
            showBanner("Could not remove runtime: \(res.message)")
        }
    }

    public func cleanSelected(inDev: Bool) async {
        let label = inDev ? "Developer Junk Cleanup" : "Smart Care Cleanup"
        guard let result = await cleanup.cleanSelected(inDev: inDev, moveToTrashOnly: prefs.moveToTrashOnly) else {
            return
        }

        prefs.recordCleanup(
            permanentBytes: result.permanentBytes,
            trashedBytes: result.movedToTrashBytes,
            count: result.cleanedCount,
            summary: label
        )
        telemetry.refreshStorage()

        let undo: UndoBatch? = result.trashedEntries.isEmpty
            ? nil
            : UndoBatch(entries: result.trashedEntries, label: label)

        if result.cleanedCount > 0 {
            if prefs.soundEnabled { audio.playChime(bright: true) }
            let actionVerb = result.permanentBytes > 0 && result.movedToTrashBytes == 0
                ? "Freed"
                : (result.movedToTrashBytes > 0 && result.permanentBytes == 0 ? "Moved to Trash:" : "Cleaned")
            let base = "\(actionVerb) \(ByteFormat.string(result.totalHandledBytes)) across \(ByteFormat.count(result.cleanedCount, singular: "item"))"
            if result.errors.isEmpty {
                showBanner(base, undoBatch: undo)
            } else {
                showBanner("\(base) (\(ByteFormat.count(result.errors.count, singular: "item")) skipped: \(result.errors[0]))", undoBatch: undo)
            }
        } else if let firstErr = result.errors.first {
            showBanner("Could not clean items: \(firstErr)")
        } else {
            showBanner("Nothing needed cleaning.")
        }

        if inDev {
            await cleanup.runDevJunkScan(projectRoots: prefs.projectRoots, excludedPaths: prefs.excludedPathSet)
        } else {
            await cleanup.runSmartCareScan(excludedPaths: prefs.excludedPathSet)
        }
    }

    // MARK: - 2. Space Lens & Duplicates Coordination

    public func scanSpaceLens(at url: URL? = nil, pushStack: Bool = false, forceRefresh: Bool = false) async {
        await spaceLens.scan(
            at: url,
            pushStack: pushStack,
            includeHidden: prefs.showHiddenInSpaceLens,
            forceRefresh: forceRefresh
        )
    }

    public func navigateSpaceLensBack() async {
        await spaceLens.navigateBack(includeHidden: prefs.showHiddenInSpaceLens)
    }

    public func navigateSpaceLensForward() async {
        await spaceLens.navigateForward(includeHidden: prefs.showHiddenInSpaceLens)
    }

    public func toggleSpaceLensHidden() async {
        prefs.showHiddenInSpaceLens.toggle()
        await spaceLens.scan(
            at: spaceLens.currentURL,
            pushStack: false,
            includeHidden: prefs.showHiddenInSpaceLens,
            forceRefresh: false
        )
    }

    public func chooseSpaceLensFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = "Analyze Folder"
        if panel.runModal() == .OK, let url = panel.url {
            if spaceLens.displayMode == .duplicates {
                Task { await spaceLens.scanDuplicates(at: url) }
            } else {
                spaceLens.backStack.removeAll()
                spaceLens.forwardStack.removeAll()
                Task { await scanSpaceLens(at: url, pushStack: false, forceRefresh: false) }
            }
        }
    }

    public func chooseProjectRootFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Project Root"
        if panel.runModal() == .OK, let url = panel.url {
            prefs.addProjectRoot(url.path)
            showBanner("Added project folder \(ByteFormat.abbreviateHome(url.path))")
            if cleanup.hasScannedDevJunk {
                Task { await runDevJunkScan() }
            }
        }
    }

    public func trashSpaceNode(_ node: SpaceNode) async {
        let res = await spaceLens.trashNode(node)
        if res.cleanedCount > 0 {
            prefs.recordCleanup(
                permanentBytes: 0,
                trashedBytes: res.trashedBytes,
                count: res.cleanedCount,
                summary: "Space Lens · \(node.name)"
            )
            await cleanup.refreshTrashSummary()
            telemetry.refreshStorage()
            if prefs.soundEnabled { audio.playChime(bright: true) }
            let undo = res.trashedEntries.isEmpty ? nil : UndoBatch(entries: res.trashedEntries, label: node.name)
            showBanner("Moved \(node.name) (\(ByteFormat.string(node.sizeBytes))) to Trash", undoBatch: undo)
            await scanSpaceLens(at: spaceLens.currentURL, pushStack: false, forceRefresh: true)
        } else if let err = res.errors.first {
            showBanner("Could not move \(node.name): \(err)")
        }
    }

    public func trashSelectedDuplicates() async {
        guard let res = await spaceLens.trashSelectedDuplicates() else { return }
        if res.cleanedCount > 0 {
            prefs.recordCleanup(
                permanentBytes: 0,
                trashedBytes: res.trashedBytes,
                count: res.cleanedCount,
                summary: "Duplicate Files Cleanup"
            )
            await cleanup.refreshTrashSummary()
            telemetry.refreshStorage()
            if prefs.soundEnabled { audio.playChime(bright: true) }
            let undo = res.trashedEntries.isEmpty ? nil : UndoBatch(entries: res.trashedEntries, label: "Duplicate Files")
            showBanner(
                "Moved \(ByteFormat.count(res.cleanedCount, singular: "duplicate")) (\(ByteFormat.string(res.trashedBytes))) to Trash",
                undoBatch: undo
            )
            await spaceLens.scanDuplicates()
        } else if let err = res.errors.first {
            showBanner("Could not move duplicates: \(err)")
        }
    }

    // MARK: - 3. Apps, Leftovers & Launch Agents Coordination

    public func runAppsScan() async {
        await apps.runScan(excludedPaths: prefs.excludedPathSet)
    }

    public func resetAppData(_ app: InstalledAppItem) async {
        guard let res = await apps.resetAppData(app) else { return }
        if res.cleanedCount > 0 {
            prefs.recordCleanup(
                permanentBytes: 0,
                trashedBytes: res.trashedBytes,
                count: res.cleanedCount,
                summary: "Reset Data · \(app.name)"
            )
            await cleanup.refreshTrashSummary()
            telemetry.refreshStorage()
            if prefs.soundEnabled { audio.playChime(bright: true) }
            let undo = res.trashedEntries.isEmpty ? nil : UndoBatch(entries: res.trashedEntries, label: "\(app.name) data")
            showBanner(
                "Reset \(app.name) · moved \(ByteFormat.count(res.cleanedCount, singular: "data item")) (\(ByteFormat.string(res.trashedBytes))) to Trash",
                undoBatch: undo
            )
            await apps.runScan(excludedPaths: prefs.excludedPathSet)
        } else if let err = res.errors.first {
            showBanner("Could not reset \(app.name) data: \(err)")
        }
    }

    public func uninstallApp(_ app: InstalledAppItem, includeSupport: Bool) async {
        let outcome = await apps.uninstallApp(app, includeSupport: includeSupport)
        let res = outcome.result

        if res.cleanedCount > 0 {
            prefs.recordCleanup(
                permanentBytes: 0,
                trashedBytes: res.trashedBytes,
                count: res.cleanedCount,
                summary: outcome.appTrashed ? "Uninstalled \(app.name)" : "Partial cleanup · \(app.name)"
            )
            await cleanup.refreshTrashSummary()
            telemetry.refreshStorage()
            if prefs.soundEnabled { audio.playChime(bright: true) }
            let undo = res.trashedEntries.isEmpty ? nil : UndoBatch(entries: res.trashedEntries, label: app.name)

            if outcome.appTrashed && res.errors.isEmpty {
                showBanner("Moved \(app.name) to Trash (\(ByteFormat.string(res.trashedBytes)))", undoBatch: undo)
            } else if !outcome.appTrashed {
                let errText = res.errors.first ?? "Permission denied"
                showBanner("Could not trash \(app.name).app (\(errText)); moved \(ByteFormat.count(res.cleanedCount, singular: "support file"))", undoBatch: undo)
            } else {
                showBanner("Trashed \(app.name) with \(ByteFormat.count(res.errors.count, singular: "warning")): \(res.errors[0])", undoBatch: undo)
            }
            await apps.runScan(excludedPaths: prefs.excludedPathSet)
        } else if let err = res.errors.first {
            showBanner("Permission needed: \(err)")
        }
    }

    public func trashOrphanedLeftover(_ item: OrphanedLeftoverItem) async {
        let res = await apps.trashOrphanedLeftover(item)
        if res.cleanedCount > 0 {
            prefs.recordCleanup(
                permanentBytes: 0,
                trashedBytes: res.trashedBytes,
                count: 1,
                summary: "Orphaned Leftover · \(item.bundleID)"
            )
            await cleanup.refreshTrashSummary()
            let undo = res.trashedEntries.isEmpty ? nil : UndoBatch(entries: res.trashedEntries, label: item.bundleID)
            showBanner("Moved \(item.bundleID) (\(ByteFormat.string(item.sizeBytes))) to Trash", undoBatch: undo)
            await apps.runScan(excludedPaths: prefs.excludedPathSet)
        } else if let err = res.errors.first {
            showBanner("Could not move leftover: \(err)")
        }
    }

    public func toggleLaunchAgent(_ agent: LaunchAgentItem) async {
        let res = await apps.toggleLaunchAgent(agent, excludedPaths: prefs.excludedPathSet)
        showBanner(res.success ? res.message : "Launch Agent notice: \(res.message)")
    }

    public func trashLaunchAgent(_ agent: LaunchAgentItem) async {
        let res = await apps.trashLaunchAgent(agent, excludedPaths: prefs.excludedPathSet)
        if res.success {
            await cleanup.refreshTrashSummary()
            showBanner("Unloaded and moved \(agent.label) to Trash")
        } else if let err = res.error {
            showBanner("Could not remove launch agent: \(err)")
        }
    }

    // MARK: - 4. Trash, Maintenance, Alerts & System Utilities

    public func emptyTrash() async {
        guard let result = await cleanup.emptyTrash() else { return }
        telemetry.refreshStorage()
        bannerUndoBatch = nil

        if result.count > 0 {
            prefs.recordCleanup(
                permanentBytes: result.reclaimedBytes,
                trashedBytes: 0,
                count: result.count,
                summary: "Emptied Trash"
            )
            if prefs.soundEnabled { audio.playChime(bright: true) }
            let base = "Emptied Trash · freed \(ByteFormat.string(result.reclaimedBytes)) (\(ByteFormat.count(result.count, singular: "item")))"
            if result.errors.isEmpty {
                showBanner(base)
            } else {
                showBanner("\(base) · \(ByteFormat.count(result.errors.count, singular: "item")) locked")
            }
            if cleanup.hasScannedSmartCare {
                await cleanup.runSmartCareScan(excludedPaths: prefs.excludedPathSet)
            }
        } else if let err = result.errors.first {
            showBanner("Could not empty Trash: \(err)")
        } else {
            showBanner("Trash is already empty.")
        }
    }

    public func runMaintenance(_ task: MaintenanceTaskKind) async {
        guard let res = await telemetry.runMaintenance(task) else { return }
        if res.success {
            if prefs.soundEnabled { audio.playChime(bright: false) }
            showBanner(res.message)
        } else {
            showBanner("Maintenance notice: \(res.message)")
        }
    }

    public func thinAPFSSnapshots() async {
        let res = await telemetry.thinAPFSSnapshots()
        if res.success {
            if prefs.soundEnabled { audio.playChime(bright: true) }
            showBanner(res.message)
        } else {
            showBanner("Snapshot notice: \(res.message)")
        }
    }

    public func quitProcess(_ proc: ProcessSnapshot, forceKill: Bool = false) async {
        let res = telemetry.quitUserProcess(proc, forceKill: forceKill)
        showBanner(res.message)
        if res.success {
            try? await Task.sleep(for: .milliseconds(550))
            await telemetry.refreshTopProcessesNow()
        }
    }

    public func stopListeningPort(_ port: ListeningPortSnapshot, forceKill: Bool = false) async {
        let res = telemetry.stopPortProcess(port, forceKill: forceKill)
        showBanner(res.message)
        if res.success {
            try? await Task.sleep(for: .milliseconds(550))
            await telemetry.refreshTopProcessesNow()
        }
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        if let err = prefs.setLaunchAtLogin(enabled) {
            showBanner(err)
        } else {
            showBanner(enabled ? "Luster will start quietly at login." : "Removed Luster from Login Items.")
        }
    }

    public func setHealthAlertsEnabled(_ enabled: Bool) {
        prefs.healthAlertsEnabled = enabled
        if enabled {
            notifications.requestAuthorizationIfNeeded()
            showBanner("Quiet low-disk & heavy-Trash alerts enabled (max once per day).")
        }
    }

    public func setMenuBarMode(_ mode: MenuBarDisplayMode) {
        prefs.menuBarMode = mode
        syncTelemetryContext()
    }

    public func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    public func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }
}
