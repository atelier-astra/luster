import Foundation
import SwiftUI

// MARK: - Studio Navigation

enum LusterTab: String, CaseIterable, Identifiable, Sendable {
    case smartCare
    case spaceLens
    case devJunk
    case apps
    case monitor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartCare: "Smart Care"
        case .spaceLens: "Space Lens"
        case .devJunk: "Dev Junk"
        case .apps: "Apps"
        case .monitor: "Monitor"
        }
    }

    var icon: String {
        switch self {
        case .smartCare: "sparkles"
        case .spaceLens: "chart.pie"
        case .devJunk: "hammer"
        case .apps: "square.grid.2x2"
        case .monitor: "gauge.with.dots.needle.67percent"
        }
    }
}

// MARK: - Atelier Astra Liquid Glass Themes

enum LusterThemeID: String, CaseIterable, Identifiable, Codable, Sendable {
    case atelierAstra
    case kyotoSlate
    case alpineDawn
    case nordicFrost
    case midnightCedar

    var id: String { rawValue }

    var name: String {
        switch self {
        case .atelierAstra: "Atelier Astra"
        case .kyotoSlate: "Kyoto Slate"
        case .alpineDawn: "Alpine Dawn"
        case .nordicFrost: "Nordic Frost"
        case .midnightCedar: "Midnight Cedar"
        }
    }

    var baseTop: Color {
        switch self {
        case .atelierAstra: Color(red: 0.027, green: 0.043, blue: 0.071)
        case .kyotoSlate: Color(red: 0.055, green: 0.075, blue: 0.118)
        case .alpineDawn: Color(red: 0.105, green: 0.068, blue: 0.105)
        case .nordicFrost: Color(red: 0.035, green: 0.082, blue: 0.108)
        case .midnightCedar: Color(red: 0.092, green: 0.060, blue: 0.048)
        }
    }

    var baseMid: Color {
        switch self {
        case .atelierAstra: Color(red: 0.047, green: 0.071, blue: 0.118)
        case .kyotoSlate: Color(red: 0.078, green: 0.102, blue: 0.156)
        case .alpineDawn: Color(red: 0.145, green: 0.090, blue: 0.130)
        case .nordicFrost: Color(red: 0.052, green: 0.114, blue: 0.145)
        case .midnightCedar: Color(red: 0.130, green: 0.082, blue: 0.060)
        }
    }

    var baseBottom: Color {
        switch self {
        case .atelierAstra: Color(red: 0.020, green: 0.031, blue: 0.055)
        case .kyotoSlate: Color(red: 0.040, green: 0.052, blue: 0.086)
        case .alpineDawn: Color(red: 0.068, green: 0.048, blue: 0.078)
        case .nordicFrost: Color(red: 0.024, green: 0.056, blue: 0.076)
        case .midnightCedar: Color(red: 0.058, green: 0.038, blue: 0.032)
        }
    }

    var accent: Color {
        switch self {
        case .atelierAstra: Color(red: 63.0 / 255.0, green: 242.0 / 255.0, blue: 1.0)
        case .kyotoSlate: Color(red: 0.56, green: 0.80, blue: 0.96)
        case .alpineDawn: Color(red: 0.96, green: 0.72, blue: 0.62)
        case .nordicFrost: Color(red: 0.45, green: 0.88, blue: 0.82)
        case .midnightCedar: Color(red: 0.96, green: 0.74, blue: 0.44)
        }
    }

    var secondaryAccent: Color {
        switch self {
        case .atelierAstra: Color(red: 1.0, green: 180.0 / 255.0, blue: 94.0 / 255.0)
        case .kyotoSlate: Color(red: 0.68, green: 0.60, blue: 1.0)
        case .alpineDawn: Color(red: 0.98, green: 0.84, blue: 0.56)
        case .nordicFrost: Color(red: 0.54, green: 0.76, blue: 1.0)
        case .midnightCedar: Color(red: 0.94, green: 0.54, blue: 0.46)
        }
    }
}

// MARK: - Junk & Cleanup Models

enum CleanCategoryKind: String, CaseIterable, Identifiable, Sendable {
    case userCaches
    case browserCaches
    case systemLogs
    case mailAndQuickLook
    case trashBin
    case oldInstallers

    // Developer Junk Categories
    case xcodeDerivedData
    case xcodeDeviceSupport
    case simulatorCaches
    case swiftAndClangCaches
    case homebrewCache
    case nodePackageCaches
    case pythonAndJvmCaches
    case projectBuildArtifacts

    var id: String { rawValue }

    var isDevCategory: Bool {
        switch self {
        case .xcodeDerivedData, .xcodeDeviceSupport, .simulatorCaches,
             .swiftAndClangCaches, .homebrewCache, .nodePackageCaches,
             .pythonAndJvmCaches, .projectBuildArtifacts:
            true
        default:
            false
        }
    }

    var title: String {
        switch self {
        case .userCaches: "User App Caches"
        case .browserCaches: "Browser & Web Caches"
        case .systemLogs: "Logs & Crash Reports"
        case .mailAndQuickLook: "Thumbnails & Previews"
        case .trashBin: "Trash Bin"
        case .oldInstallers: "Old Installers (>14d)"
        case .xcodeDerivedData: "Xcode DerivedData"
        case .xcodeDeviceSupport: "Xcode DeviceSupport & Archives"
        case .simulatorCaches: "CoreSimulator Caches"
        case .swiftAndClangCaches: "SwiftPM & Clang Caches"
        case .homebrewCache: "Homebrew Downloads"
        case .nodePackageCaches: "npm / pnpm / Yarn / Bun"
        case .pythonAndJvmCaches: "pip / uv / Gradle / Cargo"
        case .projectBuildArtifacts: "Project Build Folders"
        }
    }

    var subtitle: String {
        switch self {
        case .userCaches: "Rebuildable app cache folders in ~/Library/Caches"
        case .browserCaches: "Safari, Chrome, Brave, Firefox & Electron caches"
        case .systemLogs: "Diagnostic logs & crash dumps in ~/Library/Logs"
        case .mailAndQuickLook: "QuickLook previews & saved window states"
        case .trashBin: "Items waiting in ~/.Trash"
        case .oldInstallers: "DMG & PKG installers in Downloads older than 14 days"
        case .xcodeDerivedData: "Compiled Xcode intermediates & index stores"
        case .xcodeDeviceSupport: "Cached iOS/watchOS symbol images & archives"
        case .simulatorCaches: "Runtime dyld & simulator cache data"
        case .swiftAndClangCaches: "Swift package repositories & module caches"
        case .homebrewCache: "Cached bottles & formula downloads"
        case .nodePackageCaches: "Local JavaScript package manager caches"
        case .pythonAndJvmCaches: "Python wheels, Gradle caches & Cargo registry"
        case .projectBuildArtifacts: ".build, target, and build folders in ~/projects"
        }
    }

    var icon: String {
        switch self {
        case .userCaches: "archivebox"
        case .browserCaches: "globe"
        case .systemLogs: "doc.text"
        case .mailAndQuickLook: "eye"
        case .trashBin: "trash"
        case .oldInstallers: "shippingbox"
        case .xcodeDerivedData: "hammer.fill"
        case .xcodeDeviceSupport: "iphone"
        case .simulatorCaches: "apps.iphone"
        case .swiftAndClangCaches: "swift"
        case .homebrewCache: "mug"
        case .nodePackageCaches: "shippingbox.fill"
        case .pythonAndJvmCaches: "cube.transparent"
        case .projectBuildArtifacts: "folder.badge.gearshape"
        }
    }

    var defaultSelected: Bool {
        switch self {
        case .oldInstallers, .xcodeDeviceSupport, .projectBuildArtifacts:
            false // Opt-in for extra safety!
        default:
            true
        }
    }
}

struct CleanableItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let path: String
    let sizeBytes: Int64
    let category: CleanCategoryKind
    let isDirectory: Bool
    var isSelected: Bool
    let modifiedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        sizeBytes: Int64,
        category: CleanCategoryKind,
        isDirectory: Bool,
        isSelected: Bool,
        modifiedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.category = category
        self.isDirectory = isDirectory
        self.isSelected = isSelected
        self.modifiedAt = modifiedAt
    }
}

struct CleanCategoryGroup: Identifiable, Sendable {
    let kind: CleanCategoryKind
    var items: [CleanableItem]
    var isExpanded: Bool = false

    var id: CleanCategoryKind { kind }

    var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedCount: Int {
        items.filter(\.isSelected).count
    }

    var allSelected: Bool {
        !items.isEmpty && items.allSatisfy(\.isSelected)
    }
}

// MARK: - Space Lens Models

struct SpaceNode: Identifiable, Sendable {
    let id: UUID
    let name: String
    let path: String
    let sizeBytes: Int64
    let isDirectory: Bool
    let itemCount: Int
    let modifiedAt: Date?
    let colorIndex: Int

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        sizeBytes: Int64,
        isDirectory: Bool,
        itemCount: Int = 1,
        modifiedAt: Date? = nil,
        colorIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.itemCount = itemCount
        self.modifiedAt = modifiedAt
        self.colorIndex = colorIndex
    }
}

// MARK: - Installed Applications & Launch Agents Models

struct AppSupportArtifact: Identifiable, Hashable, Sendable {
    let id: UUID
    let label: String
    let path: String
    let sizeBytes: Int64
    var isSelected: Bool

    init(id: UUID = UUID(), label: String, path: String, sizeBytes: Int64, isSelected: Bool = true) {
        self.id = id
        self.label = label
        self.path = path
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
    }
}

struct InstalledAppItem: Identifiable, Sendable {
    let id: String // path
    let name: String
    let bundleID: String
    let version: String
    let path: String
    let bundleSizeBytes: Int64
    var supportArtifacts: [AppSupportArtifact]
    let lastModified: Date?
    let isAppleSystemApp: Bool

    var supportBytes: Int64 {
        supportArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalBytes: Int64 {
        bundleSizeBytes + supportBytes
    }
}

struct LaunchAgentItem: Identifiable, Sendable {
    let id: String // path
    let label: String
    let path: String
    let program: String
    let runAtLoad: Bool
    let isDisabled: Bool
}

// MARK: - Live System Telemetry Models

struct StorageOverview: Sendable {
    let totalBytes: Int64
    let availableBytes: Int64
    let purgeableBytes: Int64

    var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }

    var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    static let empty = StorageOverview(totalBytes: 1, availableBytes: 1, purgeableBytes: 0)
}

struct MemorySnapshot: Sendable {
    let totalBytes: Int64
    let activeBytes: Int64
    let wiredBytes: Int64
    let compressedBytes: Int64
    let freeBytes: Int64

    var usedBytes: Int64 {
        activeBytes + wiredBytes + compressedBytes
    }

    var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    static let empty = MemorySnapshot(totalBytes: 1, activeBytes: 0, wiredBytes: 0, compressedBytes: 0, freeBytes: 1)
}

struct CPUSnapshot: Sendable {
    let userPercent: Double
    let systemPercent: Double
    let idlePercent: Double

    var totalPercent: Double {
        min(100, max(0, userPercent + systemPercent))
    }

    static let empty = CPUSnapshot(userPercent: 0, systemPercent: 0, idlePercent: 100)
}

struct BatterySnapshot: Sendable {
    let percent: Int
    let isCharging: Bool
    let isPluggedIn: Bool
    let hasBattery: Bool

    static let desktop = BatterySnapshot(percent: 100, isCharging: false, isPluggedIn: true, hasBattery: false)
}

struct ProcessSnapshot: Identifiable, Sendable {
    let id: Int32 // pid
    let name: String
    let cpuPercent: Double
    let memoryMB: Double
}

struct SystemInfoSummary: Sendable {
    let chipName: String
    let osVersion: String
    let coreCount: Int
    let memoryGB: Int
    let uptimeSeconds: TimeInterval
}

// MARK: - Cleanup History & Preferences

struct CleanupRecord: Identifiable, Codable, Sendable {
    let id: UUID
    let date: Date
    let reclaimedBytes: Int64
    let itemsCleaned: Int
    let summary: String

    init(id: UUID = UUID(), date: Date = Date(), reclaimedBytes: Int64, itemsCleaned: Int, summary: String) {
        self.id = id
        self.date = date
        self.reclaimedBytes = reclaimedBytes
        self.itemsCleaned = itemsCleaned
        self.summary = summary
    }
}

struct LusterPreferences: Codable, Sendable {
    var themeID: LusterThemeID = .atelierAstra
    var isTranslucentGlass: Bool = false
    var soundEnabled: Bool = true
    var moveToTrashOnly: Bool = true
    var totalReclaimedAllTime: Int64 = 0
    var history: [CleanupRecord] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        themeID = try c.decodeIfPresent(LusterThemeID.self, forKey: .themeID) ?? .atelierAstra
        isTranslucentGlass = try c.decodeIfPresent(Bool.self, forKey: .isTranslucentGlass) ?? false
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        moveToTrashOnly = try c.decodeIfPresent(Bool.self, forKey: .moveToTrashOnly) ?? true
        totalReclaimedAllTime = try c.decodeIfPresent(Int64.self, forKey: .totalReclaimedAllTime) ?? 0
        history = try c.decodeIfPresent([CleanupRecord].self, forKey: .history) ?? []
    }
}

// MARK: - Formatting Helpers

enum ByteFormat {
    static func string(_ bytes: Int64) -> String {
        let clamped = max(0, bytes)
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: clamped)
    }

    static func compactGB(_ bytes: Int64) -> String {
        let gb = Double(max(0, bytes)) / 1_000_000_000.0
        if gb >= 100 {
            return String(format: "%.0f GB", gb)
        } else if gb >= 10 {
            return String(format: "%.1f GB", gb)
        } else {
            return String(format: "%.2f GB", gb)
        }
    }

    static func uptimeString(_ seconds: TimeInterval) -> String {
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
}
