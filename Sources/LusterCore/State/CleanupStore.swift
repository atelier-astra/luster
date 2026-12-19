import AppKit
import Foundation
import Observation

@Observable
@MainActor
public final class CleanupStore {
    public var smartCareGroups: [CleanCategoryGroup] = []
    public var isScanningSmartCare: Bool = false
    public var hasScannedSmartCare: Bool = false
    public var isCleaningSmartCare: Bool = false
    public var smartCareScanStage: String = "Inspecting macOS"
    public var lastSmartCareScanAt: Date?
    public var hasManualSmartCareEdits: Bool = false

    public var devJunkGroups: [CleanCategoryGroup] = []
    public var isScanningDevJunk: Bool = false
    public var hasScannedDevJunk: Bool = false
    public var isCleaningDevJunk: Bool = false
    public var devJunkScanStage: String = "Inspecting toolchains"
    public var lastDevJunkScanAt: Date?

    public var toolchainTools: [DevToolchainToolStatus] = []
    public var simulatorRuntimes: [SimulatorRuntimeItem] = []
    public var dockerOverview: DockerOverview = .empty
    public var podmanOverview: DockerOverview = .empty(engine: .podman)
    public var localLLMOverview: LocalLLMOverview = .empty
    public var runningToolchainAction: DevToolchainActionKind?
    public var deletingRuntimeID: String?
    public var busyDockerID: String?
    public var isPruningDockerVolumes: Bool = false
    public var busyLLMItemID: String?
    public var isPruningDeadLLMFiles: Bool = false

    public var trashBytes: Int64 = 0
    public var trashItemCount: Int = 0
    public var isEmptyingTrash: Bool = false

    public var hasFullDiskAccess: Bool = true
    public var fdaBannerDismissed: Bool = false

    private var smartCareTask: Task<Void, Never>?
    private var devJunkTask: Task<([CleanCategoryGroup], [DevToolchainToolStatus], [SimulatorRuntimeItem], DockerOverview, DockerOverview, LocalLLMOverview), Never>?

    public init() {
        hasFullDiskAccess = SystemScanner.hasFullDiskAccess()
    }

    public var smartCareTotalBytes: Int64 {
        smartCareGroups.reduce(0) { $0 + $1.totalBytes }
    }

    public var smartCareSelectedBytes: Int64 {
        smartCareGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    public var smartCareSelectedItems: [CleanableItem] {
        smartCareGroups.flatMap(\.items).filter(\.isSelected)
    }

    public var devJunkTotalBytes: Int64 {
        devJunkGroups.reduce(0) { $0 + $1.totalBytes }
    }

    public var devJunkSelectedBytes: Int64 {
        devJunkGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    public var devJunkSelectedItems: [CleanableItem] {
        devJunkGroups.flatMap(\.items).filter(\.isSelected)
    }

    public var staleProjectArtifactCount: Int {
        guard let group = devJunkGroups.first(where: { $0.kind == .projectBuildArtifacts }) else { return 0 }
        return group.items.filter { ($0.idleDays ?? 0) >= 30 }.count
    }

    public func refreshFullDiskAccessStatus() {
        hasFullDiskAccess = SystemScanner.hasFullDiskAccess()
    }

    /// Evaluates whether Smart Care should quietly auto-refresh without interrupting active work or manual checkbox edits.
    public func shouldAutoRefreshSmartCare(
        mode: SmartCareAutoRefreshMode,
        now: Date = Date(),
        isOnFocusTrigger: Bool
    ) -> Bool {
        guard !isScanningSmartCare, !isCleaningSmartCare, !hasManualSmartCareEdits else {
            return false
        }
        guard let threshold = mode.staleIntervalSeconds else {
            return false
        }
        if mode == .onFocus && !isOnFocusTrigger {
            return false
        }
        guard let last = lastSmartCareScanAt else {
            return hasScannedSmartCare ? false : isOnFocusTrigger
        }
        return now.timeIntervalSince(last) >= threshold
    }

    public func runSmartCareScan(excludedPaths: Set<String> = []) async {
        smartCareTask?.cancel()
        isScanningSmartCare = true
        hasManualSmartCareEdits = false
        smartCareScanStage = "Scanning caches, logs & previews…"
        refreshFullDiskAccessStatus()

        let runningApps = NSWorkspace.shared.runningApplications
        let runningBundleIDs = Set(runningApps.compactMap { $0.bundleIdentifier?.lowercased() })
        let runningNames = Set(runningApps.compactMap { $0.localizedName?.lowercased() })
        let exclusions = excludedPaths

        let stream = SystemScanner.streamSmartCare(
            runningBundleIDs: runningBundleIDs,
            runningAppNames: runningNames,
            excludedPaths: exclusions
        )

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var byKind: [CleanCategoryKind: CleanCategoryGroup] = [:]
            let order: [CleanCategoryKind] = [.userCaches, .browserCaches, .systemLogs, .crashReports, .mailAndQuickLook, .trashBin, .oldInstallers, .iosBackups]

            for await group in stream {
                if Task.isCancelled {
                    self.isScanningSmartCare = false
                    return
                }
                byKind[group.kind] = group
                self.smartCareScanStage = "Scanned \(group.kind.title)…"
                self.smartCareGroups = order.compactMap { byKind[$0] }
            }

            guard !Task.isCancelled else {
                self.isScanningSmartCare = false
                return
            }
            self.smartCareGroups = order.map { byKind[$0] ?? CleanCategoryGroup(kind: $0, items: []) }
            self.hasScannedSmartCare = true
            self.lastSmartCareScanAt = Date()
            self.isScanningSmartCare = false
            await self.refreshTrashSummary()
        }
        smartCareTask = task
        await task.value
    }

    public func runDevJunkScan(projectRoots: [String], excludedPaths: Set<String> = []) async {
        devJunkTask?.cancel()
        isScanningDevJunk = true
        devJunkScanStage = "Inspecting Xcode, SDKs & build folders…"

        let roots = projectRoots
        let exclusions = excludedPaths
        let task = Task.detached(priority: .userInitiated) {
            async let groups = SystemScanner.scanDeveloperJunk(projectRoots: roots, excludedPaths: exclusions)
            let inspect = DevToolchainService.inspectToolsAndRuntimes()
            let llms = LocalLLMService.inspectAll(excludedPaths: exclusions)
            return (await groups, inspect.tools, inspect.runtimes, inspect.docker, inspect.podman, llms)
        }
        devJunkTask = task
        let (results, tools, runtimes, docker, podman, llms) = await task.value
        guard !task.isCancelled else {
            isScanningDevJunk = false
            return
        }

        devJunkGroups = results
        toolchainTools = tools
        simulatorRuntimes = runtimes
        dockerOverview = docker
        podmanOverview = podman
        localLLMOverview = llms
        hasScannedDevJunk = true
        lastDevJunkScanAt = Date()
        isScanningDevJunk = false
    }

    /// Auto-selects dormant project build artifacts untouched for at least `olderThanDays` days.
    @discardableResult
    public func selectStaleProjectArtifacts(olderThanDays: Int = 30) -> Int {
        guard let idx = devJunkGroups.firstIndex(where: { $0.kind == .projectBuildArtifacts }) else {
            return 0
        }
        var selected = 0
        for i in devJunkGroups[idx].items.indices {
            if let days = devJunkGroups[idx].items[i].idleDays, days >= olderThanDays {
                devJunkGroups[idx].items[i].isSelected = true
                selected += 1
            }
        }
        if selected > 0 {
            devJunkGroups[idx].isExpanded = true
        }
        return selected
    }

    public func removeExcludedPathFromLists(_ path: String) {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        for gIdx in smartCareGroups.indices {
            smartCareGroups[gIdx].items.removeAll { item in
                let p = URL(fileURLWithPath: item.path).standardizedFileURL.path
                return p == normalized || p.hasPrefix(normalized + "/")
            }
        }
        for gIdx in devJunkGroups.indices {
            devJunkGroups[gIdx].items.removeAll { item in
                let p = URL(fileURLWithPath: item.path).standardizedFileURL.path
                return p == normalized || p.hasPrefix(normalized + "/")
            }
        }
    }

    public func runToolchainAction(_ kind: DevToolchainActionKind) async -> (success: Bool, message: String, reclaimedBytes: Int64)? {
        guard runningToolchainAction == nil else { return nil }
        runningToolchainAction = kind
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.runPruneAction(kind)
        }.value
        runningToolchainAction = nil
        return res
    }

    public func refreshDockerOverview() async {
        let inspected = await Task.detached(priority: .userInitiated) {
            DevToolchainService.inspectToolsAndRuntimes()
        }.value
        toolchainTools = inspected.tools
        dockerOverview = inspected.docker
        podmanOverview = inspected.podman
    }

    public func containerBusyKey(engine: ContainerEngineKind, id: String) -> String {
        "\(engine.rawValue):\(id)"
    }

    public func removeDockerImage(_ image: DockerImageItem, engine: ContainerEngineKind = .docker) async -> (success: Bool, message: String)? {
        guard busyDockerID == nil else { return nil }
        busyDockerID = containerBusyKey(engine: engine, id: image.id)
        let id = image.id
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.removeDockerImage(id: id, engine: engine)
        }.value
        busyDockerID = nil
        if res.success {
            await refreshDockerOverview()
        }
        return res
    }

    public func stopOrKillDockerContainer(_ container: DockerContainerItem, forceKill: Bool, engine: ContainerEngineKind = .docker) async -> (success: Bool, message: String)? {
        guard busyDockerID == nil else { return nil }
        busyDockerID = containerBusyKey(engine: engine, id: container.id)
        let id = container.id
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.stopOrKillDockerContainer(id: id, forceKill: forceKill, engine: engine)
        }.value
        busyDockerID = nil
        if res.success {
            await refreshDockerOverview()
        }
        return res
    }

    public func removeDockerContainer(_ container: DockerContainerItem, engine: ContainerEngineKind = .docker) async -> (success: Bool, message: String)? {
        guard busyDockerID == nil else { return nil }
        busyDockerID = containerBusyKey(engine: engine, id: container.id)
        let id = container.id
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.removeDockerContainer(id: id, engine: engine)
        }.value
        busyDockerID = nil
        if res.success {
            await refreshDockerOverview()
        }
        return res
    }

    public func removeDockerVolume(_ volume: DockerVolumeItem, engine: ContainerEngineKind = .docker) async -> (success: Bool, message: String)? {
        guard busyDockerID == nil else { return nil }
        busyDockerID = containerBusyKey(engine: engine, id: volume.name)
        let name = volume.name
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.removeDockerVolume(name: name, engine: engine)
        }.value
        busyDockerID = nil
        if res.success {
            await refreshDockerOverview()
        }
        return res
    }

    public func pruneUnusedDockerVolumes(engine: ContainerEngineKind = .docker) async -> (success: Bool, message: String, reclaimedBytes: Int64)? {
        guard !isPruningDockerVolumes else { return nil }
        isPruningDockerVolumes = true
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.pruneUnusedDockerVolumes(engine: engine)
        }.value
        isPruningDockerVolumes = false
        if res.success {
            await refreshDockerOverview()
        }
        return res
    }

    public func stopPodmanMachine(_ machine: PodmanMachineItem) async -> (success: Bool, message: String)? {
        guard busyDockerID == nil else { return nil }
        busyDockerID = containerBusyKey(engine: .podman, id: "machine:\(machine.name)")
        let name = machine.name
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.stopPodmanMachine(name: name)
        }.value
        busyDockerID = nil
        if res.success {
            await refreshDockerOverview()
        }
        return res
    }

    public func removePodmanMachine(_ machine: PodmanMachineItem) async -> (success: Bool, message: String)? {
        guard busyDockerID == nil else { return nil }
        busyDockerID = containerBusyKey(engine: .podman, id: "machine:\(machine.name)")
        let name = machine.name
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.removePodmanMachine(name: name)
        }.value
        busyDockerID = nil
        if res.success {
            await refreshDockerOverview()
        }
        return res
    }

    public func refreshLocalLLMs(excludedPaths: Set<String> = []) async {
        let exclusions = excludedPaths
        let overview = await Task.detached(priority: .userInitiated) {
            LocalLLMService.inspectAll(excludedPaths: exclusions)
        }.value
        localLLMOverview = overview
    }

    public func pruneDeadLLMFiles(moveToTrashOnly: Bool, excludedPaths: Set<String> = []) async -> CleanExecutionResult? {
        let dead = localLLMOverview.deadItems
        guard !dead.isEmpty, !isPruningDeadLLMFiles else { return nil }
        isPruningDeadLLMFiles = true
        let res = await Task.detached(priority: .userInitiated) {
            LocalLLMService.pruneDeadFiles(dead, moveToTrashOnly: moveToTrashOnly)
        }.value
        isPruningDeadLLMFiles = false
        await refreshTrashSummary()
        await refreshLocalLLMs(excludedPaths: excludedPaths)
        return res
    }

    public func removeLocalLLMItem(_ item: LocalLLMItem, moveToTrashOnly: Bool, excludedPaths: Set<String> = []) async -> (success: Bool, message: String, result: CleanExecutionResult?)? {
        guard busyLLMItemID == nil else { return nil }
        busyLLMItemID = item.id
        let res = await Task.detached(priority: .userInitiated) {
            LocalLLMService.removeItem(item, moveToTrashOnly: moveToTrashOnly)
        }.value
        busyLLMItemID = nil
        await refreshTrashSummary()
        if res.success {
            await refreshLocalLLMs(excludedPaths: excludedPaths)
        }
        return res
    }

    public func deleteSimulatorRuntime(_ runtime: SimulatorRuntimeItem) async -> (success: Bool, message: String)? {
        guard deletingRuntimeID == nil else { return nil }
        deletingRuntimeID = runtime.id
        let id = runtime.id
        let res = await Task.detached(priority: .userInitiated) {
            DevToolchainService.deleteSimulatorRuntime(id: id)
        }.value
        deletingRuntimeID = nil
        if res.success {
            simulatorRuntimes.removeAll { $0.id == id }
        }
        return res
    }

    public func selectRecommended(inDev: Bool) {
        if inDev {
            for gIdx in devJunkGroups.indices {
                let defaultSel = devJunkGroups[gIdx].kind.defaultSelected
                for iIdx in devJunkGroups[gIdx].items.indices {
                    let hasWarn = devJunkGroups[gIdx].items[iIdx].warningNote != nil
                    devJunkGroups[gIdx].items[iIdx].isSelected = defaultSel && !hasWarn
                }
            }
        } else {
            for gIdx in smartCareGroups.indices {
                let defaultSel = smartCareGroups[gIdx].kind.defaultSelected
                for iIdx in smartCareGroups[gIdx].items.indices {
                    let hasWarn = smartCareGroups[gIdx].items[iIdx].warningNote != nil
                    smartCareGroups[gIdx].items[iIdx].isSelected = defaultSel && !hasWarn
                }
            }
            hasManualSmartCareEdits = false
        }
    }

    public func deselectAll(inDev: Bool) {
        if inDev {
            for gIdx in devJunkGroups.indices {
                for iIdx in devJunkGroups[gIdx].items.indices {
                    devJunkGroups[gIdx].items[iIdx].isSelected = false
                }
            }
        } else {
            for gIdx in smartCareGroups.indices {
                for iIdx in smartCareGroups[gIdx].items.indices {
                    smartCareGroups[gIdx].items[iIdx].isSelected = false
                }
            }
            hasManualSmartCareEdits = true
        }
    }

    public func toggleCategorySelection(_ kind: CleanCategoryKind, inDev: Bool) {
        if inDev {
            guard let idx = devJunkGroups.firstIndex(where: { $0.kind == kind }) else { return }
            let target = !devJunkGroups[idx].allSelected
            for i in devJunkGroups[idx].items.indices {
                devJunkGroups[idx].items[i].isSelected = target
            }
        } else {
            guard let idx = smartCareGroups.firstIndex(where: { $0.kind == kind }) else { return }
            let target = !smartCareGroups[idx].allSelected
            for i in smartCareGroups[idx].items.indices {
                smartCareGroups[idx].items[i].isSelected = target
            }
            hasManualSmartCareEdits = true
        }
    }

    public func toggleItemSelection(itemID: UUID, category: CleanCategoryKind, inDev: Bool) {
        if inDev {
            guard let gIdx = devJunkGroups.firstIndex(where: { $0.kind == category }),
                  let iIdx = devJunkGroups[gIdx].items.firstIndex(where: { $0.id == itemID }) else { return }
            devJunkGroups[gIdx].items[iIdx].isSelected.toggle()
        } else {
            guard let gIdx = smartCareGroups.firstIndex(where: { $0.kind == category }),
                  let iIdx = smartCareGroups[gIdx].items.firstIndex(where: { $0.id == itemID }) else { return }
            smartCareGroups[gIdx].items[iIdx].isSelected.toggle()
            hasManualSmartCareEdits = true
        }
    }

    public func toggleCategoryExpanded(_ kind: CleanCategoryKind, inDev: Bool) {
        if inDev {
            guard let idx = devJunkGroups.firstIndex(where: { $0.kind == kind }) else { return }
            devJunkGroups[idx].isExpanded.toggle()
        } else {
            guard let idx = smartCareGroups.firstIndex(where: { $0.kind == kind }) else { return }
            smartCareGroups[idx].isExpanded.toggle()
        }
    }

    public func cleanSelected(inDev: Bool, moveToTrashOnly: Bool) async -> CleanExecutionResult? {
        let items = inDev ? devJunkSelectedItems : smartCareSelectedItems
        guard !items.isEmpty else { return nil }
        if inDev {
            guard !isCleaningDevJunk else { return nil }
            isCleaningDevJunk = true
        } else {
            guard !isCleaningSmartCare else { return nil }
            isCleaningSmartCare = true
        }

        let result = await Task.detached(priority: .userInitiated) {
            SystemScanner.cleanItems(items, moveToTrashOnly: moveToTrashOnly)
        }.value

        if inDev {
            isCleaningDevJunk = false
        } else {
            isCleaningSmartCare = false
        }
        await refreshTrashSummary()
        return result
    }

    public func refreshTrashSummary() async {
        let summary = await Task.detached(priority: .utility) {
            SystemScanner.readTrashSummary()
        }.value
        trashBytes = summary.bytes
        trashItemCount = summary.count
    }

    public func emptyTrash() async -> (reclaimedBytes: Int64, count: Int, errors: [String])? {
        guard !isEmptyingTrash else { return nil }
        isEmptyingTrash = true
        let result = await Task.detached(priority: .userInitiated) {
            SystemScanner.emptyTrash()
        }.value
        isEmptyingTrash = false
        await refreshTrashSummary()
        return result
    }
}
