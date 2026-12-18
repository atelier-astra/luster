import Foundation
import Observation

@Observable
@MainActor
public final class SpaceLensStore {
    public var currentURL: URL = FileManager.default.homeDirectoryForCurrentUser
    public var backStack: [URL] = []
    public var forwardStack: [URL] = []
    public var nodes: [SpaceNode] = []
    public var largeFiles: [SpaceNode] = []
    public var totalBytes: Int64 = 0
    public var isScanning: Bool = false
    public var hasScanned: Bool = false

    public var displayMode: SpaceLensDisplayMode = .treemap
    public var selectedNodeID: UUID?

    // Duplicate File Finder State
    public var duplicateGroups: [DuplicateGroup] = []
    public var isScanningDuplicates: Bool = false
    public var hasScannedDuplicates: Bool = false
    public var keepOldestDuplicates: Bool = true
    public var duplicateRootURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)

    private struct CachedScan {
        let nodes: [SpaceNode]
        let largeFiles: [SpaceNode]
        let totalBytes: Int64
    }

    @ObservationIgnored
    private var scanCache: [String: CachedScan] = [:]
    private var scanTask: Task<Void, Never>?
    private var duplicateTask: Task<[DuplicateGroup], Never>?

    public init() {}

    public var selectedNode: SpaceNode? {
        if let id = selectedNodeID, let found = nodes.first(where: { $0.id == id }) {
            return found
        }
        return nil
    }

    public var duplicatesTotalReclaimableBytes: Int64 {
        duplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
    }

    public var duplicatesSelectedBytes: Int64 {
        duplicateGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    public var duplicatesSelectedFiles: [DuplicateFileItem] {
        duplicateGroups.flatMap(\.files).filter(\.isSelected)
    }

    private func cacheKey(for url: URL, includeHidden: Bool) -> String {
        "\(url.standardizedFileURL.path)|\(includeHidden)"
    }

    public func invalidateCache(around path: String? = nil) {
        guard let path else {
            scanCache.removeAll()
            return
        }
        let target = URL(fileURLWithPath: path).standardizedFileURL.path
        scanCache = scanCache.filter { key, _ in
            let cachedPath = key.split(separator: "|").first.map(String.init) ?? ""
            return !(target == cachedPath || target.hasPrefix(cachedPath + "/") || cachedPath.hasPrefix(target + "/"))
        }
    }

    /// Cancels any in-flight scan immediately and either serves instantaneously from cache or scans `url`.
    public func scan(
        at url: URL? = nil,
        pushStack: Bool = false,
        includeHidden: Bool,
        forceRefresh: Bool = false
    ) async {
        scanTask?.cancel()

        if let url {
            let normalized = url.standardizedFileURL
            if pushStack && normalized != currentURL.standardizedFileURL {
                backStack.append(currentURL)
                forwardStack.removeAll()
            }
            currentURL = normalized
        }

        let targetURL = currentURL
        let key = cacheKey(for: targetURL, includeHidden: includeHidden)
        if !forceRefresh, let cached = scanCache[key] {
            nodes = cached.nodes
            largeFiles = cached.largeFiles
            totalBytes = cached.totalBytes
            selectedNodeID = cached.nodes.first?.id
            hasScanned = true
            isScanning = false
            return
        }

        isScanning = true
        nodes = []
        largeFiles = []
        totalBytes = 0
        selectedNodeID = nil

        let stream = SystemScanner.streamDirectorySpace(at: targetURL, includeHidden: includeHidden)
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var collectedNodes: [SpaceNode] = []
            var collectedLargeFiles: [SpaceNode] = []

            for await event in stream {
                if Task.isCancelled { return }
                switch event {
                case .node(let node):
                    collectedNodes.append(node)
                    collectedNodes.sort { $0.sizeBytes > $1.sizeBytes }
                    self.nodes = collectedNodes
                    self.totalBytes = collectedNodes.reduce(0) { $0 + $1.sizeBytes }
                    if self.selectedNodeID == nil {
                        self.selectedNodeID = collectedNodes.first?.id
                    }
                case .largeFiles(let lf):
                    collectedLargeFiles = lf
                    self.largeFiles = lf
                }
            }

            guard !Task.isCancelled else { return }
            self.nodes = collectedNodes
            self.largeFiles = collectedLargeFiles
            self.totalBytes = collectedNodes.reduce(0) { $0 + $1.sizeBytes }
            if self.selectedNodeID == nil {
                self.selectedNodeID = collectedNodes.first?.id
            }
            self.hasScanned = true
            self.isScanning = false
            self.scanCache[key] = CachedScan(
                nodes: collectedNodes,
                largeFiles: collectedLargeFiles,
                totalBytes: self.totalBytes
            )
        }
        scanTask = task
        await task.value
    }

    public func navigateBack(includeHidden: Bool) async {
        guard let prev = backStack.popLast() else { return }
        forwardStack.append(currentURL)
        await scan(at: prev, pushStack: false, includeHidden: includeHidden, forceRefresh: false)
    }

    public func navigateForward(includeHidden: Bool) async {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(currentURL)
        await scan(at: next, pushStack: false, includeHidden: includeHidden, forceRefresh: false)
    }

    public func selectAdjacentNode(delta: Int) {
        guard !nodes.isEmpty else { return }
        guard let currentID = selectedNodeID,
              let idx = nodes.firstIndex(where: { $0.id == currentID })
        else {
            selectedNodeID = nodes.first?.id
            return
        }
        let nextIdx = max(0, min(nodes.count - 1, idx + delta))
        selectedNodeID = nodes[nextIdx].id
    }

    public func trashNode(_ node: SpaceNode) async -> TrashPathsResult {
        let entry = (path: node.path, sizeBytes: node.sizeBytes)
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths([entry])
        }.value
        if res.cleanedCount > 0 {
            invalidateCache(around: node.path)
        }
        return res
    }

    // MARK: - Duplicate File Finder

    public func scanDuplicates(at url: URL? = nil) async {
        duplicateTask?.cancel()
        if let url {
            duplicateRootURL = url.standardizedFileURL
        }
        let target = duplicateRootURL
        let keepOldest = keepOldestDuplicates
        isScanningDuplicates = true

        let task = Task.detached(priority: .userInitiated) {
            await DuplicateScanner.scan(at: target, keepOldestByDefault: keepOldest)
        }
        duplicateTask = task
        let results = await task.value
        guard !task.isCancelled else { return }

        duplicateGroups = results
        hasScannedDuplicates = true
        isScanningDuplicates = false
    }

    public func toggleDuplicateFile(groupID: String, fileID: UUID) {
        guard let gIdx = duplicateGroups.firstIndex(where: { $0.id == groupID }),
              let fIdx = duplicateGroups[gIdx].files.firstIndex(where: { $0.id == fileID })
        else { return }
        duplicateGroups[gIdx].files[fIdx].isSelected.toggle()
    }

    public func applyDuplicatePreset(keepOldest: Bool) {
        keepOldestDuplicates = keepOldest
        DuplicateScanner.applySelectionPreset(to: &duplicateGroups, keepOldest: keepOldest)
    }

    public func trashSelectedDuplicates() async -> TrashPathsResult? {
        let files = duplicatesSelectedFiles
        guard !files.isEmpty else { return nil }
        let entries = files.map { (path: $0.path, sizeBytes: $0.sizeBytes) }
        let res = await Task.detached(priority: .userInitiated) {
            SystemScanner.trashPaths(entries)
        }.value
        if res.cleanedCount > 0 {
            invalidateCache(around: duplicateRootURL.path)
        }
        return res
    }
}
