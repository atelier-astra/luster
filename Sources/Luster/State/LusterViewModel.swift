import AppKit
import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class LusterViewModel {
    // Navigation & Theme
    var selectedTab: LusterTab = .smartCare
    var isShowingSettings: Bool = false
    var themeID: LusterThemeID = .atelierAstra {
        didSet { persistPreferences() }
    }
    var isTranslucentGlass: Bool = false {
        didSet { persistPreferences() }
    }
    var soundEnabled: Bool = true {
        didSet { persistPreferences() }
    }
    var moveToTrashOnly: Bool = true {
        didSet { persistPreferences() }
    }

    // History & Lifetime Stats
    var totalReclaimedAllTime: Int64 = 0
    var cleanupHistory: [CleanupRecord] = []

    // 1. Smart Care State
    var smartCareGroups: [CleanCategoryGroup] = []
    var isScanningSmartCare: Bool = false
    var hasScannedSmartCare: Bool = false
    var isCleaningSmartCare: Bool = false
    var statusBanner: String?

    // 2. Space Lens State
    var spaceLensURL: URL = FileManager.default.homeDirectoryForCurrentUser
    var spaceLensStack: [URL] = []
    var spaceNodes: [SpaceNode] = []
    var largeFiles: [SpaceNode] = []
    var spaceLensTotalBytes: Int64 = 0
    var isScanningSpaceLens: Bool = false
    var hasScannedSpaceLens: Bool = false

    // 3. Developer Junk State
    var devJunkGroups: [CleanCategoryGroup] = []
    var isScanningDevJunk: Bool = false
    var hasScannedDevJunk: Bool = false
    var isCleaningDevJunk: Bool = false

    // 4. Apps & Launch Agents State
    var installedApps: [InstalledAppItem] = []
    var launchAgents: [LaunchAgentItem] = []
    var isScanningApps: Bool = false
    var hasScannedApps: Bool = false
    var appSearchQuery: String = ""
    var selectedAppID: String?
    var appsSubTab: Int = 0 // 0 = Applications, 1 = Launch Agents

    // 5. Live System Telemetry
    var storage: StorageOverview = .empty
    var memory: MemorySnapshot = .empty
    var cpu: CPUSnapshot = .empty
    var cpuHistory: [Double] = Array(repeating: 0, count: 36)
    var battery: BatterySnapshot = .desktop
    var systemInfo: SystemInfoSummary
    var topProcesses: [ProcessSnapshot] = []
    var thermalLabel: String = "Nominal"
    var runningMaintenanceTask: MaintenanceTaskKind?
    var trashBytes: Int64 = 0
    var trashItemCount: Int = 0
    var isEmptyingTrash: Bool = false
    var showEmptyTrashConfirmation: Bool = false

    // Internals
    private let telemetry = SystemTelemetry()
    private let audio = LusterAudioEngine()
    private var telemetryTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    private let prefsURL: URL

    var smartCareTotalBytes: Int64 {
        smartCareGroups.reduce(0) { $0 + $1.totalBytes }
    }

    var smartCareSelectedBytes: Int64 {
        smartCareGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    var smartCareSelectedItems: [CleanableItem] {
        smartCareGroups.flatMap(\.items).filter(\.isSelected)
    }

    var devJunkTotalBytes: Int64 {
        devJunkGroups.reduce(0) { $0 + $1.totalBytes }
    }

    var devJunkSelectedBytes: Int64 {
        devJunkGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    var devJunkSelectedItems: [CleanableItem] {
        devJunkGroups.flatMap(\.items).filter(\.isSelected)
    }

    var filteredApps: [InstalledAppItem] {
        let q = appSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return installedApps }
        return installedApps.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.bundleID.localizedCaseInsensitiveContains(q)
        }
    }

    var selectedApp: InstalledAppItem? {
        if let id = selectedAppID, let found = installedApps.first(where: { $0.id == id }) {
            return found
        }
        return filteredApps.first
    }

    var menuBarLabel: String {
        ByteFormat.compactGB(storage.availableBytes)
    }

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let folder = appSupport.appendingPathComponent("Luster", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.prefsURL = folder.appendingPathComponent("preferences.json")

        self.systemInfo = telemetry.readSystemInfo()
        self.storage = telemetry.readStorageOverview()
        self.memory = telemetry.readMemorySnapshot()
        self.battery = telemetry.readBatterySnapshot()

        loadPreferences()

        if !CommandLine.arguments.contains("--export-screenshots") {
            startTelemetryLoop()
            Task { @MainActor [weak self] in
                await self?.runSmartCareScan()
            }
        }
    }

    // MARK: - Persistence

    private func loadPreferences() {
        guard let data = try? Data(contentsOf: prefsURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let prefs = try? decoder.decode(LusterPreferences.self, from: data) else { return }
        self.themeID = prefs.themeID
        self.isTranslucentGlass = prefs.isTranslucentGlass
        self.soundEnabled = prefs.soundEnabled
        self.moveToTrashOnly = prefs.moveToTrashOnly
        self.totalReclaimedAllTime = prefs.totalReclaimedAllTime
        self.cleanupHistory = prefs.history
    }

    private func persistPreferences() {
        guard !CommandLine.arguments.contains("--export-screenshots") else { return }
        var prefs = LusterPreferences()
        prefs.themeID = themeID
        prefs.isTranslucentGlass = isTranslucentGlass
        prefs.soundEnabled = soundEnabled
        prefs.moveToTrashOnly = moveToTrashOnly
        prefs.totalReclaimedAllTime = totalReclaimedAllTime
        prefs.history = Array(cleanupHistory.prefix(30))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(prefs) {
            try? data.write(to: prefsURL, options: .atomic)
        }
    }

    func showBanner(_ text: String) {
        bannerTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            statusBanner = text
        }
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.6))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self.statusBanner = nil
            }
        }
    }

    // MARK: - Live Telemetry Loop

    private func startTelemetryLoop() {
        telemetryTask?.cancel()
        telemetryTask = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                guard let self else { break }
                let tel = self.telemetry
                let includeProcs = (tick % 3 == 0)
                let snap = await Task.detached(priority: .utility) {
                    (
                        tel.readStorageOverview(),
                        tel.readMemorySnapshot(),
                        tel.readCPUSnapshot(),
                        tel.readBatterySnapshot(),
                        tel.readSystemInfo(),
                        includeProcs ? tel.readTopProcesses(limit: 8) : nil
                    )
                }.value

                self.storage = snap.0
                self.memory = snap.1
                self.cpu = snap.2
                self.cpuHistory.append(snap.2.totalPercent)
                if self.cpuHistory.count > 36 {
                    self.cpuHistory.removeFirst(self.cpuHistory.count - 36)
                }
                self.battery = snap.3
                self.systemInfo = snap.4
                if let procs = snap.5 {
                    self.topProcesses = procs
                }
                self.thermalLabel = switch ProcessInfo.processInfo.thermalState {
                case .nominal: "Cool · Nominal"
                case .fair: "Warm · Fair"
                case .serious: "Hot · Serious"
                case .critical: "Critical"
                @unknown default: "Nominal"
                }

                tick += 1
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    // MARK: - 1. Smart Care Actions

    func runSmartCareScan() async {
        guard !isScanningSmartCare else { return }
        isScanningSmartCare = true
        let results = await Task.detached(priority: .userInitiated) {
            SystemScanner.scanSmartCare()
        }.value
        smartCareGroups = results
        hasScannedSmartCare = true
        isScanningSmartCare = false
        storage = telemetry.readStorageOverview()
        await refreshTrashSummary()
        if soundEnabled { audio.playChime(bright: false) }
    }

    func toggleCategorySelection(_ kind: CleanCategoryKind, inDev: Bool) {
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
        }
    }

    func toggleItemSelection(itemID: UUID, category: CleanCategoryKind, inDev: Bool) {
        if inDev {
            guard let gIdx = devJunkGroups.firstIndex(where: { $0.kind == category }),
                  let iIdx = devJunkGroups[gIdx].items.firstIndex(where: { $0.id == itemID }) else { return }
            devJunkGroups[gIdx].items[iIdx].isSelected.toggle()
        } else {
            guard let gIdx = smartCareGroups.firstIndex(where: { $0.kind == category }),
                  let iIdx = smartCareGroups[gIdx].items.firstIndex(where: { $0.id == itemID }) else { return }
            smartCareGroups[gIdx].items[iIdx].isSelected.toggle()
        }
    }

    func toggleCategoryExpanded(_ kind: CleanCategoryKind, inDev: Bool) {
        if inDev {
            guard let idx = devJunkGroups.firstIndex(where: { $0.kind == kind }) else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                devJunkGroups[idx].isExpanded.toggle()
            }
        } else {
            guard let idx = smartCareGroups.firstIndex(where: { $0.kind == kind }) else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                smartCareGroups[idx].isExpanded.toggle()
            }
        }
    }

    func cleanSelectedSmartCare() async {
        let items = smartCareSelectedItems
        guard !items.isEmpty, !isCleaningSmartCare else { return }
        isCleaningSmartCare = true
        let trashOnly = moveToTrashOnly
        let result = await Task.detached(priority: .userInitiated) {
            SystemScanner.cleanItems(items, moveToTrashOnly: trashOnly)
        }.value

        isCleaningSmartCare = false
        recordCleanup(reclaimed: result.reclaimedBytes, count: result.cleanedCount, summary: "Smart Care Cleanup")
        if soundEnabled { audio.playChime(bright: true) }
        showBanner("Reclaimed \(ByteFormat.string(result.reclaimedBytes)) across \(result.cleanedCount) items")
        await runSmartCareScan()
    }

    // MARK: - 2. Space Lens Actions

    func scanSpaceLens(at url: URL? = nil, pushStack: Bool = false) async {
        guard !isScanningSpaceLens else { return }
        if let url {
            if pushStack && url != spaceLensURL {
                spaceLensStack.append(spaceLensURL)
            }
            spaceLensURL = url
        }
        let targetURL = spaceLensURL
        isScanningSpaceLens = true
        let result = await Task.detached(priority: .userInitiated) {
            SystemScanner.scanDirectorySpace(at: targetURL)
        }.value
        spaceNodes = result.nodes
        largeFiles = result.largeFiles
        spaceLensTotalBytes = result.totalBytes
        hasScannedSpaceLens = true
        isScanningSpaceLens = false
    }

    func navigateSpaceLensBack() async {
        guard let prev = spaceLensStack.popLast() else { return }
        await scanSpaceLens(at: prev, pushStack: false)
    }

    func chooseSpaceLensFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Analyze Folder"
        if panel.runModal() == .OK, let url = panel.url {
            spaceLensStack.removeAll()
            Task { await scanSpaceLens(at: url, pushStack: false) }
        }
    }

    func trashSpaceNode(_ node: SpaceNode) async {
        let path = node.path
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths([path])
        }.value
        if res.cleanedCount > 0 {
            recordCleanup(reclaimed: node.sizeBytes, count: 1, summary: "Space Lens · \(node.name)")
            showBanner("Moved \(node.name) (\(ByteFormat.string(node.sizeBytes))) to Trash")
            await scanSpaceLens(at: spaceLensURL, pushStack: false)
        } else if let err = res.errors.first {
            showBanner("Could not move item: \(err)")
        }
    }

    // MARK: - 3. Developer Junk Actions

    func runDevJunkScan() async {
        guard !isScanningDevJunk else { return }
        isScanningDevJunk = true
        let results = await Task.detached(priority: .userInitiated) {
            SystemScanner.scanDeveloperJunk()
        }.value
        devJunkGroups = results
        hasScannedDevJunk = true
        isScanningDevJunk = false
        storage = telemetry.readStorageOverview()
        if soundEnabled { audio.playChime(bright: false) }
    }

    func cleanSelectedDevJunk() async {
        let items = devJunkSelectedItems
        guard !items.isEmpty, !isCleaningDevJunk else { return }
        isCleaningDevJunk = true
        let trashOnly = moveToTrashOnly
        let result = await Task.detached(priority: .userInitiated) {
            SystemScanner.cleanItems(items, moveToTrashOnly: trashOnly)
        }.value
        isCleaningDevJunk = false
        recordCleanup(reclaimed: result.reclaimedBytes, count: result.cleanedCount, summary: "Developer Junk Cleanup")
        if soundEnabled { audio.playChime(bright: true) }
        showBanner("Cleared \(ByteFormat.string(result.reclaimedBytes)) of developer build caches")
        await runDevJunkScan()
    }

    // MARK: - 4. Apps & Launch Agents Actions

    func runAppsScan() async {
        guard !isScanningApps else { return }
        isScanningApps = true
        let res = await Task.detached(priority: .userInitiated) {
            (SystemScanner.scanInstalledApps(), SystemScanner.scanLaunchAgents())
        }.value
        installedApps = res.0
        launchAgents = res.1
        if selectedAppID == nil {
            selectedAppID = res.0.first?.id
        }
        hasScannedApps = true
        isScanningApps = false
    }

    func uninstallApp(_ app: InstalledAppItem, includeSupport: Bool) async {
        var paths = [app.path]
        var bytes = app.bundleSizeBytes
        if includeSupport {
            let selectedSupport = app.supportArtifacts.filter(\.isSelected)
            paths.append(contentsOf: selectedSupport.map(\.path))
            bytes += selectedSupport.reduce(0) { $0 + $1.sizeBytes }
        }
        let pathsToTrash = paths
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths(pathsToTrash)
        }.value
        if res.cleanedCount > 0 {
            recordCleanup(reclaimed: bytes, count: res.cleanedCount, summary: "Uninstalled \(app.name)")
            if soundEnabled { audio.playChime(bright: true) }
            showBanner("Moved \(app.name) & support files to Trash (\(ByteFormat.string(bytes)))")
            await runAppsScan()
        } else if let err = res.errors.first {
            showBanner("Permission needed: \(err)")
        }
    }

    func trashLaunchAgent(_ agent: LaunchAgentItem) async {
        let path = agent.path
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths([path])
        }.value
        if res.cleanedCount > 0 {
            showBanner("Moved launch agent \(agent.label) to Trash")
            await runAppsScan()
        }
    }

    // MARK: - 5. Maintenance, Empty Trash & Utilities

    func refreshTrashSummary() async {
        let summary = await Task.detached(priority: .utility) {
            SystemScanner.readTrashSummary()
        }.value
        trashBytes = summary.bytes
        trashItemCount = summary.count
    }

    func emptyTrash() async {
        guard !isEmptyingTrash else { return }
        isEmptyingTrash = true
        let result = await Task.detached(priority: .userInitiated) {
            SystemScanner.emptyTrash()
        }.value
        isEmptyingTrash = false
        await refreshTrashSummary()
        storage = telemetry.readStorageOverview()

        if result.count > 0 {
            recordCleanup(reclaimed: result.reclaimedBytes, count: result.count, summary: "Emptied Trash")
            if soundEnabled { audio.playChime(bright: true) }
            showBanner("Emptied Trash · freed \(ByteFormat.string(result.reclaimedBytes)) (\(result.count) items)")
            if hasScannedSmartCare {
                await runSmartCareScan()
            }
        } else if let err = result.errors.first {
            showBanner("Could not empty some Trash items: \(err)")
        } else {
            showBanner("Trash is already empty.")
        }
    }

    func runMaintenance(_ task: MaintenanceTaskKind) async {
        guard runningMaintenanceTask == nil else { return }
        runningMaintenanceTask = task
        let tel = telemetry
        let res = await Task.detached(priority: .userInitiated) {
            tel.runMaintenanceTask(task)
        }.value
        runningMaintenanceTask = nil
        if res.success {
            if soundEnabled { audio.playChime(bright: false) }
            showBanner(res.message)
        } else {
            showBanner("Maintenance notice: \(res.message)")
        }
    }

    func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func recordCleanup(reclaimed: Int64, count: Int, summary: String) {
        guard count > 0 else { return }
        totalReclaimedAllTime += reclaimed
        cleanupHistory.insert(CleanupRecord(reclaimedBytes: reclaimed, itemsCleaned: count, summary: summary), at: 0)
        persistPreferences()
        storage = telemetry.readStorageOverview()
        Task { await refreshTrashSummary() }
    }
}
