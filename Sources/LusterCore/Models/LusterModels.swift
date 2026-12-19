import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Studio Navigation

public enum LusterTab: String, CaseIterable, Identifiable, Sendable {
    case smartCare
    case spaceLens
    case devJunk
    case apps
    case monitor

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smartCare: "Smart Care"
        case .spaceLens: "Space Lens"
        case .devJunk: "Dev Junk"
        case .apps: "Apps"
        case .monitor: "Monitor"
        }
    }

    public var icon: String {
        switch self {
        case .smartCare: "sparkles"
        case .spaceLens: "chart.pie"
        case .devJunk: "hammer"
        case .apps: "square.grid.2x2"
        case .monitor: "gauge.with.dots.needle.67percent"
        }
    }
}

public enum SpaceLensDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case treemap
    case list
    case duplicates

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .list: "List"
        case .treemap: "Treemap"
        case .duplicates: "Duplicates"
        }
    }

    public var icon: String {
        switch self {
        case .list: "list.bullet"
        case .treemap: "square.grid.3x2"
        case .duplicates: "doc.on.doc"
        }
    }
}

public enum MenuBarDisplayMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case freeDisk
    case cpu
    case memory
    case diskAndCPU
    case network
    case iconOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .freeDisk: "Free Disk"
        case .cpu: "CPU Load"
        case .memory: "Memory %"
        case .diskAndCPU: "Disk + CPU"
        case .network: "Network Speed"
        case .iconOnly: "Icon Only"
        }
    }
}

public enum SmartCareAutoRefreshMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case onFocus
    case every30Min
    case every60Min
    case manual

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .onFocus: "On Open (>15m)"
        case .every30Min: "Every 30 min"
        case .every60Min: "Every 1 hour"
        case .manual: "Manual Only"
        }
    }

    public var subtitle: String {
        switch self {
        case .onFocus: "Rescans Smart Care when you reopen or focus Luster if the last scan is older than 15 minutes (0% background I/O)"
        case .every30Min: "Quietly refreshes Smart Care caches every 30 minutes while Luster is running"
        case .every60Min: "Quietly refreshes Smart Care caches once an hour while Luster is running"
        case .manual: "Only scan Smart Care at launch, after cleaning, or when you press Rescan (⌘R)"
        }
    }

    public var staleIntervalSeconds: TimeInterval? {
        switch self {
        case .onFocus: 15 * 60
        case .every30Min: 30 * 60
        case .every60Min: 60 * 60
        case .manual: nil
        }
    }
}

public enum ProcessSortMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case cpu
    case memory

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        }
    }
}

public enum MonitorLedgerTab: String, CaseIterable, Identifiable, Sendable {
    case cpu
    case memory
    case ports

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        case .ports: "Ports"
        }
    }
}

public enum AppSortMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case size
    case name
    case recent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .size: "Size"
        case .name: "Name"
        case .recent: "Modified"
        }
    }
}

// MARK: - Studio Paper & Blackboard Surface Modes

public enum LusterSurfaceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case blackboard
    case paper
    case system

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .blackboard: "Blackboard"
        case .paper: "Drafting Paper"
        case .system: "Match macOS"
        }
    }

    public var subtitle: String {
        switch self {
        case .blackboard: "Matte mineral slate & warm chalk"
        case .paper: "Warm archival cotton paper & ink"
        case .system: "Paper in Light, Blackboard in Dark"
        }
    }

    public var icon: String {
        switch self {
        case .blackboard: "moon.fill"
        case .paper: "doc.plaintext"
        case .system: "circle.lefthalf.filled"
        }
    }
}

// MARK: - Legacy Theme IDs (Preserved for Preferences Backwards Compatibility)

public enum LusterThemeID: String, CaseIterable, Identifiable, Codable, Sendable {
    case atelierAstra
    case kyotoSlate
    case alpineDawn
    case nordicFrost
    case midnightCedar

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .atelierAstra: "Atelier Astra"
        case .kyotoSlate: "Kyoto Slate"
        case .alpineDawn: "Alpine Dawn"
        case .nordicFrost: "Nordic Frost"
        case .midnightCedar: "Midnight Cedar"
        }
    }

    public var baseTop: Color {
        switch self {
        case .atelierAstra: Color(red: 0.027, green: 0.043, blue: 0.071)
        case .kyotoSlate: Color(red: 0.055, green: 0.075, blue: 0.118)
        case .alpineDawn: Color(red: 0.105, green: 0.068, blue: 0.105)
        case .nordicFrost: Color(red: 0.035, green: 0.082, blue: 0.108)
        case .midnightCedar: Color(red: 0.092, green: 0.060, blue: 0.048)
        }
    }

    public var baseMid: Color {
        switch self {
        case .atelierAstra: Color(red: 0.047, green: 0.071, blue: 0.118)
        case .kyotoSlate: Color(red: 0.078, green: 0.102, blue: 0.156)
        case .alpineDawn: Color(red: 0.145, green: 0.090, blue: 0.130)
        case .nordicFrost: Color(red: 0.052, green: 0.114, blue: 0.145)
        case .midnightCedar: Color(red: 0.130, green: 0.082, blue: 0.060)
        }
    }

    public var baseBottom: Color {
        switch self {
        case .atelierAstra: Color(red: 0.020, green: 0.031, blue: 0.055)
        case .kyotoSlate: Color(red: 0.040, green: 0.052, blue: 0.086)
        case .alpineDawn: Color(red: 0.068, green: 0.048, blue: 0.078)
        case .nordicFrost: Color(red: 0.024, green: 0.056, blue: 0.076)
        case .midnightCedar: Color(red: 0.058, green: 0.038, blue: 0.032)
        }
    }

    public var accent: Color {
        switch self {
        case .atelierAstra: Color(red: 63.0 / 255.0, green: 242.0 / 255.0, blue: 1.0)
        case .kyotoSlate: Color(red: 0.56, green: 0.80, blue: 0.96)
        case .alpineDawn: Color(red: 0.96, green: 0.72, blue: 0.62)
        case .nordicFrost: Color(red: 0.45, green: 0.88, blue: 0.82)
        case .midnightCedar: Color(red: 0.96, green: 0.74, blue: 0.44)
        }
    }

    public var secondaryAccent: Color {
        switch self {
        case .atelierAstra: Color(red: 1.0, green: 180.0 / 255.0, blue: 94.0 / 255.0)
        case .kyotoSlate: Color(red: 0.68, green: 0.60, blue: 1.0)
        case .alpineDawn: Color(red: 0.98, green: 0.84, blue: 0.56)
        case .nordicFrost: Color(red: 0.54, green: 0.76, blue: 1.0)
        case .midnightCedar: Color(red: 0.94, green: 0.54, blue: 0.46)
        }
    }
}

// MARK: - Undoable Trash Records

public struct TrashedEntry: Hashable, Sendable {
    public let originalPath: String
    public let trashedPath: String
    public let sizeBytes: Int64

    public init(originalPath: String, trashedPath: String, sizeBytes: Int64) {
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.sizeBytes = sizeBytes
    }
}

public struct UndoBatch: Identifiable, Sendable {
    public let id: UUID
    public let entries: [TrashedEntry]
    public let label: String
    public let createdAt: Date

    public init(id: UUID = UUID(), entries: [TrashedEntry], label: String, createdAt: Date = Date()) {
        self.id = id
        self.entries = entries
        self.label = label
        self.createdAt = createdAt
    }

    public var totalBytes: Int64 {
        entries.reduce(0) { $0 + $1.sizeBytes }
    }
}

// MARK: - Junk & Cleanup Models

public enum CleanCategoryKind: String, CaseIterable, Identifiable, Sendable {
    case userCaches
    case browserCaches
    case systemLogs
    case crashReports
    case mailAndQuickLook
    case trashBin
    case oldInstallers
    case iosBackups

    // Developer Junk Categories
    case xcodeDerivedData
    case xcodeDeviceSupport
    case simulatorCaches
    case swiftAndClangCaches
    case homebrewCache
    case nodePackageCaches
    case pythonAndJvmCaches
    case aiAndContainerCaches
    case projectBuildArtifacts

    public var id: String { rawValue }

    public var isDevCategory: Bool {
        switch self {
        case .xcodeDerivedData, .xcodeDeviceSupport, .simulatorCaches,
             .swiftAndClangCaches, .homebrewCache, .nodePackageCaches,
             .pythonAndJvmCaches, .aiAndContainerCaches, .projectBuildArtifacts:
            true
        default:
            false
        }
    }

    public var title: String {
        switch self {
        case .userCaches: "User App Caches"
        case .browserCaches: "Browser & Web Caches"
        case .systemLogs: "App & System Logs"
        case .crashReports: "Crash & Diagnostic Reports"
        case .mailAndQuickLook: "Thumbnails & Previews"
        case .trashBin: "Trash Bin"
        case .oldInstallers: "Old Installers (>14d)"
        case .iosBackups: "iOS & iPadOS Backups"
        case .xcodeDerivedData: "Xcode DerivedData & Previews"
        case .xcodeDeviceSupport: "Xcode DeviceSupport & Archives"
        case .simulatorCaches: "CoreSimulator Caches"
        case .swiftAndClangCaches: "SwiftPM & Clang Caches"
        case .homebrewCache: "Homebrew Downloads"
        case .nodePackageCaches: "npm / pnpm / Yarn / Bun"
        case .pythonAndJvmCaches: "pip / uv / Gradle / Cargo"
        case .aiAndContainerCaches: "AI Models & Container Caches"
        case .projectBuildArtifacts: "Project Build Folders"
        }
    }

    public var subtitle: String {
        switch self {
        case .userCaches: "Rebuildable app cache folders in ~/Library/Caches"
        case .browserCaches: "Safari, Chrome, Brave, Firefox & Electron caches"
        case .systemLogs: "Application runtime logs in ~/Library/Logs"
        case .crashReports: "Retired crash dumps, hangs & .ips reports in DiagnosticReports"
        case .mailAndQuickLook: "QuickLook previews & individual saved window states"
        case .trashBin: "Items waiting in ~/.Trash (permanently deleted if cleaned)"
        case .oldInstallers: "DMG & PKG installers in Downloads older than 14 days"
        case .iosBackups: "Local iPhone & iPad backups in MobileSync/Backup (opt-in)"
        case .xcodeDerivedData: "Compiled Xcode intermediates, Previews & index stores"
        case .xcodeDeviceSupport: "Cached iOS/watchOS symbol images & archives"
        case .simulatorCaches: "Runtime dyld & simulator cache data"
        case .swiftAndClangCaches: "Swift package repositories & module caches"
        case .homebrewCache: "Cached bottles & formula downloads"
        case .nodePackageCaches: "Local JavaScript & CocoaPods package caches"
        case .pythonAndJvmCaches: "Python wheels, Gradle caches, Cargo & Go caches"
        case .aiAndContainerCaches: "HuggingFace, Ollama models & container build caches"
        case .projectBuildArtifacts: ".build, target, node_modules & build folders in project roots"
        }
    }

    public var icon: String {
        switch self {
        case .userCaches: "archivebox"
        case .browserCaches: "globe"
        case .systemLogs: "doc.text"
        case .crashReports: "exclamationmark.triangle"
        case .mailAndQuickLook: "eye"
        case .trashBin: "trash"
        case .oldInstallers: "shippingbox"
        case .iosBackups: "iphone.gen3"
        case .xcodeDerivedData: "hammer.fill"
        case .xcodeDeviceSupport: "iphone"
        case .simulatorCaches: "apps.iphone"
        case .swiftAndClangCaches: "swift"
        case .homebrewCache: "mug"
        case .nodePackageCaches: "shippingbox.fill"
        case .pythonAndJvmCaches: "cube.transparent"
        case .aiAndContainerCaches: "cpu"
        case .projectBuildArtifacts: "folder.badge.gearshape"
        }
    }

    public var defaultSelected: Bool {
        switch self {
        case .trashBin, .oldInstallers, .iosBackups, .xcodeDeviceSupport,
             .aiAndContainerCaches, .projectBuildArtifacts:
            false // Opt-in for safety!
        default:
            true
        }
    }
}

public struct CleanableItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let path: String
    public let sizeBytes: Int64
    public let category: CleanCategoryKind
    public let isDirectory: Bool
    public var isSelected: Bool
    public let modifiedAt: Date?
    public let isApproximate: Bool
    public let warningNote: String?

    public init(
        id: UUID = UUID(),
        name: String,
        path: String,
        sizeBytes: Int64,
        category: CleanCategoryKind,
        isDirectory: Bool,
        isSelected: Bool,
        modifiedAt: Date? = nil,
        isApproximate: Bool = false,
        warningNote: String? = nil
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.category = category
        self.isDirectory = isDirectory
        self.isSelected = isSelected
        self.modifiedAt = modifiedAt
        self.isApproximate = isApproximate
        self.warningNote = warningNote
    }

    /// Number of full days since last modification, if known.
    public var idleDays: Int? {
        guard let modifiedAt else { return nil }
        return max(0, Int(Date().timeIntervalSince(modifiedAt) / 86_400))
    }
}

public struct CleanCategoryGroup: Identifiable, Sendable {
    public let kind: CleanCategoryKind
    public var items: [CleanableItem]
    public var isExpanded: Bool = false

    public init(kind: CleanCategoryKind, items: [CleanableItem], isExpanded: Bool = false) {
        self.kind = kind
        self.items = items
        self.isExpanded = isExpanded
    }

    public var id: CleanCategoryKind { kind }

    public var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedCount: Int {
        items.filter(\.isSelected).count
    }

    public var allSelected: Bool {
        !items.isEmpty && items.allSatisfy(\.isSelected)
    }
}

// MARK: - Developer Toolchain Pruners & Simulator Runtimes

public enum ContainerEngineKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case docker
    case podman

    public var id: String { rawValue }

    public var cliName: String { rawValue }

    public var title: String {
        switch self {
        case .docker: "Docker"
        case .podman: "Podman"
        }
    }

    public var inspectorTitle: String {
        switch self {
        case .docker: "Docker Inspector"
        case .podman: "Podman Inspector"
        }
    }
}

public enum DevToolchainActionKind: String, CaseIterable, Identifiable, Sendable {
    case simctlDeleteUnavailable
    case brewCleanup
    case pnpmStorePrune
    case dockerPruneDead
    case podmanPruneDead

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .simctlDeleteUnavailable: "Prune Dead Simulators"
        case .brewCleanup: "Homebrew Cleanup"
        case .pnpmStorePrune: "pnpm Store Prune"
        case .dockerPruneDead: "Prune Dead Docker"
        case .podmanPruneDead: "Prune Dead Podman"
        }
    }

    public var subtitle: String {
        switch self {
        case .simctlDeleteUnavailable: "xcrun simctl delete unavailable"
        case .brewCleanup: "brew cleanup --prune=all -s"
        case .pnpmStorePrune: "pnpm store prune (safe hardlink GC)"
        case .dockerPruneDead: "Stopped containers, <none> images & build cache"
        case .podmanPruneDead: "Stopped Podman containers, <none> images & build cache"
        }
    }

    public var icon: String {
        switch self {
        case .simctlDeleteUnavailable: "iphone.slash"
        case .brewCleanup: "mug.fill"
        case .pnpmStorePrune: "shippingbox"
        case .dockerPruneDead: "cube.box"
        case .podmanPruneDead: "shippingbox.circle"
        }
    }
}

public struct DevToolchainToolStatus: Identifiable, Sendable {
    public let kind: DevToolchainActionKind
    public let isAvailable: Bool
    public let detailBadge: String?

    public var id: DevToolchainActionKind { kind }

    public init(kind: DevToolchainActionKind, isAvailable: Bool, detailBadge: String? = nil) {
        self.kind = kind
        self.isAvailable = isAvailable
        self.detailBadge = detailBadge
    }
}

public struct SimulatorRuntimeItem: Identifiable, Hashable, Sendable {
    public let id: String // identifier UUID
    public let platform: String
    public let version: String
    public let build: String
    public let sizeBytes: Int64
    public let state: String
    public let isDeletable: Bool

    public init(
        id: String,
        platform: String,
        version: String,
        build: String,
        sizeBytes: Int64,
        state: String,
        isDeletable: Bool
    ) {
        self.id = id
        self.platform = platform
        self.version = version
        self.build = build
        self.sizeBytes = sizeBytes
        self.state = state
        self.isDeletable = isDeletable
    }

    public var displayName: String {
        "\(platform) \(version) (\(build))"
    }
}

// MARK: - Docker Engine / OrbStack / Colima Inspector Models

public struct DockerDiskCategorySummary: Identifiable, Hashable, Sendable {
    public let type: String // "Images", "Containers", "Local Volumes", "Build Cache"
    public let totalCount: Int
    public let activeCount: Int
    public let sizeBytes: Int64
    public let reclaimableBytes: Int64

    public var id: String { type }

    public init(type: String, totalCount: Int, activeCount: Int, sizeBytes: Int64, reclaimableBytes: Int64) {
        self.type = type
        self.totalCount = totalCount
        self.activeCount = activeCount
        self.sizeBytes = sizeBytes
        self.reclaimableBytes = reclaimableBytes
    }
}

public struct DockerImageItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let repository: String
    public let tag: String
    public let sizeBytes: Int64
    public let createdSince: String
    public let isDangling: Bool
    public let isInUse: Bool

    public init(
        id: String,
        repository: String,
        tag: String,
        sizeBytes: Int64,
        createdSince: String,
        isDangling: Bool,
        isInUse: Bool
    ) {
        self.id = id
        self.repository = repository
        self.tag = tag
        self.sizeBytes = sizeBytes
        self.createdSince = createdSince
        self.isDangling = isDangling
        self.isInUse = isInUse
    }

    public var shortID: String {
        let stripped = id.hasPrefix("sha256:") ? String(id.dropFirst(7)) : id
        return String(stripped.prefix(12))
    }

    public var displayName: String {
        if isDangling || repository == "<none>" {
            return "Dangling Image (\(shortID))"
        }
        return tag.isEmpty || tag == "<none>" ? repository : "\(repository):\(tag)"
    }
}

public struct DockerContainerItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let image: String
    public let state: String // "running", "exited", "dead", "created", "paused"
    public let status: String // e.g. "Exited (0) 3 days ago", "Up 2 hours"
    public let sizeBytes: Int64

    public init(id: String, name: String, image: String, state: String, status: String, sizeBytes: Int64) {
        self.id = id
        self.name = name
        self.image = image
        self.state = state
        self.status = status
        self.sizeBytes = sizeBytes
    }

    public var isRunning: Bool {
        let s = state.lowercased()
        return s == "running" || s == "restarting" || s == "paused"
    }

    public var isStoppedOrDead: Bool {
        !isRunning
    }
}

public struct DockerVolumeItem: Identifiable, Hashable, Sendable {
    public let name: String
    public let driver: String
    public let sizeBytes: Int64
    public let isInUse: Bool

    public var id: String { name }

    public init(name: String, driver: String, sizeBytes: Int64, isInUse: Bool) {
        self.name = name
        self.driver = driver
        self.sizeBytes = sizeBytes
        self.isInUse = isInUse
    }
}

public struct PodmanMachineItem: Identifiable, Hashable, Sendable {
    public let name: String
    public let vmType: String
    public let isRunning: Bool
    public let lastUp: String
    public let diskBytes: Int64
    public let configuredDiskBytes: Int64

    public var id: String { name }

    public init(
        name: String,
        vmType: String,
        isRunning: Bool,
        lastUp: String,
        diskBytes: Int64,
        configuredDiskBytes: Int64 = 0
    ) {
        self.name = name
        self.vmType = vmType
        self.isRunning = isRunning
        self.lastUp = lastUp
        self.diskBytes = diskBytes
        self.configuredDiskBytes = configuredDiskBytes
    }
}

public struct DockerOverview: Sendable {
    public let engine: ContainerEngineKind
    public let isCLIInstalled: Bool
    public let isDaemonRunning: Bool
    public let runtimeLabel: String
    public let diskSummary: [DockerDiskCategorySummary]
    public let images: [DockerImageItem]
    public let containers: [DockerContainerItem]
    public let volumes: [DockerVolumeItem]
    public let machines: [PodmanMachineItem]

    public init(
        engine: ContainerEngineKind = .docker,
        isCLIInstalled: Bool,
        isDaemonRunning: Bool,
        runtimeLabel: String,
        diskSummary: [DockerDiskCategorySummary],
        images: [DockerImageItem],
        containers: [DockerContainerItem],
        volumes: [DockerVolumeItem],
        machines: [PodmanMachineItem] = []
    ) {
        self.engine = engine
        self.isCLIInstalled = isCLIInstalled
        self.isDaemonRunning = isDaemonRunning
        self.runtimeLabel = runtimeLabel
        self.diskSummary = diskSummary
        self.images = images
        self.containers = containers
        self.volumes = volumes
        self.machines = machines
    }

    public static func empty(engine: ContainerEngineKind) -> DockerOverview {
        DockerOverview(
            engine: engine,
            isCLIInstalled: false,
            isDaemonRunning: false,
            runtimeLabel: engine.title,
            diskSummary: [],
            images: [],
            containers: [],
            volumes: [],
            machines: []
        )
    }

    public static let empty = DockerOverview.empty(engine: .docker)

    public var danglingImageCount: Int { images.filter(\.isDangling).count }
    public var danglingImageBytes: Int64 { images.filter(\.isDangling).reduce(0) { $0 + $1.sizeBytes } }
    public var unusedTaggedImages: [DockerImageItem] { images.filter { !$0.isDangling && !$0.isInUse } }
    public var stoppedContainers: [DockerContainerItem] { containers.filter(\.isStoppedOrDead) }
    public var runningContainers: [DockerContainerItem] { containers.filter(\.isRunning) }
    public var unusedVolumes: [DockerVolumeItem] { volumes.filter { !$0.isInUse } }

    public var imagesReclaimableBytes: Int64 {
        diskSummary.first(where: { $0.type.localizedCaseInsensitiveContains("image") })?.reclaimableBytes ?? 0
    }

    public var containersReclaimableBytes: Int64 {
        diskSummary.first(where: { $0.type.localizedCaseInsensitiveContains("container") })?.reclaimableBytes ?? 0
    }

    public var buildCacheReclaimableBytes: Int64 {
        diskSummary.first(where: { $0.type.localizedCaseInsensitiveContains("build") })?.reclaimableBytes ?? 0
    }

    public var volumesReclaimableBytes: Int64 {
        diskSummary.first(where: { $0.type.localizedCaseInsensitiveContains("volume") })?.reclaimableBytes ?? 0
    }

    /// Bytes safely reclaimable by `Prune Dead Docker` (stopped containers + dangling `<none>` images + BuildKit cache).
    /// Excludes volumes and tagged images that may still be wanted.
    public var safeDeadReclaimableBytes: Int64 {
        containersReclaimableBytes + danglingImageBytes + buildCacheReclaimableBytes
    }

    public var totalReclaimableBytes: Int64 {
        diskSummary.reduce(0) { $0 + $1.reclaimableBytes }
    }

    public var stoppedMachines: [PodmanMachineItem] { machines.filter { !$0.isRunning } }
    public var machinesDiskBytes: Int64 { machines.reduce(0) { $0 + $1.diskBytes } }

    public var totalUsedBytes: Int64 {
        let dfTotal = diskSummary.reduce(0) { $0 + $1.sizeBytes }
        return dfTotal > 0 ? dfTotal : machinesDiskBytes
    }

    public var hasInspectableItems: Bool {
        !images.isEmpty || !containers.isEmpty || !volumes.isEmpty || !machines.isEmpty || totalUsedBytes > 0
    }
}

// MARK: - Local LLM Models & Dead Weights Inspector (Ollama, HuggingFace/MLX, LM Studio, Jan, GPT4All)

public enum LocalLLMProvider: String, CaseIterable, Identifiable, Sendable {
    case ollama
    case huggingFace
    case lmStudio
    case jan
    case gpt4All

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ollama: "Ollama"
        case .huggingFace: "HuggingFace / MLX"
        case .lmStudio: "LM Studio"
        case .jan: "Jan"
        case .gpt4All: "GPT4All"
        }
    }

    public var icon: String {
        switch self {
        case .ollama: "brain.head.profile"
        case .huggingFace: "sparkles.rectangle.stack"
        case .lmStudio: "cpu"
        case .jan: "cube.transparent"
        case .gpt4All: "waveform.and.magnifyingglass"
        }
    }
}

public enum LocalLLMHealthState: String, Sendable {
    case deadPartial     // Interrupted .incomplete / *-partial / .tmp download (100% safe to clean)
    case deadOrphanBlob  // Unreferenced Ollama blob not linked by any manifest (100% safe to clean)
    case staleModel      // Installed model untouched >= 45 days (opt-in review)
    case activeModel     // Installed model used recently (< 45 days, opt-in review)

    public var isDeadJunk: Bool {
        self == .deadPartial || self == .deadOrphanBlob
    }

    public var badgeLabel: String? {
        switch self {
        case .deadPartial: "PARTIAL"
        case .deadOrphanBlob: "ORPHAN BLOB"
        case .staleModel: "IDLE"
        case .activeModel: nil
        }
    }
}

public struct LocalLLMItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let provider: LocalLLMProvider
    public let name: String
    public let detail: String
    public let path: String
    public let ollamaModelRef: String?
    public let sizeBytes: Int64
    public let modifiedAt: Date?
    public let idleDays: Int?
    public let health: LocalLLMHealthState
    public let isDirectory: Bool

    public init(
        id: String,
        provider: LocalLLMProvider,
        name: String,
        detail: String,
        path: String,
        ollamaModelRef: String? = nil,
        sizeBytes: Int64,
        modifiedAt: Date? = nil,
        idleDays: Int? = nil,
        health: LocalLLMHealthState,
        isDirectory: Bool = false
    ) {
        self.id = id
        self.provider = provider
        self.name = name
        self.detail = detail
        self.path = path
        self.ollamaModelRef = ollamaModelRef
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
        self.idleDays = idleDays
        self.health = health
        self.isDirectory = isDirectory
    }
}

public struct LocalLLMOverview: Sendable {
    public let items: [LocalLLMItem]
    public let detectedProviders: [LocalLLMProvider]

    public init(items: [LocalLLMItem], detectedProviders: [LocalLLMProvider]) {
        self.items = items
        self.detectedProviders = detectedProviders
    }

    public static let empty = LocalLLMOverview(items: [], detectedProviders: [])

    public var deadItems: [LocalLLMItem] { items.filter(\.health.isDeadJunk) }
    public var deadBytes: Int64 { deadItems.reduce(0) { $0 + $1.sizeBytes } }
    public var staleModels: [LocalLLMItem] { items.filter { $0.health == .staleModel } }
    public var staleBytes: Int64 { staleModels.reduce(0) { $0 + $1.sizeBytes } }
    public var installedModels: [LocalLLMItem] { items.filter { !$0.health.isDeadJunk } }
    public var totalBytes: Int64 { items.reduce(0) { $0 + $1.sizeBytes } }
    public var isEmpty: Bool { items.isEmpty }
}

// MARK: - Space Lens, Treemap & Duplicate File Models

public struct SpaceNode: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let path: String
    public let relativeParent: String?
    public let sizeBytes: Int64
    public let isDirectory: Bool
    public let itemCount: Int
    public let modifiedAt: Date?
    public let colorIndex: Int
    public let isApproximate: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        path: String,
        relativeParent: String? = nil,
        sizeBytes: Int64,
        isDirectory: Bool,
        itemCount: Int = 1,
        modifiedAt: Date? = nil,
        colorIndex: Int = 0,
        isApproximate: Bool = false
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.relativeParent = relativeParent
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.itemCount = itemCount
        self.modifiedAt = modifiedAt
        self.colorIndex = colorIndex
        self.isApproximate = isApproximate
    }
}

public struct TreemapTile: Identifiable, Sendable {
    public let id: String
    public let node: SpaceNode?
    public let label: String
    public let sizeBytes: Int64
    public let rect: CGRect
    public let colorIndex: Int
    public let isOther: Bool

    public init(
        id: String,
        node: SpaceNode?,
        label: String,
        sizeBytes: Int64,
        rect: CGRect,
        colorIndex: Int,
        isOther: Bool = false
    ) {
        self.id = id
        self.node = node
        self.label = label
        self.sizeBytes = sizeBytes
        self.rect = rect
        self.colorIndex = colorIndex
        self.isOther = isOther
    }
}

public struct DuplicateFileItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let path: String
    public let relativeParent: String
    public let sizeBytes: Int64
    public let modifiedAt: Date?
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        path: String,
        relativeParent: String,
        sizeBytes: Int64,
        modifiedAt: Date?,
        isSelected: Bool
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.relativeParent = relativeParent
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
        self.isSelected = isSelected
    }
}

public struct DuplicateGroup: Identifiable, Sendable {
    public let id: String // SHA256 hex digest
    public let fileSizeBytes: Int64
    public var files: [DuplicateFileItem]

    public init(id: String, fileSizeBytes: Int64, files: [DuplicateFileItem]) {
        self.id = id
        self.fileSizeBytes = fileSizeBytes
        self.files = files
    }

    public var reclaimableBytes: Int64 {
        fileSizeBytes * Int64(max(0, files.count - 1))
    }

    public var selectedBytes: Int64 {
        files.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedCount: Int {
        files.filter(\.isSelected).count
    }

    public var sampleName: String {
        files.first?.name ?? "Duplicate"
    }
}

// MARK: - Installed Applications, Orphaned Leftovers & Launch Agents

public struct AppSupportArtifact: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let label: String
    public let path: String
    public let sizeBytes: Int64
    public var isSelected: Bool

    public init(id: UUID = UUID(), label: String, path: String, sizeBytes: Int64, isSelected: Bool = true) {
        self.id = id
        self.label = label
        self.path = path
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
    }
}

public struct InstalledAppItem: Identifiable, Sendable {
    public let id: String // canonical path
    public let name: String
    public let bundleID: String
    public let version: String
    public let path: String
    public let parentLocation: String
    public let bundleSizeBytes: Int64
    public var supportArtifacts: [AppSupportArtifact]
    public let lastModified: Date?
    public let isSystemProtected: Bool
    public let isAppleBundle: Bool
    public let isRunning: Bool

    public init(
        id: String,
        name: String,
        bundleID: String,
        version: String,
        path: String,
        parentLocation: String,
        bundleSizeBytes: Int64,
        supportArtifacts: [AppSupportArtifact],
        lastModified: Date?,
        isSystemProtected: Bool,
        isAppleBundle: Bool,
        isRunning: Bool
    ) {
        self.id = id
        self.name = name
        self.bundleID = bundleID
        self.version = version
        self.path = path
        self.parentLocation = parentLocation
        self.bundleSizeBytes = bundleSizeBytes
        self.supportArtifacts = supportArtifacts
        self.lastModified = lastModified
        self.isSystemProtected = isSystemProtected
        self.isAppleBundle = isAppleBundle
        self.isRunning = isRunning
    }

    public var supportBytes: Int64 {
        supportArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedSupportArtifacts: [AppSupportArtifact] {
        supportArtifacts.filter(\.isSelected)
    }

    public var selectedSupportBytes: Int64 {
        selectedSupportArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }

    public var totalBytes: Int64 {
        bundleSizeBytes + supportBytes
    }
}

public struct OrphanedLeftoverItem: Identifiable, Hashable, Sendable {
    public let id: String // path
    public let bundleID: String
    public let kind: String
    public let path: String
    public let sizeBytes: Int64
    public let modifiedAt: Date?

    public init(id: String, bundleID: String, kind: String, path: String, sizeBytes: Int64, modifiedAt: Date?) {
        self.id = id
        self.bundleID = bundleID
        self.kind = kind
        self.path = path
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
    }
}

public struct LaunchAgentItem: Identifiable, Sendable {
    public let id: String // path
    public let label: String
    public let path: String
    public let program: String
    public let runAtLoad: Bool
    public let isDisabled: Bool
    public let isLoaded: Bool

    public init(
        id: String,
        label: String,
        path: String,
        program: String,
        runAtLoad: Bool,
        isDisabled: Bool,
        isLoaded: Bool
    ) {
        self.id = id
        self.label = label
        self.path = path
        self.program = program
        self.runAtLoad = runAtLoad
        self.isDisabled = isDisabled
        self.isLoaded = isLoaded
    }
}

// MARK: - Live System Telemetry Models

public struct StorageOverview: Sendable {
    public let totalBytes: Int64
    public let availableBytes: Int64
    public let purgeableBytes: Int64

    public init(totalBytes: Int64, availableBytes: Int64, purgeableBytes: Int64) {
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.purgeableBytes = purgeableBytes
    }

    public var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }

    public var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    public var isLowSpace: Bool {
        usedFraction >= 0.90 || availableBytes < 15_000_000_000
    }

    public static let empty = StorageOverview(totalBytes: 1, availableBytes: 1, purgeableBytes: 0)
}

public enum MemoryPressureLevel: Int, Sendable {
    case normal = 1
    case warn = 2
    case critical = 4

    public var label: String {
        switch self {
        case .normal: "Normal"
        case .warn: "Elevated"
        case .critical: "Critical"
        }
    }
}

public struct MemorySnapshot: Sendable {
    public let totalBytes: Int64
    public let appBytes: Int64
    public let wiredBytes: Int64
    public let compressedBytes: Int64
    public let freeBytes: Int64
    public let pressureLevel: MemoryPressureLevel

    public init(
        totalBytes: Int64,
        appBytes: Int64,
        wiredBytes: Int64,
        compressedBytes: Int64,
        freeBytes: Int64,
        pressureLevel: MemoryPressureLevel = .normal
    ) {
        self.totalBytes = totalBytes
        self.appBytes = appBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.freeBytes = freeBytes
        self.pressureLevel = pressureLevel
    }

    public var usedBytes: Int64 {
        appBytes + wiredBytes + compressedBytes
    }

    public var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    public static let empty = MemorySnapshot(totalBytes: 1, appBytes: 0, wiredBytes: 0, compressedBytes: 0, freeBytes: 1)
}

public struct CPUSnapshot: Sendable {
    public let userPercent: Double
    public let systemPercent: Double
    public let idlePercent: Double

    public init(userPercent: Double, systemPercent: Double, idlePercent: Double) {
        self.userPercent = userPercent
        self.systemPercent = systemPercent
        self.idlePercent = idlePercent
    }

    public var totalPercent: Double {
        min(100, max(0, userPercent + systemPercent))
    }

    public static let empty = CPUSnapshot(userPercent: 0, systemPercent: 0, idlePercent: 100)
}

public struct NetworkSnapshot: Sendable {
    public let downloadBytesPerSec: Double
    public let uploadBytesPerSec: Double

    public init(downloadBytesPerSec: Double, uploadBytesPerSec: Double) {
        self.downloadBytesPerSec = max(0, downloadBytesPerSec)
        self.uploadBytesPerSec = max(0, uploadBytesPerSec)
    }

    public var totalBytesPerSec: Double {
        downloadBytesPerSec + uploadBytesPerSec
    }

    public static let empty = NetworkSnapshot(downloadBytesPerSec: 0, uploadBytesPerSec: 0)
}

public struct DiskIOSnapshot: Sendable {
    public let readBytesPerSec: Double
    public let writeBytesPerSec: Double

    public init(readBytesPerSec: Double, writeBytesPerSec: Double) {
        self.readBytesPerSec = max(0, readBytesPerSec)
        self.writeBytesPerSec = max(0, writeBytesPerSec)
    }

    public var totalBytesPerSec: Double {
        readBytesPerSec + writeBytesPerSec
    }

    public static let empty = DiskIOSnapshot(readBytesPerSec: 0, writeBytesPerSec: 0)
}

public struct APFSSnapshotItem: Identifiable, Hashable, Sendable {
    public let id: String // raw snapshot name
    public let timestampString: String
    public let date: Date?

    public init(id: String, timestampString: String, date: Date?) {
        self.id = id
        self.timestampString = timestampString
        self.date = date
    }
}

public struct BatterySnapshot: Sendable {
    public let percent: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let hasBattery: Bool

    public init(percent: Int, isCharging: Bool, isPluggedIn: Bool, hasBattery: Bool) {
        self.percent = percent
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.hasBattery = hasBattery
    }

    public static let desktop = BatterySnapshot(percent: 100, isCharging: false, isPluggedIn: true, hasBattery: false)
}

public struct ProcessSnapshot: Identifiable, Sendable {
    public let id: Int32 // pid
    public let name: String
    public let cpuPercent: Double
    public let memoryMB: Double
    public let executablePath: String?
    public let canTerminate: Bool

    public init(
        id: Int32,
        name: String,
        cpuPercent: Double,
        memoryMB: Double,
        executablePath: String? = nil,
        canTerminate: Bool = false
    ) {
        self.id = id
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryMB = memoryMB
        self.executablePath = executablePath
        self.canTerminate = canTerminate
    }
}

public struct ListeningPortSnapshot: Identifiable, Hashable, Sendable {
    public let id: String
    public let port: UInt16
    public let pid: Int32
    public let processName: String
    public let executablePath: String?
    public let bindAddress: String
    public let isIPv6: Bool
    public let canTerminate: Bool

    public init(
        port: UInt16,
        pid: Int32,
        processName: String,
        executablePath: String? = nil,
        bindAddress: String,
        isIPv6: Bool = false,
        canTerminate: Bool = true
    ) {
        self.id = "\(pid):\(port):\(bindAddress)"
        self.port = port
        self.pid = pid
        self.processName = processName
        self.executablePath = executablePath
        self.bindAddress = bindAddress
        self.isIPv6 = isIPv6
        self.canTerminate = canTerminate
    }

    public var isExposedToNetwork: Bool {
        bindAddress == "0.0.0.0"
            || bindAddress == "::"
            || (!bindAddress.hasPrefix("127.") && bindAddress != "::1" && bindAddress != "localhost")
    }

    public var displayBind: String {
        if bindAddress == "127.0.0.1" || bindAddress == "::1" {
            return "localhost"
        }
        if bindAddress == "0.0.0.0" || bindAddress == "::" {
            return "0.0.0.0 (LAN)"
        }
        return bindAddress
    }

    public var copyableEndpoint: String {
        "localhost:\(port)"
    }

    public var browserURL: URL? {
        URL(string: "http://localhost:\(port)")
    }

    public var serviceHint: String? {
        switch port {
        case 3000, 3001: return "Web / Next"
        case 4000: return "API / Dev"
        case 4200: return "Angular"
        case 4321: return "Astro"
        case 5000, 5001: return "App / Flask"
        case 5173, 5174, 4173: return "Vite"
        case 5432, 5433: return "Postgres"
        case 6379: return "Redis"
        case 8000, 8008, 8080, 8081: return "HTTP"
        case 8443: return "HTTPS"
        case 8888: return "Jupyter"
        case 9000, 9090: return "Metrics"
        case 11434: return "Ollama"
        case 1234: return "LM Studio"
        case 3306: return "MySQL"
        case 27017: return "MongoDB"
        default: return nil
        }
    }
}

public struct SystemInfoSummary: Sendable {
    public let chipName: String
    public let osVersion: String
    public let coreCount: Int
    public let memoryGB: Int
    public let uptimeSeconds: TimeInterval

    public init(chipName: String, osVersion: String, coreCount: Int, memoryGB: Int, uptimeSeconds: TimeInterval) {
        self.chipName = chipName
        self.osVersion = osVersion
        self.coreCount = coreCount
        self.memoryGB = memoryGB
        self.uptimeSeconds = uptimeSeconds
    }
}

public enum ThermalSeverity: Sendable {
    case nominal
    case fair
    case serious
    case critical

    public var label: String {
        switch self {
        case .nominal: "Cool · Nominal"
        case .fair: "Warm · Fair"
        case .serious: "Hot · Serious"
        case .critical: "Critical"
        }
    }

    public var shortLabel: String {
        switch self {
        case .nominal: "Nominal"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Critical"
        }
    }
}

// MARK: - Cleanup History & Preferences

public struct CleanupRecord: Identifiable, Codable, Sendable {
    public let id: UUID
    public let date: Date
    public let reclaimedBytes: Int64
    public let itemsCleaned: Int
    public let summary: String
    public let wasPermanent: Bool

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        reclaimedBytes: Int64,
        itemsCleaned: Int,
        summary: String,
        wasPermanent: Bool = true
    ) {
        self.id = id
        self.date = date
        self.reclaimedBytes = reclaimedBytes
        self.itemsCleaned = itemsCleaned
        self.summary = summary
        self.wasPermanent = wasPermanent
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        reclaimedBytes = try c.decodeIfPresent(Int64.self, forKey: .reclaimedBytes) ?? 0
        itemsCleaned = try c.decodeIfPresent(Int.self, forKey: .itemsCleaned) ?? 0
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? "Cleanup"
        wasPermanent = try c.decodeIfPresent(Bool.self, forKey: .wasPermanent) ?? true
    }
}

public struct LusterPreferences: Codable, Sendable {
    public var surfaceMode: LusterSurfaceMode = .system
    public var themeID: LusterThemeID = .atelierAstra
    public var isTranslucentGlass: Bool = true
    public var translucencyLevel: Double = 1.0
    public var subtleMotionEnabled: Bool = true
    public var hasCompletedOnboarding: Bool = false
    public var soundEnabled: Bool = true
    public var moveToTrashOnly: Bool = true
    public var showHiddenInSpaceLens: Bool = true
    public var menuBarMode: MenuBarDisplayMode = .freeDisk
    public var smartCareAutoRefresh: SmartCareAutoRefreshMode = .onFocus
    public var healthAlertsEnabled: Bool = false
    public var lowDiskAlertThresholdGB: Int = 15
    public var projectRoots: [String] = []
    public var excludedPaths: [String] = []
    public var totalReclaimedAllTime: Int64 = 0
    public var totalTrashedAllTime: Int64 = 0
    public var history: [CleanupRecord] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        surfaceMode = try c.decodeIfPresent(LusterSurfaceMode.self, forKey: .surfaceMode) ?? .system
        themeID = try c.decodeIfPresent(LusterThemeID.self, forKey: .themeID) ?? .atelierAstra
        isTranslucentGlass = try c.decodeIfPresent(Bool.self, forKey: .isTranslucentGlass) ?? true
        let rawTranslucency = try c.decodeIfPresent(Double.self, forKey: .translucencyLevel) ?? 1.0
        translucencyLevel = min(1.0, max(0.0, rawTranslucency))
        subtleMotionEnabled = try c.decodeIfPresent(Bool.self, forKey: .subtleMotionEnabled) ?? true
        // Existing users upgrading from earlier versions skip fresh-install onboarding automatically.
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? true
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        moveToTrashOnly = try c.decodeIfPresent(Bool.self, forKey: .moveToTrashOnly) ?? true
        showHiddenInSpaceLens = try c.decodeIfPresent(Bool.self, forKey: .showHiddenInSpaceLens) ?? false
        menuBarMode = try c.decodeIfPresent(MenuBarDisplayMode.self, forKey: .menuBarMode) ?? .freeDisk
        smartCareAutoRefresh = try c.decodeIfPresent(SmartCareAutoRefreshMode.self, forKey: .smartCareAutoRefresh) ?? .onFocus
        healthAlertsEnabled = try c.decodeIfPresent(Bool.self, forKey: .healthAlertsEnabled) ?? false
        lowDiskAlertThresholdGB = try c.decodeIfPresent(Int.self, forKey: .lowDiskAlertThresholdGB) ?? 15
        projectRoots = try c.decodeIfPresent([String].self, forKey: .projectRoots) ?? []
        excludedPaths = try c.decodeIfPresent([String].self, forKey: .excludedPaths) ?? []
        totalReclaimedAllTime = try c.decodeIfPresent(Int64.self, forKey: .totalReclaimedAllTime) ?? 0
        totalTrashedAllTime = try c.decodeIfPresent(Int64.self, forKey: .totalTrashedAllTime) ?? 0
        history = try c.decodeIfPresent([CleanupRecord].self, forKey: .history) ?? []
    }
}

// MARK: - Unified Locale-Consistent Formatting Helpers

public enum ByteFormat {
    /// Disk / file storage formatting (SI base-1000, consistent across all UI surfaces).
    public static func string(_ bytes: Int64, approximate: Bool = false) -> String {
        let clamped = max(0, bytes)
        let prefix = approximate ? "≥ " : ""
        if clamped == 0 {
            return "0 KB"
        }
        return prefix + clamped.formatted(
            .byteCount(style: .file, allowedUnits: [.bytes, .kb, .mb, .gb, .tb], spellsOutZero: false)
        )
    }

    /// Compact disk storage string (SI base-1000, matching locale decimal separator with `string`).
    public static func compactGB(_ bytes: Int64) -> String {
        let clamped = max(0, bytes)
        if clamped == 0 { return "0 GB" }
        return clamped.formatted(
            .byteCount(style: .file, allowedUnits: [.mb, .gb, .tb], spellsOutZero: false)
        )
    }

    /// RAM / physical memory formatting (binary base-1024 GiB so breakdown rows sum accurately to 16 GB / 32 GB).
    public static func memory(_ bytes: Int64) -> String {
        let clamped = max(0, bytes)
        if clamped == 0 { return "0 MB" }
        return clamped.formatted(
            .byteCount(style: .memory, allowedUnits: [.mb, .gb], spellsOutZero: false)
        )
    }

    /// Live throughput string (e.g. `12,4 MB/s`, `420 KB/s`, `0 KB/s`).
    public static func rate(_ bytesPerSec: Double) -> String {
        let clamped = Int64(max(0, bytesPerSec.rounded()))
        if clamped < 1_000 {
            return "0 KB/s"
        }
        let base = clamped.formatted(
            .byteCount(style: .file, allowedUnits: [.kb, .mb, .gb], spellsOutZero: false)
        )
        return "\(base)/s"
    }

    public static func count(_ n: Int, singular: String, plural: String? = nil) -> String {
        let word = n == 1 ? singular : (plural ?? "\(singular)s")
        return "\(n) \(word)"
    }

    public static func abbreviateHome(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    public static func uptimeString(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let mins = (total % 3600) / 60
        if days > 0 {
            return "\(days)d \(hours)h \(mins)m"
        } else if hours > 0 {
            return "\(hours)h \(mins)m"
        } else {
            return "\(mins)m"
        }
    }

    /// Quiet human-friendly freshness string (`just now`, `5m ago`, `2h ago`, `1d ago`).
    public static func relativeUpdated(since date: Date, now: Date = Date()) -> String {
        let elapsed = max(0, now.timeIntervalSince(date))
        let mins = Int(elapsed / 60)
        if mins < 1 {
            return "just now"
        } else if mins < 60 {
            return "\(mins)m ago"
        }
        let hours = mins / 60
        if hours < 24 {
            return "\(hours)h ago"
        }
        let days = hours / 24
        return "\(days)d ago"
    }
}
