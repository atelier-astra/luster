import AppKit
import Foundation
import Observation

@Observable
@MainActor
public final class AppsStore {
    public var installedApps: [InstalledAppItem] = []
    public var orphanedLeftovers: [OrphanedLeftoverItem] = []
    public var launchAgents: [LaunchAgentItem] = []
    public var isScanning: Bool = false
    public var hasScanned: Bool = false
    public var searchQuery: String = ""
    public var sortMode: AppSortMode = .size
    public var selectedAppID: String?
    public var appsSubTab: Int = 0 // 0 = Applications, 1 = Leftovers, 2 = Launch Agents

    @ObservationIgnored
    private var iconCache: [String: NSImage] = [:]
    private var scanTask: Task<([InstalledAppItem], [OrphanedLeftoverItem], [LaunchAgentItem]), Never>?

    public init() {}

    public var filteredApps: [InstalledAppItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = q.isEmpty
            ? installedApps
            : installedApps.filter {
                $0.name.localizedCaseInsensitiveContains(q) || $0.bundleID.localizedCaseInsensitiveContains(q)
            }
        switch sortMode {
        case .size:
            return matching.sorted { $0.totalBytes > $1.totalBytes }
        case .name:
            return matching.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .recent:
            return matching.sorted { ($0.lastModified ?? .distantPast) > ($1.lastModified ?? .distantPast) }
        }
    }

    public var selectedApp: InstalledAppItem? {
        if let id = selectedAppID, let found = installedApps.first(where: { $0.id == id }) {
            return found
        }
        return filteredApps.first
    }

    public var orphanedTotalBytes: Int64 {
        orphanedLeftovers.reduce(0) { $0 + $1.sizeBytes }
    }

    /// Cached app icon lookup to avoid hitting `NSWorkspace` on every SwiftUI row redraw.
    public func icon(for path: String) -> NSImage {
        if let cached = iconCache[path] {
            return cached
        }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 64, height: 64)
        iconCache[path] = img
        return img
    }

    public func selectAdjacentApp(delta: Int) {
        let list = filteredApps
        guard !list.isEmpty else { return }
        guard let currentID = selectedApp?.id,
              let idx = list.firstIndex(where: { $0.id == currentID })
        else {
            selectedAppID = list.first?.id
            return
        }
        let nextIdx = max(0, min(list.count - 1, idx + delta))
        selectedAppID = list[nextIdx].id
    }

    public func runScan(excludedPaths: Set<String> = []) async {
        scanTask?.cancel()
        isScanning = true

        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() }
        )
        let exclusions = excludedPaths

        let task = Task.detached(priority: .userInitiated) {
            async let appsTask = SystemScanner.scanInstalledApps(runningBundleIDs: runningBundleIDs)
            async let agentsTask = SystemScanner.scanLaunchAgents()
            let apps = await appsTask
            let leftovers = await SystemScanner.scanOrphanedLeftovers(installedApps: apps, excludedPaths: exclusions)
            let agents = await agentsTask
            return (apps, leftovers, agents)
        }
        scanTask = task
        let res = await task.value
        guard !task.isCancelled else {
            isScanning = false
            return
        }

        installedApps = res.0
        orphanedLeftovers = res.1
        launchAgents = res.2
        if selectedAppID == nil || !installedApps.contains(where: { $0.id == selectedAppID }) {
            selectedAppID = filteredApps.first?.id
        }
        hasScanned = true
        isScanning = false
    }

    /// Inspects a dropped `.app` bundle (even outside `/Applications`), adds/updates it, and selects it.
    public func inspectDroppedApp(at url: URL) async -> InstalledAppItem? {
        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() }
        )
        let inspected = await Task.detached(priority: .userInitiated) {
            SystemScanner.inspectSingleApp(at: url, runningBundleIDs: runningBundleIDs)
        }.value
        guard let app = inspected else { return nil }

        if let idx = installedApps.firstIndex(where: { $0.id == app.id }) {
            installedApps[idx] = app
        } else {
            installedApps.insert(app, at: 0)
        }
        appsSubTab = 0
        searchQuery = ""
        selectedAppID = app.id
        hasScanned = true
        return app
    }

    public func removeExcludedLeftover(_ path: String) {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        orphanedLeftovers.removeAll { item in
            let p = URL(fileURLWithPath: item.path).standardizedFileURL.path
            return p == normalized || p.hasPrefix(normalized + "/")
        }
    }

    public func toggleArtifactSelection(appID: String, artifactID: UUID) {
        guard let aIdx = installedApps.firstIndex(where: { $0.id == appID }),
              let artIdx = installedApps[aIdx].supportArtifacts.firstIndex(where: { $0.id == artifactID })
        else { return }
        installedApps[aIdx].supportArtifacts[artIdx].isSelected.toggle()
    }

    public func setAllArtifactsSelected(appID: String, selected: Bool) {
        guard let aIdx = installedApps.firstIndex(where: { $0.id == appID }) else { return }
        for i in installedApps[aIdx].supportArtifacts.indices {
            installedApps[aIdx].supportArtifacts[i].isSelected = selected
        }
    }

    /// Gracefully quits a currently running app by bundle ID.
    @discardableResult
    public func quitRunningApp(_ app: InstalledAppItem) -> Bool {
        guard !app.bundleID.isEmpty else { return false }
        let instances = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
        var requested = false
        for inst in instances {
            if inst.terminate() {
                requested = true
            }
        }
        return requested
    }

    /// Moves only the selected `~/Library` support artifacts to Trash while keeping the `.app` bundle installed.
    public func resetAppData(_ app: InstalledAppItem) async -> TrashPathsResult? {
        let targets = app.selectedSupportArtifacts.map { (path: $0.path, sizeBytes: $0.sizeBytes) }
        guard !targets.isEmpty else { return nil }
        return await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths(targets)
        }.value
    }

    public func uninstallApp(
        _ app: InstalledAppItem,
        includeSupport: Bool
    ) async -> (appTrashed: Bool, result: TrashPathsResult) {
        var targets: [(path: String, sizeBytes: Int64)] = [(app.path, app.bundleSizeBytes)]
        if includeSupport {
            for art in app.selectedSupportArtifacts {
                targets.append((art.path, art.sizeBytes))
            }
        }
        let entries = targets
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths(entries)
        }.value
        let appTrashed = res.trashedPaths.contains(app.path)
        return (appTrashed, res)
    }

    public func trashOrphanedLeftover(_ item: OrphanedLeftoverItem) async -> TrashPathsResult {
        let entry = (path: item.path, sizeBytes: item.sizeBytes)
        return await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths([entry])
        }.value
    }

    public func toggleLaunchAgent(_ agent: LaunchAgentItem, excludedPaths: Set<String> = []) async -> (success: Bool, message: String) {
        let nextEnabled = agent.isDisabled
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.setLaunchAgentEnabled(agent, enabled: nextEnabled)
        }.value
        if res.success {
            await runScan(excludedPaths: excludedPaths)
        }
        return res
    }

    public func trashLaunchAgent(_ agent: LaunchAgentItem, excludedPaths: Set<String> = []) async -> (success: Bool, error: String?) {
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.unloadAndTrashLaunchAgent(agent)
        }.value
        if res.success {
            await runScan(excludedPaths: excludedPaths)
        }
        return res
    }
}
