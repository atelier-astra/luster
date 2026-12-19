import AppKit
import CoreServices
import Darwin
import Foundation

public struct CleanExecutionResult: Sendable {
    public let cleanedPaths: Set<String>
    public let trashedEntries: [TrashedEntry]
    public let permanentBytes: Int64
    public let movedToTrashBytes: Int64
    public let cleanedCount: Int
    public let errors: [String]

    public var totalHandledBytes: Int64 {
        permanentBytes + movedToTrashBytes
    }
}

public struct TrashPathsResult: Sendable {
    public let trashedPaths: Set<String>
    public let trashedEntries: [TrashedEntry]
    public let trashedBytes: Int64
    public let cleanedCount: Int
    public let errors: [String]
}

/// Ultra-fast, parallel, safety-first native macOS disk, cache, developer junk, and app scanner.
/// Uses Spotlight `MDItem` metadata for instant `.app`/bundle sizing and multi-core Darwin `getattrlistbulk(2)`
/// (`ATTR_FILE_ALLOCSIZE` with `fts_open` fallback), hardlink inode deduplication, iCloud `SF_DATALESS` filtering, and Task cancellation.
public enum SystemScanner {
    /// Darwin `<sys/stat.h>` `SF_DATALESS` (0x40000000): iCloud / cloud-evicted placeholder consuming 0 local blocks.
    private static let sfDatalessFlag: UInt32 = 0x4000_0000

    public static let protectedCachePrefixes: [String] = [
        "com.apple.bird",
        "com.apple.CloudKit",
        "com.apple.accountsd",
        "com.apple.appleaccountd",
        "com.apple.amsaccountsd",
        "com.apple.amsengagementd",
        "com.apple.AppleMediaServices",
        "com.apple.appstoreagent",
        "com.apple.storekitagent",
        "com.apple.intelligenceflow",
        "com.apple.security",
        "com.apple.Spotlight",
        "com.apple.metadata",
        "com.apple.homed",
        "com.apple.photolibraryd",
        "com.apple.findmy",
        "com.apple.nsurlsessiond",
        "com.apple.containermanagerd",
        "CloudKit",
        "SiriTTS",
        "GeoServices"
    ]

    /// High-cost caches (IDE indexes, downloaded Playwright browsers, language servers) shown opt-in for safety.
    public static let optInCacheHints: [(needle: String, reason: String)] = [
        ("JetBrains", "IDE indexes · slow to rebuild"),
        ("ms-playwright", "Playwright browser binaries"),
        ("playwright", "Playwright browser binaries"),
        ("puppeteer", "Puppeteer browser binaries"),
        ("cypress", "Cypress test binaries"),
        ("jdtls", "Java language server index"),
        ("huggingface", "Cached ML model files")
    ]

    /// Developer caches handled exclusively in Dev Junk so they never duplicate in Smart Care.
    public static let devCacheExclusions: Set<String> = [
        "Homebrew",
        "pip",
        "uv",
        "Yarn",
        "CocoaPods",
        "org.swift.swiftpm",
        "com.apple.dt.Xcode",
        "go-build"
    ]

    private static let browserCacheHints: [String] = [
        "Google", "Chrome", "BraveSoftware", "Firefox", "Mozilla",
        "com.apple.Safari", "Arc", "company.thebrowser", "Microsoft Edge",
        "Vivaldi", "Opera", "Zen"
    ]

    private struct InodeKey: Hashable {
        let dev: dev_t
        let ino: ino_t
    }

    // MARK: - Full Disk Access Check (Silent, Non-Blocking)

    /// Silently probes whether Luster can read TCC-protected user directories (Full Disk Access).
    public static func hasFullDiskAccess() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let probes = [
            home.appendingPathComponent("Library/Safari", isDirectory: true),
            home.appendingPathComponent("Library/Mail", isDirectory: true),
            home.appendingPathComponent(".Trash", isDirectory: true)
        ]
        for probe in probes {
            guard FileManager.default.fileExists(atPath: probe.path) else { continue }
            let fd = open(probe.path, O_RDONLY | O_DIRECTORY)
            if fd >= 0 {
                close(fd)
                return true
            }
            if errno == EPERM || errno == EACCES {
                return false
            }
        }
        return true
    }

    /// Default developer project root directories discovered on the current Mac.
    public static func discoverDefaultProjectRoots() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default
        let names = ["projects", "Projects", "Developer", "Code", "Workspace", "dev", "src"]
        var seen = Set<String>()
        var found: [String] = []
        for name in names {
            let url = home.appendingPathComponent(name, isDirectory: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                let canon = url.resolvingSymlinksInPath().standardizedFileURL.path
                if seen.insert(canon).inserted {
                    found.append(url.path)
                }
            }
        }
        return found
    }

    // MARK: - Instant Spotlight Metadata Sizing (for .app & packages)

    public static func spotlightSize(at url: URL) -> Int64? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        if let phys = MDItemCopyAttribute(item, "kMDItemPhysicalSize" as CFString) as? NSNumber, phys.int64Value > 0 {
            return phys.int64Value
        }
        if let logical = MDItemCopyAttribute(item, kMDItemFSSize) as? NSNumber, logical.int64Value > 0 {
            return logical.int64Value
        }
        return nil
    }

    // MARK: - Parallel Darwin getattrlistbulk(2) APFS-Aware Sizing

    public static func sizeOfItem(
        at url: URL,
        maxEntries: Int = 50_000,
        maxDepth: Int = 10
    ) -> (bytes: Int64, count: Int, truncated: Bool) {
        let ext = url.pathExtension.lowercased()
        if ext == "app" || ext == "xcarchive" || ext == "framework" {
            if let md = spotlightSize(at: url) {
                return (md, 1, false)
            }
        }
        return DarwinFastWalker.sizeOfItem(at: url, maxEntries: maxEntries, maxDepth: maxDepth)
    }

    // MARK: - 1. Smart Care Junk Scan (Parallel)

    public static func scanSmartCare(
        runningBundleIDs: Set<String> = [],
        runningAppNames: Set<String> = [],
        excludedPaths: Set<String> = []
    ) async -> [CleanCategoryGroup] {
        let home = FileManager.default.homeDirectoryForCurrentUser

        async let cachesResult = scanLibraryCaches(
            home: home,
            runningBundleIDs: runningBundleIDs,
            runningAppNames: runningAppNames,
            excludedPaths: excludedPaths
        )
        async let savedStates = scanSavedApplicationStates(
            home: home,
            runningBundleIDs: runningBundleIDs,
            excludedPaths: excludedPaths
        )
        async let logs = scanUserLogs(home: home, excludedPaths: excludedPaths)
        async let crashes = scanCrashReports(
            in: home.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true),
            excludedPaths: excludedPaths
        )
        async let trash = scanTrashItems(home: home, excludedPaths: excludedPaths)
        async let installers = scanOldInstallers(home: home, excludedPaths: excludedPaths)
        async let iosBackups = scanIOSBackups(
            in: home.appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true),
            excludedPaths: excludedPaths
        )

        let (userCaches, browserCaches, quickLookCaches) = await cachesResult
        let previewItems = (quickLookCaches + (await savedStates)).sorted { $0.sizeBytes > $1.sizeBytes }

        let ordered: [(CleanCategoryKind, [CleanableItem])] = [
            (.userCaches, userCaches.sorted { $0.sizeBytes > $1.sizeBytes }),
            (.browserCaches, browserCaches.sorted { $0.sizeBytes > $1.sizeBytes }),
            (.systemLogs, (await logs).sorted { $0.sizeBytes > $1.sizeBytes }),
            (.crashReports, (await crashes).sorted { $0.sizeBytes > $1.sizeBytes }),
            (.mailAndQuickLook, previewItems),
            (.trashBin, (await trash).sorted { $0.sizeBytes > $1.sizeBytes }),
            (.oldInstallers, (await installers).sorted { $0.sizeBytes > $1.sizeBytes }),
            (.iosBackups, (await iosBackups).sorted { $0.sizeBytes > $1.sizeBytes })
        ]

        return ordered.map { kind, items in
            CleanCategoryGroup(kind: kind, items: items, isExpanded: false)
        }
    }

    private static func scanLibraryCaches(
        home: URL,
        runningBundleIDs: Set<String>,
        runningAppNames: Set<String>,
        excludedPaths: Set<String>
    ) async -> (user: [CleanableItem], browser: [CleanableItem], quickLook: [CleanableItem]) {
        let fm = FileManager.default
        let cachesURL = home.appendingPathComponent("Library/Caches", isDirectory: true)
        guard let children = try? fm.contentsOfDirectory(
            at: cachesURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return ([], [], [])
        }

        var userItems: [CleanableItem] = []
        var browserItems: [CleanableItem] = []
        var previewItems: [CleanableItem] = []

        for child in children {
            if Task.isCancelled { break }
            if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
            let name = child.lastPathComponent
            if isProtectedCache(name) { continue }
            if devCacheExclusions.contains(name) { continue }

            let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            let measured = sizeOfItem(at: child, maxEntries: 25_000, maxDepth: 8)
            guard measured.bytes >= 256_000 else { continue }

            let isBrowser = browserCacheHints.contains(where: { name.localizedCaseInsensitiveContains($0) })
            let isQuickLook = name.localizedCaseInsensitiveContains("QuickLook")
                || name.localizedCaseInsensitiveContains("com.apple.iconservices")
            let cat: CleanCategoryKind = isQuickLook ? .mailAndQuickLook : (isBrowser ? .browserCaches : .userCaches)

            let optInMatch = optInCacheHints.first(where: { name.localizedCaseInsensitiveContains($0.needle) })
            let appRunning = isCacheForRunningApp(
                cacheFolderName: name,
                runningBundleIDs: runningBundleIDs,
                runningAppNames: runningAppNames
            )

            let warning: String?
            let selected: Bool
            if let optInMatch {
                warning = optInMatch.reason
                selected = false
            } else if appRunning {
                warning = "App is currently running"
                selected = false
            } else {
                warning = nil
                selected = cat.defaultSelected
            }

            let item = CleanableItem(
                name: friendlyCacheName(name),
                path: child.path,
                sizeBytes: measured.bytes,
                category: cat,
                isDirectory: rv?.isDirectory ?? true,
                isSelected: selected,
                modifiedAt: rv?.contentModificationDate,
                isApproximate: measured.truncated,
                warningNote: warning
            )
            switch cat {
            case .browserCaches: browserItems.append(item)
            case .mailAndQuickLook: previewItems.append(item)
            default: userItems.append(item)
            }
        }
        return (userItems, browserItems, previewItems)
    }

    /// Scans individual `.savedState` children rather than the parent `Saved Application State` folder.
    private static func scanSavedApplicationStates(
        home: URL,
        runningBundleIDs: Set<String>,
        excludedPaths: Set<String>
    ) async -> [CleanableItem] {
        let fm = FileManager.default
        let savedStateURL = home.appendingPathComponent("Library/Saved Application State", isDirectory: true)
        guard let children = try? fm.contentsOfDirectory(
            at: savedStateURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanableItem] = []
        for child in children {
            if Task.isCancelled { break }
            if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
            let rawName = child.lastPathComponent
            let bundleID = rawName.hasSuffix(".savedState")
                ? String(rawName.dropLast(".savedState".count))
                : rawName
            let measured = sizeOfItem(at: child, maxEntries: 4_000, maxDepth: 4)
            guard measured.bytes >= 64_000 else { continue }
            let isRunning = runningBundleIDs.contains(bundleID.lowercased())
            let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            items.append(
                CleanableItem(
                    name: "\(friendlyCacheName(bundleID)) Window State",
                    path: child.path,
                    sizeBytes: measured.bytes,
                    category: .mailAndQuickLook,
                    isDirectory: rv?.isDirectory ?? true,
                    isSelected: !isRunning,
                    modifiedAt: rv?.contentModificationDate,
                    isApproximate: measured.truncated,
                    warningNote: isRunning ? "App is currently running" : nil
                )
            )
        }
        return items
    }

    private static func scanUserLogs(home: URL, excludedPaths: Set<String>) async -> [CleanableItem] {
        let fm = FileManager.default
        let logsURL = home.appendingPathComponent("Library/Logs", isDirectory: true)
        guard let children = try? fm.contentsOfDirectory(
            at: logsURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanableItem] = []
        for child in children {
            if Task.isCancelled { break }
            if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
            // CoreSimulator logs belong to Dev Junk; DiagnosticReports has its own dedicated file-level scanner
            if child.lastPathComponent == "CoreSimulator" || child.lastPathComponent == "DiagnosticReports" { continue }
            let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            let measured = sizeOfItem(at: child, maxEntries: 10_000, maxDepth: 5)
            guard measured.bytes >= 128_000 else { continue }
            items.append(
                CleanableItem(
                    name: child.lastPathComponent,
                    path: child.path,
                    sizeBytes: measured.bytes,
                    category: .systemLogs,
                    isDirectory: rv?.isDirectory ?? false,
                    isSelected: true,
                    modifiedAt: rv?.contentModificationDate,
                    isApproximate: measured.truncated
                )
            )
        }
        return items
    }

    /// Scans individual crash dumps & diagnostic reports (`.ips`, `.crash`, `.diag`, `.hang`, `.spin`, `.panic`)
    /// inside `~/Library/Logs/DiagnosticReports` (and `Retired/`), never removing the container directory itself.
    public static func scanCrashReports(
        in reportsDir: URL,
        excludedPaths: Set<String> = []
    ) async -> [CleanableItem] {
        let fm = FileManager.default
        let validExts: Set<String> = ["ips", "crash", "diag", "hang", "spin", "panic", "log", "synced"]
        let searchDirs = [
            reportsDir,
            reportsDir.appendingPathComponent("Retired", isDirectory: true)
        ]

        var items: [CleanableItem] = []
        for dir in searchDirs {
            guard let children = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for child in children {
                if Task.isCancelled { break }
                if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
                let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
                if rv?.isDirectory == true { continue }
                let ext = child.pathExtension.lowercased()
                guard validExts.contains(ext) else { continue }
                let measured = sizeOfItem(at: child, maxEntries: 5, maxDepth: 1)
                guard measured.bytes >= 4_096 else { continue }
                items.append(
                    CleanableItem(
                        name: child.lastPathComponent,
                        path: child.path,
                        sizeBytes: measured.bytes,
                        category: .crashReports,
                        isDirectory: false,
                        isSelected: true,
                        modifiedAt: rv?.contentModificationDate,
                        isApproximate: measured.truncated
                    )
                )
            }
        }
        items.sort { $0.sizeBytes > $1.sizeBytes }
        return Array(items.prefix(60))
    }

    /// Scans local iPhone / iPad backups inside `~/Library/Application Support/MobileSync/Backup`.
    /// Reads each backup's `Info.plist` for friendly Device Name & iOS version, always strictly opt-in.
    public static func scanIOSBackups(
        in backupRoot: URL,
        excludedPaths: Set<String> = []
    ) async -> [CleanableItem] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: backupRoot,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanableItem] = []
        for child in children {
            if Task.isCancelled { break }
            if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
            let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            guard rv?.isDirectory == true else { continue }

            let measured = sizeOfItem(at: child, maxEntries: 60_000, maxDepth: 6)
            guard measured.bytes >= 1_000_000 else { continue }

            var displayName = "iOS Backup · \(String(child.lastPathComponent.prefix(12)))"
            var backupDate = rv?.contentModificationDate
            let infoPlist = child.appendingPathComponent("Info.plist")
            if let data = try? Data(contentsOf: infoPlist),
               let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                let deviceName = (dict["Display Name"] as? String) ?? (dict["Device Name"] as? String)
                let productVersion = dict["Product Version"] as? String
                if let deviceName, !deviceName.isEmpty {
                    if let productVersion, !productVersion.isEmpty {
                        displayName = "\(deviceName) · iOS \(productVersion)"
                    } else {
                        displayName = deviceName
                    }
                }
                if let lastDate = dict["Last Backup Date"] as? Date {
                    backupDate = lastDate
                }
            }

            items.append(
                CleanableItem(
                    name: displayName,
                    path: child.path,
                    sizeBytes: measured.bytes,
                    category: .iosBackups,
                    isDirectory: true,
                    isSelected: false, // Strictly opt-in for user safety
                    modifiedAt: backupDate,
                    isApproximate: measured.truncated,
                    warningNote: "Local device backup · verify iCloud or newer backup first"
                )
            )
        }
        return items
    }

    private static func scanTrashItems(home: URL, excludedPaths: Set<String>) async -> [CleanableItem] {
        let fm = FileManager.default
        let trashURL = home.appendingPathComponent(".Trash", isDirectory: true)
        guard let children = try? fm.contentsOfDirectory(
            at: trashURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: []
        ) else {
            return []
        }

        var items: [CleanableItem] = []
        for child in children {
            if Task.isCancelled { break }
            if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
            if child.lastPathComponent == ".DS_Store" { continue }
            let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            let measured = sizeOfItem(at: child, maxEntries: 20_000, maxDepth: 7)
            guard measured.bytes > 0 else { continue }
            items.append(
                CleanableItem(
                    name: child.lastPathComponent,
                    path: child.path,
                    sizeBytes: measured.bytes,
                    category: .trashBin,
                    isDirectory: rv?.isDirectory ?? false,
                    isSelected: false, // Opt-in: cleaning Trash permanently deletes items!
                    modifiedAt: rv?.contentModificationDate,
                    isApproximate: measured.truncated,
                    warningNote: "Permanently deletes from Trash"
                )
            )
        }
        return items
    }

    private static func scanOldInstallers(home: URL, excludedPaths: Set<String>) async -> [CleanableItem] {
        let fm = FileManager.default
        let downloadsURL = home.appendingPathComponent("Downloads", isDirectory: true)
        let cutoff = Date().addingTimeInterval(-14 * 86400)
        guard let children = try? fm.contentsOfDirectory(
            at: downloadsURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanableItem] = []
        for child in children {
            if Task.isCancelled { break }
            if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
            let ext = child.pathExtension.lowercased()
            guard ext == "dmg" || ext == "pkg" || ext == "mpkg" else { continue }
            let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey])
            let mod = rv?.contentModificationDate ?? Date()
            guard mod < cutoff else { continue }
            let measured = sizeOfItem(at: child, maxEntries: 5, maxDepth: 1)
            guard measured.bytes >= 1_000_000 else { continue }
            items.append(
                CleanableItem(
                    name: child.lastPathComponent,
                    path: child.path,
                    sizeBytes: measured.bytes,
                    category: .oldInstallers,
                    isDirectory: false,
                    isSelected: false,
                    modifiedAt: mod
                )
            )
        }
        return items
    }

    /// Progressive Smart Care scan yielding each category group as soon as it completes.
    public static func streamSmartCare(
        runningBundleIDs: Set<String> = [],
        runningAppNames: Set<String> = [],
        excludedPaths: Set<String> = []
    ) -> AsyncStream<CleanCategoryGroup> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                let home = FileManager.default.homeDirectoryForCurrentUser
                await withTaskGroup(of: [CleanCategoryGroup].self) { group in
                    group.addTask {
                        let (user, browser, quickLook) = await scanLibraryCaches(
                            home: home,
                            runningBundleIDs: runningBundleIDs,
                            runningAppNames: runningAppNames,
                            excludedPaths: excludedPaths
                        )
                        let saved = await scanSavedApplicationStates(
                            home: home,
                            runningBundleIDs: runningBundleIDs,
                            excludedPaths: excludedPaths
                        )
                        return [
                            CleanCategoryGroup(kind: .userCaches, items: user.sorted { $0.sizeBytes > $1.sizeBytes }),
                            CleanCategoryGroup(kind: .browserCaches, items: browser.sorted { $0.sizeBytes > $1.sizeBytes }),
                            CleanCategoryGroup(kind: .mailAndQuickLook, items: (quickLook + saved).sorted { $0.sizeBytes > $1.sizeBytes })
                        ]
                    }
                    group.addTask {
                        let logs = await scanUserLogs(home: home, excludedPaths: excludedPaths)
                        let crashes = await scanCrashReports(
                            in: home.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true),
                            excludedPaths: excludedPaths
                        )
                        return [
                            CleanCategoryGroup(kind: .systemLogs, items: logs.sorted { $0.sizeBytes > $1.sizeBytes }),
                            CleanCategoryGroup(kind: .crashReports, items: crashes.sorted { $0.sizeBytes > $1.sizeBytes })
                        ]
                    }
                    group.addTask {
                        let trash = await scanTrashItems(home: home, excludedPaths: excludedPaths)
                        return [CleanCategoryGroup(kind: .trashBin, items: trash.sorted { $0.sizeBytes > $1.sizeBytes })]
                    }
                    group.addTask {
                        let installers = await scanOldInstallers(home: home, excludedPaths: excludedPaths)
                        let backups = await scanIOSBackups(
                            in: home.appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true),
                            excludedPaths: excludedPaths
                        )
                        return [
                            CleanCategoryGroup(kind: .oldInstallers, items: installers.sorted { $0.sizeBytes > $1.sizeBytes }),
                            CleanCategoryGroup(kind: .iosBackups, items: backups.sorted { $0.sizeBytes > $1.sizeBytes })
                        ]
                    }
                    for await batch in group {
                        if Task.isCancelled { break }
                        for cat in batch {
                            continuation.yield(cat)
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - 2. Developer Junk Scan (Parallel & Configurable)

    public static func scanDeveloperJunk(
        projectRoots: [String]? = nil,
        excludedPaths: Set<String> = []
    ) async -> [CleanCategoryGroup] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let roots = (projectRoots?.isEmpty == false ? projectRoots! : discoverDefaultProjectRoots())

        async let derived = scanXcodeDerived(home: home)
        async let deviceSupport = scanXcodeDeviceSupport(home: home)
        async let simulators = scanSimulators(home: home)
        async let swiftClang = scanSwiftAndClang(home: home)
        async let brew = scanHomebrew(home: home)
        async let node = scanNodeCaches(home: home)
        async let poly = scanPolyglotCaches(home: home)
        async let aiContainers = scanAIAndContainerCaches(home: home)
        async let artifacts = scanProjectArtifacts(roots: roots)

        let groups: [(CleanCategoryKind, [CleanableItem])] = [
            (.xcodeDerivedData, await derived),
            (.xcodeDeviceSupport, await deviceSupport),
            (.simulatorCaches, await simulators),
            (.swiftAndClangCaches, await swiftClang),
            (.homebrewCache, await brew),
            (.nodePackageCaches, await node),
            (.pythonAndJvmCaches, await poly),
            (.aiAndContainerCaches, await aiContainers),
            (.projectBuildArtifacts, await artifacts)
        ]

        return groups.map { kind, items in
            let visible = items
                .filter { !isExcluded($0.path, excludedPaths: excludedPaths) }
                .sorted { $0.sizeBytes > $1.sizeBytes }
            return CleanCategoryGroup(kind: kind, items: visible, isExpanded: false)
        }
    }

    private static func scanChildrenFolder(
        _ url: URL,
        category: CleanCategoryKind,
        minBytes: Int64 = 512_000,
        selected: Bool? = nil,
        warningNote: String? = nil
    ) -> [CleanableItem] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var out: [CleanableItem] = []
        for child in children {
            if Task.isCancelled { break }
            let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            let measured = sizeOfItem(at: child, maxEntries: 30_000, maxDepth: 8)
            guard measured.bytes >= minBytes else { continue }
            out.append(
                CleanableItem(
                    name: child.lastPathComponent,
                    path: child.path,
                    sizeBytes: measured.bytes,
                    category: category,
                    isDirectory: rv?.isDirectory ?? true,
                    isSelected: selected ?? category.defaultSelected,
                    modifiedAt: rv?.contentModificationDate,
                    isApproximate: measured.truncated,
                    warningNote: warningNote
                )
            )
        }
        return out
    }

    private static func singleFolderItem(
        name: String,
        url: URL,
        category: CleanCategoryKind,
        minBytes: Int64 = 1_000_000,
        selected: Bool? = nil,
        warningNote: String? = nil
    ) -> CleanableItem? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return nil }
        let measured = sizeOfItem(at: url, maxEntries: 40_000, maxDepth: 8)
        guard measured.bytes >= minBytes else { return nil }
        let rv = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return CleanableItem(
            name: name,
            path: url.path,
            sizeBytes: measured.bytes,
            category: category,
            isDirectory: true,
            isSelected: selected ?? category.defaultSelected,
            modifiedAt: rv?.contentModificationDate,
            isApproximate: measured.truncated,
            warningNote: warningNote
        )
    }

    private static func scanXcodeDerived(home: URL) async -> [CleanableItem] {
        var items = scanChildrenFolder(
            home.appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true),
            category: .xcodeDerivedData
        )
        if let previews = singleFolderItem(
            name: "Xcode SwiftUI Previews Cache",
            url: home.appendingPathComponent("Library/Developer/Xcode/UserData/Previews", isDirectory: true),
            category: .xcodeDerivedData,
            minBytes: 2_000_000
        ) {
            items.append(previews)
        }
        return items
    }

    private static func scanXcodeDeviceSupport(home: URL) async -> [CleanableItem] {
        var out: [CleanableItem] = []
        let rels = [
            "Library/Developer/Xcode/iOS DeviceSupport",
            "Library/Developer/Xcode/watchOS DeviceSupport",
            "Library/Developer/Xcode/tvOS DeviceSupport",
            "Library/Developer/Xcode/visionOS DeviceSupport",
            "Library/Developer/Xcode/Archives"
        ]
        for rel in rels {
            out += scanChildrenFolder(
                home.appendingPathComponent(rel, isDirectory: true),
                category: .xcodeDeviceSupport,
                minBytes: 5_000_000,
                selected: false
            )
        }
        return out
    }

    private static func scanSimulators(home: URL) async -> [CleanableItem] {
        var out: [CleanableItem] = []
        if let simCache = singleFolderItem(
            name: "CoreSimulator Caches",
            url: home.appendingPathComponent("Library/Developer/CoreSimulator/Caches"),
            category: .simulatorCaches
        ) {
            out.append(simCache)
        }
        if let simLogs = singleFolderItem(
            name: "CoreSimulator Logs",
            url: home.appendingPathComponent("Library/Logs/CoreSimulator"),
            category: .simulatorCaches,
            minBytes: 512_000
        ) {
            out.append(simLogs)
        }
        return out
    }

    private static func scanSwiftAndClang(home: URL) async -> [CleanableItem] {
        var out: [CleanableItem] = []
        if let spm = singleFolderItem(
            name: "SwiftPM Cache",
            url: home.appendingPathComponent("Library/Caches/org.swift.swiftpm"),
            category: .swiftAndClangCaches
        ) {
            out.append(spm)
        }
        if let xc = singleFolderItem(
            name: "Xcode Cache",
            url: home.appendingPathComponent("Library/Caches/com.apple.dt.Xcode"),
            category: .swiftAndClangCaches
        ) {
            out.append(xc)
        }
        let tmpURL = URL(fileURLWithPath: "/tmp", isDirectory: true)
        if let tmpEntries = try? FileManager.default.contentsOfDirectory(at: tmpURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for e in tmpEntries where e.lastPathComponent.contains("module-cache") {
                if let item = singleFolderItem(
                    name: "Temp: \(e.lastPathComponent)",
                    url: e,
                    category: .swiftAndClangCaches,
                    minBytes: 1_000_000
                ) {
                    out.append(item)
                }
            }
        }
        return out
    }

    private static func scanHomebrew(home: URL) async -> [CleanableItem] {
        if let brew = singleFolderItem(
            name: "Homebrew Downloads & Bottles",
            url: home.appendingPathComponent("Library/Caches/Homebrew"),
            category: .homebrewCache
        ) {
            return [brew]
        }
        return []
    }

    private static func scanNodeCaches(home: URL) async -> [CleanableItem] {
        let candidates: [(String, String, Bool, String?)] = [
            ("npm Cache", ".npm/_cacache", true, nil),
            ("Yarn Cache", "Library/Caches/Yarn", true, nil),
            ("pnpm Store", "Library/pnpm/store", false, "Hardlink store · opt-in"),
            ("Bun Install Cache", ".bun/install/cache", true, nil),
            ("CocoaPods Cache", "Library/Caches/CocoaPods", true, nil)
        ]
        var out: [CleanableItem] = []
        for (label, rel, selected, note) in candidates {
            if let item = singleFolderItem(
                name: label,
                url: home.appendingPathComponent(rel),
                category: .nodePackageCaches,
                selected: selected,
                warningNote: note
            ) {
                out.append(item)
            }
        }
        return out
    }

    private static func scanPolyglotCaches(home: URL) async -> [CleanableItem] {
        let candidates: [(String, String, Bool, String?)] = [
            ("Python pip Cache", "Library/Caches/pip", true, nil),
            ("Python uv Cache", "Library/Caches/uv", true, nil),
            ("Gradle Caches", ".gradle/caches", true, nil),
            ("Cargo Registry Cache", ".cargo/registry/cache", true, nil),
            ("Pub / Flutter Cache", ".pub-cache", false, "Dart/Flutter projects link here"),
            ("Go Module Build Cache", "Library/Caches/go-build", true, nil)
        ]
        var out: [CleanableItem] = []
        for (label, rel, selected, note) in candidates {
            if let item = singleFolderItem(
                name: label,
                url: home.appendingPathComponent(rel),
                category: .pythonAndJvmCaches,
                selected: selected,
                warningNote: note
            ) {
                out.append(item)
            }
        }
        return out
    }

    private static func scanAIAndContainerCaches(home: URL) async -> [CleanableItem] {
        let candidates: [(String, String, Int64, String)] = [
            ("HuggingFace Model Cache", ".cache/huggingface", 10_000_000, "Local ML models · opt-in"),
            ("Ollama Local Models", ".ollama/models", 10_000_000, "Local LLM weights · opt-in"),
            ("Docker Desktop Disk Image", "Library/Containers/com.docker.docker/Data/vms", 10_000_000, "Stop Docker before cleaning"),
            ("Podman Machine VM Images", ".local/share/containers/podman/machine", 10_000_000, "Stop Podman machine before cleaning"),
            ("Podman Local Storage", ".local/share/containers/storage", 10_000_000, "Podman container storage · opt-in"),
            ("OrbStack VM Data", "OrbStack", 10_000_000, "Local Linux/Docker VMs · opt-in"),
            ("Minikube ISO & Preload Cache", ".minikube/cache", 5_000_000, "Rebuildable local K8s ISO & image tarballs"),
            ("Minikube VM Disks", ".minikube/machines", 10_000_000, "Stop Minikube before cleaning"),
            ("Helm Chart Cache", "Library/Caches/helm", 2_000_000, "Rebuildable Helm repo & chart cache"),
            ("kubectl Discovery Cache", ".kube/cache", 1_000_000, "Rebuildable kubectl OpenAPI cache"),
            ("kubectl HTTP Cache", ".kube/http-cache", 1_000_000, "Rebuildable kubectl HTTP cache"),
            ("Lima / Colima VM Data", ".lima", 10_000_000, "Stop Colima/Lima VMs before cleaning"),
            ("Rancher Desktop Cache", "Library/Caches/rancher-desktop", 10_000_000, "Rancher Desktop cache · opt-in"),
            ("Android Emulator System Images", "Library/Android/sdk/system-images", 10_000_000, "AVD images · opt-in")
        ]
        var out: [CleanableItem] = []
        for (label, rel, minBytes, note) in candidates {
            if let item = singleFolderItem(
                name: label,
                url: home.appendingPathComponent(rel),
                category: .aiAndContainerCaches,
                minBytes: minBytes,
                selected: false,
                warningNote: note
            ) {
                out.append(item)
            }
        }
        return out
    }

    private static func scanProjectArtifacts(roots: [String]) async -> [CleanableItem] {
        let fm = FileManager.default
        let buildNames = [".build", "target", "node_modules", ".dart_tool", ".next", "dist", "Pods", ".venv", "build"]
        var seenCanonical = Set<String>()
        var out: [CleanableItem] = []

        for rootPath in roots {
            if Task.isCancelled { break }
            let rootURL = URL(fileURLWithPath: rootPath, isDirectory: true)
            guard let repos = try? fm.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for repo in repos {
                if Task.isCancelled { break }
                guard let rv = try? repo.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]),
                      rv.isDirectory == true,
                      rv.isSymbolicLink != true
                else { continue }

                for bName in buildNames {
                    let cand = repo.appendingPathComponent(bName, isDirectory: true)
                    var isDir: ObjCBool = false
                    guard fm.fileExists(atPath: cand.path, isDirectory: &isDir), isDir.boolValue else { continue }
                    let canon = cand.resolvingSymlinksInPath().standardizedFileURL.path
                    guard seenCanonical.insert(canon).inserted else { continue }

                    let measured = sizeOfItem(at: cand, maxEntries: 35_000, maxDepth: 8)
                    if measured.bytes >= 15_000_000 {
                        let candMod = (try? cand.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                        let effectiveMod = max(rv.contentModificationDate ?? .distantPast, candMod ?? .distantPast)
                        out.append(
                            CleanableItem(
                                name: "\(repo.lastPathComponent)/\(bName)",
                                path: cand.path,
                                sizeBytes: measured.bytes,
                                category: .projectBuildArtifacts,
                                isDirectory: true,
                                isSelected: false,
                                modifiedAt: effectiveMod == .distantPast ? nil : effectiveMod,
                                isApproximate: measured.truncated,
                                warningNote: bName == "node_modules" ? "Reinstall with npm/pnpm" : nil
                            )
                        )
                    }
                }
            }
        }
        return out
    }

    // MARK: - 3. Space Lens Directory & Spotlight-Accelerated Large Files Scan (Progressive & Parallel)

    public enum SpaceLensStreamEvent: Sendable {
        case node(SpaceNode)
        case largeFiles([SpaceNode])
    }

    /// Streams Space Lens nodes and Spotlight large files progressively the moment each finishes.
    public static func streamDirectorySpace(
        at rootURL: URL,
        includeHidden: Bool = false
    ) -> AsyncStream<SpaceLensStreamEvent> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                let fm = FileManager.default
                let home = fm.homeDirectoryForCurrentUser.standardizedFileURL
                let normalizedRoot = rootURL.standardizedFileURL
                let options: FileManager.DirectoryEnumerationOptions = includeHidden ? [] : [.skipsHiddenFiles]

                guard var children = try? fm.contentsOfDirectory(
                    at: normalizedRoot,
                    includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
                    options: options
                ) else {
                    continuation.finish()
                    return
                }

                // macOS marks ~/Library with UF_HIDDEN, so include it explicitly when scanning ~
                if !includeHidden && normalizedRoot.path == home.path {
                    let libraryURL = home.appendingPathComponent("Library", isDirectory: true)
                    if fm.fileExists(atPath: libraryURL.path),
                       !children.contains(where: { $0.lastPathComponent == "Library" }) {
                        children.append(libraryURL)
                    }
                }

                // macOS marks /opt, /private, and /usr with UF_HIDDEN on Macintosh HD (/); include them explicitly
                // so full-disk Space Lens maps Homebrew, Docker/Podman, VM/var data, and /usr accurately.
                if !includeHidden && normalizedRoot.path == "/" {
                    for hiddenRootName in ["opt", "private", "usr"] {
                        let extraURL = URL(fileURLWithPath: "/\(hiddenRootName)", isDirectory: true)
                        if fm.fileExists(atPath: extraURL.path),
                           !children.contains(where: { $0.lastPathComponent == hiddenRootName }) {
                            children.append(extraURL)
                        }
                    }
                }

                let excludedRootNames: Set<String> = {
                    if normalizedRoot.path == "/" {
                        return ["Volumes", "dev", "net", "home", ".vol"]
                    }
                    if normalizedRoot.path == "/System" {
                        return ["Volumes"]
                    }
                    return []
                }()

                let filteredChildren: [(Int, URL, Bool, Date?)] = children.enumerated().compactMap { idx, child in
                    let name = child.lastPathComponent
                    if name == ".DS_Store" || name == ".localized" || excludedRootNames.contains(name) { return nil }
                    guard let rv = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]),
                          rv.isSymbolicLink != true
                    else { return nil }
                    return (idx, child, rv.isDirectory == true, rv.contentModificationDate)
                }

                await withTaskGroup(of: SpaceLensStreamEvent?.self) { group in
                    // Spotlight (~20ms) + fallback large files task runs immediately alongside sizing
                    group.addTask {
                        guard !Task.isCancelled else { return nil }
                        let files = findLargeFiles(at: normalizedRoot, includeHidden: includeHidden)
                        return .largeFiles(files)
                    }

                    var nextIdx = 0
                    let maxConcurrency = 6

                    func enqueue(_ item: (Int, URL, Bool, Date?)) {
                        group.addTask {
                            guard !Task.isCancelled else { return nil }
                            let (idx, child, isDir, modDate) = item
                            // High APFS cap (5M entries / 64 levels) so heavy ~/Library, ~/projects,
                            // /Users, and /Applications directories map completely without premature truncation.
                            let measured = sizeOfItem(at: child, maxEntries: 5_000_000, maxDepth: 64)
                            guard measured.bytes > 0 else { return nil }
                            return .node(
                                SpaceNode(
                                    name: child.lastPathComponent,
                                    path: child.path,
                                    sizeBytes: measured.bytes,
                                    isDirectory: isDir,
                                    itemCount: measured.count,
                                    modifiedAt: modDate,
                                    colorIndex: idx % 6,
                                    isApproximate: measured.truncated
                                )
                            )
                        }
                    }

                    while nextIdx < min(maxConcurrency, filteredChildren.count) {
                        enqueue(filteredChildren[nextIdx])
                        nextIdx += 1
                    }

                    for await event in group {
                        if Task.isCancelled { break }
                        if let event {
                            continuation.yield(event)
                            if case .node = event, nextIdx < filteredChildren.count {
                                enqueue(filteredChildren[nextIdx])
                                nextIdx += 1
                            }
                        } else if nextIdx < filteredChildren.count {
                            enqueue(filteredChildren[nextIdx])
                            nextIdx += 1
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public static func scanDirectorySpace(
        at rootURL: URL,
        includeHidden: Bool = false
    ) async -> (nodes: [SpaceNode], largeFiles: [SpaceNode], totalBytes: Int64) {
        var nodes: [SpaceNode] = []
        var largeFiles: [SpaceNode] = []
        for await event in streamDirectorySpace(at: rootURL, includeHidden: includeHidden) {
            switch event {
            case .node(let n): nodes.append(n)
            case .largeFiles(let lf): largeFiles = lf
            }
        }
        nodes.sort { $0.sizeBytes > $1.sizeBytes }
        let total = nodes.reduce(0) { $0 + $1.sizeBytes }
        return (nodes, largeFiles, total)
    }

    /// Fast APFS-accurate large-file finder powered by Darwin `getattrlistbulk(2)` (only allocates Strings for hits >= 50 MB).
    public static func findLargeFiles(at rootURL: URL, includeHidden: Bool, minBytes: Int64 = 50_000_000) -> [SpaceNode] {
        let bulkHits = DarwinFastWalker.findLargeFiles(
            at: rootURL,
            minBytes: minBytes,
            includeHidden: includeHidden,
            maxDepth: 12,
            maxEntries: 500_000,
            limit: 30
        )
        if !bulkHits.isEmpty {
            return bulkHits
        }
        return findLargeFilesPOSIX(at: rootURL, includeHidden: includeHidden, minBytes: minBytes)
    }

    private static func findLargeFilesPOSIX(at rootURL: URL, includeHidden: Bool, minBytes: Int64) -> [SpaceNode] {
        var largeFiles: [SpaceNode] = []
        let rootPath = rootURL.path
        let rootPrefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"

        rootPath.withCString { cPath in
            let mutable = strdup(cPath)
            defer { free(mutable) }
            var paths: [UnsafeMutablePointer<CChar>?] = [mutable, nil]
            guard let fts = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
            defer { fts_close(fts) }

            var visited = 0
            var seenHardlinks = Set<InodeKey>()

            while let entry = fts_read(fts) {
                visited += 1
                if (visited & 255) == 0 && Task.isCancelled { break }
                if visited > 80_000 { break }
                let info = Int32(entry.pointee.fts_info)
                let level = Int(entry.pointee.fts_level)
                if info == FTS_D {
                    if level > 6 {
                        fts_set(fts, entry, FTS_SKIP)
                        continue
                    }
                    if level >= 1, let pPtr = entry.pointee.fts_path {
                        let fullPath = String(cString: pPtr)
                        let name = (fullPath as NSString).lastPathComponent
                        if name == ".git" || name == ".Trash" {
                            fts_set(fts, entry, FTS_SKIP)
                            continue
                        }
                        if !includeHidden && (name.hasPrefix(".") || name == "node_modules" || name == "Library") {
                            fts_set(fts, entry, FTS_SKIP)
                            continue
                        }
                    }
                } else if info == FTS_F, let statPtr = entry.pointee.fts_statp, let pPtr = entry.pointee.fts_path {
                    let st = statPtr.pointee
                    if (st.st_flags & sfDatalessFlag) != 0 { continue }
                    if st.st_nlink > 1 {
                        let key = InodeKey(dev: st.st_dev, ino: st.st_ino)
                        if !seenHardlinks.insert(key).inserted { continue }
                    }
                    let blocks = Int64(st.st_blocks)
                    let bytes = blocks > 0 ? blocks * 512 : 0
                    if bytes >= minBytes {
                        let fullPath = String(cString: pPtr)
                        let fileName = (fullPath as NSString).lastPathComponent
                        let parentPath = (fullPath as NSString).deletingLastPathComponent
                        let relParent: String?
                        if parentPath == rootPath {
                            relParent = nil
                        } else if parentPath.hasPrefix(rootPrefix) {
                            relParent = String(parentPath.dropFirst(rootPrefix.count))
                        } else {
                            relParent = ByteFormat.abbreviateHome(parentPath)
                        }
                        largeFiles.append(
                            SpaceNode(
                                name: fileName,
                                path: fullPath,
                                relativeParent: relParent,
                                sizeBytes: bytes,
                                isDirectory: false,
                                itemCount: 1,
                                colorIndex: largeFiles.count % 6
                            )
                        )
                    }
                }
            }
        }

        largeFiles.sort { $0.sizeBytes > $1.sizeBytes }
        return Array(largeFiles.prefix(30))
    }

    // MARK: - 4. Installed Applications, Orphaned Leftovers & Launch Agents

    public static func scanInstalledApps(runningBundleIDs: Set<String> = []) async -> [InstalledAppItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let appDirs: [(URL, String)] = [
            (URL(fileURLWithPath: "/Applications", isDirectory: true), "/Applications"),
            (home.appendingPathComponent("Applications", isDirectory: true), "~/Applications")
        ]

        // Collect unique canonical .app bundles (eliminates JetBrains Toolbox / symlink duplicates!)
        var seenCanonical = Set<String>()
        var appEntries: [(URL, String)] = []
        for (dir, label) in appDirs {
            guard let entries = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for url in entries where url.pathExtension.lowercased() == "app" {
                let canon = url.resolvingSymlinksInPath().standardizedFileURL.path
                if seenCanonical.insert(canon).inserted {
                    appEntries.append((url, label))
                }
            }
        }

        // Pre-list Group Containers and LaunchAgents once instead of per-app
        let groupContainersDir = home.appendingPathComponent("Library/Group Containers", isDirectory: true)
        let groupContainerEntries = (try? fm.contentsOfDirectory(at: groupContainersDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        let launchAgentsDir = home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        let launchAgentEntries = (try? fm.contentsOfDirectory(at: launchAgentsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []

        let apps = await withTaskGroup(of: InstalledAppItem?.self) { group in
            var results: [InstalledAppItem] = []
            var nextIdx = 0
            let maxConcurrency = 6

            func enqueue(_ entry: (URL, String)) {
                group.addTask {
                    guard !Task.isCancelled else { return nil }
                    return inspectAppBundle(
                        url: entry.0,
                        parentLocation: entry.1,
                        home: home,
                        groupContainerEntries: groupContainerEntries,
                        launchAgentEntries: launchAgentEntries,
                        runningBundleIDs: runningBundleIDs
                    )
                }
            }

            while nextIdx < min(maxConcurrency, appEntries.count) {
                enqueue(appEntries[nextIdx])
                nextIdx += 1
            }

            for await item in group {
                if let item {
                    results.append(item)
                }
                if !Task.isCancelled && nextIdx < appEntries.count {
                    enqueue(appEntries[nextIdx])
                    nextIdx += 1
                }
            }
            return results
        }

        return apps.sorted { $0.totalBytes > $1.totalBytes }
    }

    private static func inspectAppBundle(
        url: URL,
        parentLocation: String,
        home: URL,
        groupContainerEntries: [URL],
        launchAgentEntries: [URL],
        runningBundleIDs: Set<String>
    ) -> InstalledAppItem {
        let fm = FileManager.default
        let bundle = Bundle(url: url)
        let info = bundle?.infoDictionary
        let displayName = (info?["CFBundleDisplayName"] as? String)
            ?? (info?["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let bundleID = bundle?.bundleIdentifier ?? ""
        let rawVersion = (info?["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let version = rawVersion.isEmpty ? "" : rawVersion
        let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate

        let bundleSize = spotlightSize(at: url) ?? sizeOfItem(at: url, maxEntries: 15_000, maxDepth: 7).bytes

        let supportDir = home.appendingPathComponent("Library/Application Support", isDirectory: true)
        let cachesDir = home.appendingPathComponent("Library/Caches", isDirectory: true)
        let containersDir = home.appendingPathComponent("Library/Containers", isDirectory: true)
        let httpDir = home.appendingPathComponent("Library/HTTPStorages", isDirectory: true)
        let webKitDir = home.appendingPathComponent("Library/WebKit", isDirectory: true)
        let prefsDir = home.appendingPathComponent("Library/Preferences", isDirectory: true)
        let stateDir = home.appendingPathComponent("Library/Saved Application State", isDirectory: true)
        let logsDir = home.appendingPathComponent("Library/Logs", isDirectory: true)

        var candidates: [(String, URL)] = []
        if !displayName.isEmpty {
            candidates.append(("Application Support", supportDir.appendingPathComponent(displayName)))
            candidates.append(("Cache", cachesDir.appendingPathComponent(displayName)))
            candidates.append(("Logs", logsDir.appendingPathComponent(displayName)))
        }
        if !bundleID.isEmpty {
            candidates.append(("Application Support (ID)", supportDir.appendingPathComponent(bundleID)))
            candidates.append(("Cache", cachesDir.appendingPathComponent(bundleID)))
            candidates.append(("Container", containersDir.appendingPathComponent(bundleID)))
            candidates.append(("HTTP Storage", httpDir.appendingPathComponent(bundleID)))
            candidates.append(("WebKit Data", webKitDir.appendingPathComponent(bundleID)))
            candidates.append(("Preferences", prefsDir.appendingPathComponent("\(bundleID).plist")))
            candidates.append(("Saved State", stateDir.appendingPathComponent("\(bundleID).savedState")))
            candidates.append(("Logs", logsDir.appendingPathComponent(bundleID)))

            // Exact Group Container match (e.g. TEAMID.com.vendor.app or group.com.vendor.app)
            for gc in groupContainerEntries {
                let gcName = gc.lastPathComponent
                if gcName == bundleID || gcName.hasSuffix(".\(bundleID)") {
                    candidates.append(("Group Container", gc))
                }
            }
            // Matching user Launch Agents
            for la in launchAgentEntries {
                let laName = la.deletingPathExtension().lastPathComponent
                if laName == bundleID || laName.hasPrefix("\(bundleID).") {
                    candidates.append(("Launch Agent", la))
                }
            }
        }

        let protectedParentPaths: Set<String> = [
            supportDir.path, cachesDir.path, containersDir.path, httpDir.path,
            webKitDir.path, prefsDir.path, stateDir.path, logsDir.path
        ]
        var seenPaths = Set<String>()
        var artifacts: [AppSupportArtifact] = []
        for (label, candURL) in candidates {
            let p = candURL.standardizedFileURL.path
            guard !protectedParentPaths.contains(p),
                  !candURL.lastPathComponent.isEmpty,
                  !candURL.lastPathComponent.hasPrefix("."),
                  seenPaths.insert(p).inserted,
                  fm.fileExists(atPath: p)
            else { continue }
            let sz = sizeOfItem(at: candURL, maxEntries: 15_000, maxDepth: 6).bytes
            artifacts.append(AppSupportArtifact(label: label, path: p, sizeBytes: sz))
        }
        artifacts.sort { $0.sizeBytes > $1.sizeBytes }

        let canonicalPath = url.resolvingSymlinksInPath().standardizedFileURL.path
        let isSystemProtected = canonicalPath.hasPrefix("/System/") || !fm.isDeletableFile(atPath: url.path)

        return InstalledAppItem(
            id: canonicalPath,
            name: displayName,
            bundleID: bundleID,
            version: version,
            path: url.path,
            parentLocation: parentLocation,
            bundleSizeBytes: bundleSize,
            supportArtifacts: artifacts,
            lastModified: mod,
            isSystemProtected: isSystemProtected,
            isAppleBundle: bundleID.hasPrefix("com.apple."),
            isRunning: !bundleID.isEmpty && runningBundleIDs.contains(bundleID.lowercased())
        )
    }

    /// Inspects a single arbitrary `.app` bundle (used when dragging & dropping an app onto Luster).
    public static func inspectSingleApp(at url: URL, runningBundleIDs: Set<String> = []) -> InstalledAppItem? {
        guard url.pathExtension.lowercased() == "app",
              FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let groupContainerEntries = (try? fm.contentsOfDirectory(
            at: home.appendingPathComponent("Library/Group Containers", isDirectory: true),
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        let launchAgentEntries = (try? fm.contentsOfDirectory(
            at: home.appendingPathComponent("Library/LaunchAgents", isDirectory: true),
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        let parent = ByteFormat.abbreviateHome(url.deletingLastPathComponent().path)
        return inspectAppBundle(
            url: url,
            parentLocation: parent,
            home: home,
            groupContainerEntries: groupContainerEntries,
            launchAgentEntries: launchAgentEntries,
            runningBundleIDs: runningBundleIDs
        )
    }

    /// Detects orphaned third-party `~/Library` data folders whose parent app is no longer installed.
    public static func scanOrphanedLeftovers(
        installedApps: [InstalledAppItem],
        excludedPaths: Set<String> = []
    ) async -> [OrphanedLeftoverItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        var installedIDs = Set<String>(installedApps.map { $0.bundleID.lowercased() }.filter { !$0.isEmpty })
        // Also collect bundle IDs from /System/Applications and /Applications/Utilities
        let systemDirs = [
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/Applications/Utilities", isDirectory: true)
        ]
        for sDir in systemDirs {
            if let entries = try? fm.contentsOfDirectory(at: sDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for u in entries where u.pathExtension.lowercased() == "app" {
                    if let bid = Bundle(url: u)?.bundleIdentifier?.lowercased() {
                        installedIDs.insert(bid)
                    }
                }
            }
        }
        installedIDs.insert("com.atelierastra.luster")

        let vendorPrefixes: Set<String> = Set(
            installedIDs.compactMap { bid -> String? in
                let parts = bid.split(separator: ".")
                guard parts.count >= 2 else { return nil }
                return "\(parts[0]).\(parts[1])"
            }
        )

        let locations: [(String, URL)] = [
            ("Application Support", home.appendingPathComponent("Library/Application Support", isDirectory: true)),
            ("Caches", home.appendingPathComponent("Library/Caches", isDirectory: true)),
            ("Containers", home.appendingPathComponent("Library/Containers", isDirectory: true)),
            ("Saved State", home.appendingPathComponent("Library/Saved Application State", isDirectory: true))
        ]

        let rdnsPrefixes = ["com.", "org.", "io.", "net.", "app.", "co.", "me.", "dev."]
        var leftovers: [OrphanedLeftoverItem] = []

        for (kind, dir) in locations {
            if Task.isCancelled { break }
            guard let children = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for child in children {
                if Task.isCancelled { break }
                if isExcluded(child.path, excludedPaths: excludedPaths) { continue }
                var raw = child.lastPathComponent
                if raw.hasSuffix(".savedState") {
                    raw = String(raw.dropLast(".savedState".count))
                }
                let lower = raw.lowercased()
                guard rdnsPrefixes.contains(where: { lower.hasPrefix($0) }),
                      !lower.hasPrefix("com.apple."),
                      !lower.hasPrefix("org.swift."),
                      !isProtectedCache(raw)
                else { continue }

                // Skip if exact match OR helper/sub-bundle of any installed app or vendor suite
                if installedIDs.contains(lower) { continue }
                if installedIDs.contains(where: { lower.hasPrefix($0 + ".") || $0.hasPrefix(lower + ".") }) { continue }
                let parts = lower.split(separator: ".")
                if parts.count >= 2 && vendorPrefixes.contains("\(parts[0]).\(parts[1])") { continue }

                let measured = sizeOfItem(at: child, maxEntries: 10_000, maxDepth: 6)
                guard measured.bytes >= 256_000 else { continue }
                let mod = (try? child.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                leftovers.append(
                    OrphanedLeftoverItem(
                        id: child.path,
                        bundleID: raw,
                        kind: kind,
                        path: child.path,
                        sizeBytes: measured.bytes,
                        modifiedAt: mod
                    )
                )
            }
        }

        return leftovers.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    public static func scanLaunchAgents() -> [LaunchAgentItem] {
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }

        let disabledOverrides = readLaunchctlDisabledOverrides()
        let loadedLabels = readLaunchctlLoadedLabels()

        var items: [LaunchAgentItem] = []
        for url in entries where url.pathExtension == "plist" {
            let dict = NSDictionary(contentsOf: url) as? [String: Any]
            let label = (dict?["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
            let prog: String
            if let p = dict?["Program"] as? String {
                prog = p
            } else if let args = dict?["ProgramArguments"] as? [String], let first = args.first {
                prog = first
            } else {
                prog = url.lastPathComponent
            }
            let runAtLoad = (dict?["RunAtLoad"] as? Bool) ?? false
            let plistDisabled = (dict?["Disabled"] as? Bool) ?? false
            let isDisabled = disabledOverrides[label] ?? plistDisabled
            let isLoaded = loadedLabels.contains(label)
            items.append(
                LaunchAgentItem(
                    id: url.path,
                    label: label,
                    path: url.path,
                    program: prog,
                    runAtLoad: runAtLoad,
                    isDisabled: isDisabled,
                    isLoaded: isLoaded
                )
            )
        }
        return items.sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    /// Enables or disables a user Launch Agent via `launchctl` without deleting its plist.
    public static func setLaunchAgentEnabled(_ agent: LaunchAgentItem, enabled: Bool) -> (success: Bool, message: String) {
        let domain = "gui/\(getuid())"
        let serviceTarget = "\(domain)/\(agent.label)"

        let toggle = runLaunchctl([enabled ? "enable" : "disable", serviceTarget])
        if enabled {
            _ = runLaunchctl(["bootstrap", domain, agent.path])
        } else {
            _ = runLaunchctl(["bootout", domain, agent.path])
        }

        if toggle.status == 0 {
            return (true, enabled ? "Enabled \(agent.label)" : "Disabled & unloaded \(agent.label)")
        }
        return (false, toggle.stderr.isEmpty ? "launchctl exited with status \(toggle.status)" : toggle.stderr)
    }

    /// Safely unloads a Launch Agent via `launchctl bootout` before moving its plist to Trash.
    public static func unloadAndTrashLaunchAgent(_ agent: LaunchAgentItem) -> (success: Bool, error: String?) {
        let domain = "gui/\(getuid())"
        _ = runLaunchctl(["bootout", domain, agent.path])
        let res = trashPaths([agent.path])
        if res.cleanedCount > 0 {
            return (true, nil)
        }
        return (false, res.errors.first ?? "Could not move launch agent plist to Trash.")
    }

    private static func readLaunchctlDisabledOverrides() -> [String: Bool] {
        let out = runLaunchctl(["print-disabled", "gui/\(getuid())"]).stdout
        var map: [String: Bool] = [:]
        for line in out.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), let range = trimmed.range(of: "\" => ") else { continue }
            let label = String(trimmed[trimmed.index(after: trimmed.startIndex)..<range.lowerBound])
            let val = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if val.hasPrefix("true") || val.hasPrefix("disabled") {
                map[label] = true
            } else if val.hasPrefix("false") || val.hasPrefix("enabled") {
                map[label] = false
            }
        }
        return map
    }

    private static func readLaunchctlLoadedLabels() -> Set<String> {
        let out = runLaunchctl(["list"]).stdout
        var labels = Set<String>()
        for line in out.split(separator: "\n").dropFirst() {
            let parts = line.split(separator: "\t")
            if let last = parts.last {
                labels.insert(String(last))
            }
        }
        return labels
    }

    private static func runLaunchctl(_ args: [String]) -> (status: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        do {
            try proc.run()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            return (
                proc.terminationStatus,
                String(data: outData, encoding: .utf8) ?? "",
                String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            )
        } catch {
            return (-1, "", error.localizedDescription)
        }
    }

    // MARK: - Trash Summary & Empty Trash

    public static func readTrashSummary() -> (bytes: Int64, count: Int) {
        let fm = FileManager.default
        let trashURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        guard let children = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil, options: []) else {
            return (0, 0)
        }
        var total: Int64 = 0
        var count = 0
        for child in children {
            if child.lastPathComponent == ".DS_Store" { continue }
            total += sizeOfItem(at: child, maxEntries: 20_000, maxDepth: 7).bytes
            count += 1
        }
        return (total, count)
    }

    public static func emptyTrash() -> (reclaimedBytes: Int64, count: Int, errors: [String]) {
        let fm = FileManager.default
        let trashURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        guard let children = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil, options: []) else {
            return (0, 0, [])
        }
        var reclaimed: Int64 = 0
        var count = 0
        var errors: [String] = []

        for child in children {
            if child.lastPathComponent == ".DS_Store" { continue }
            let sz = sizeOfItem(at: child, maxEntries: 20_000, maxDepth: 7).bytes
            do {
                try fm.removeItem(at: child)
                reclaimed += sz
                count += 1
            } catch {
                errors.append("\(child.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return (reclaimed, count, errors)
    }

    // MARK: - Safe Cleaning Engine

    public static func cleanItems(_ items: [CleanableItem], moveToTrashOnly: Bool) -> CleanExecutionResult {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        let protectedRoots: Set<String> = [
            "/",
            home,
            home + "/Library",
            home + "/Library/Caches",
            home + "/Library/Logs",
            home + "/Library/Logs/DiagnosticReports",
            home + "/Library/Saved Application State",
            home + "/Library/Application Support",
            home + "/Library/Application Support/MobileSync",
            home + "/Library/Application Support/MobileSync/Backup",
            home + "/.Trash",
            home + "/Downloads"
        ]

        var cleanedPaths = Set<String>()
        var trashedEntries: [TrashedEntry] = []
        var permanentBytes: Int64 = 0
        var movedToTrashBytes: Int64 = 0
        var count = 0
        var errors: [String] = []

        for item in items {
            let url = URL(fileURLWithPath: item.path).standardizedFileURL
            if protectedRoots.contains(url.path) {
                errors.append("\(item.name): Refused to remove protected system root directory")
                continue
            }
            guard fm.fileExists(atPath: url.path) else { continue }
            do {
                if item.category == .trashBin || !moveToTrashOnly {
                    try fm.removeItem(at: url)
                    permanentBytes += item.sizeBytes
                } else {
                    var resulting: NSURL?
                    try fm.trashItem(at: url, resultingItemURL: &resulting)
                    movedToTrashBytes += item.sizeBytes
                    if let destPath = resulting?.path {
                        trashedEntries.append(
                            TrashedEntry(originalPath: url.path, trashedPath: destPath, sizeBytes: item.sizeBytes)
                        )
                    }
                }
                cleanedPaths.insert(item.path)
                count += 1
            } catch {
                errors.append("\(item.name): \(error.localizedDescription)")
            }
        }
        return CleanExecutionResult(
            cleanedPaths: cleanedPaths,
            trashedEntries: trashedEntries,
            permanentBytes: permanentBytes,
            movedToTrashBytes: movedToTrashBytes,
            cleanedCount: count,
            errors: errors
        )
    }

    /// Returns true for critical macOS and user root directories that Space Lens and deletion APIs must never trash.
    public static func isProtectedRootPath(_ rawPath: String) -> Bool {
        let path = URL(fileURLWithPath: rawPath).standardizedFileURL.path
        if path == "/" || path == "/System" || path.hasPrefix("/System/") {
            return true
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let protectedRoots: Set<String> = [
            "/Applications",
            "/Library",
            "/Users",
            "/opt",
            "/private",
            "/private/var",
            "/private/etc",
            "/usr",
            "/bin",
            "/sbin",
            "/Volumes",
            "/dev",
            home,
            home + "/Library",
            home + "/Library/Caches",
            home + "/Library/Logs",
            home + "/Library/Logs/DiagnosticReports",
            home + "/Library/Saved Application State",
            home + "/Library/Application Support",
            home + "/Library/Application Support/MobileSync",
            home + "/Library/Application Support/MobileSync/Backup",
            home + "/.Trash",
            home + "/Downloads",
            home + "/Desktop",
            home + "/Documents"
        ]
        return protectedRoots.contains(path)
    }

    public static func trashPaths(_ paths: [(path: String, sizeBytes: Int64)]) -> TrashPathsResult {
        let fm = FileManager.default
        var trashedPaths = Set<String>()
        var trashedEntries: [TrashedEntry] = []
        var trashedBytes: Int64 = 0
        var count = 0
        var errors: [String] = []

        for entry in paths {
            let url = URL(fileURLWithPath: entry.path).standardizedFileURL
            if isProtectedRootPath(url.path) {
                errors.append("\(url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent): Refused to remove protected system root directory")
                continue
            }
            guard fm.fileExists(atPath: url.path) else { continue }
            do {
                var resulting: NSURL?
                try fm.trashItem(at: url, resultingItemURL: &resulting)
                trashedPaths.insert(entry.path)
                if let destPath = resulting?.path {
                    trashedEntries.append(
                        TrashedEntry(originalPath: url.path, trashedPath: destPath, sizeBytes: entry.sizeBytes)
                    )
                }
                trashedBytes += entry.sizeBytes
                count += 1
            } catch {
                errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return TrashPathsResult(
            trashedPaths: trashedPaths,
            trashedEntries: trashedEntries,
            trashedBytes: trashedBytes,
            cleanedCount: count,
            errors: errors
        )
    }

    public static func trashPaths(_ paths: [String]) -> TrashPathsResult {
        trashPaths(paths.map { ($0, 0) })
    }

    /// Restores previously trashed files/folders back to their original locations (Undo support).
    public static func restoreTrashedEntries(_ entries: [TrashedEntry]) -> (restoredCount: Int, errors: [String]) {
        let fm = FileManager.default
        var restored = 0
        var errors: [String] = []

        for entry in entries {
            let src = URL(fileURLWithPath: entry.trashedPath)
            guard fm.fileExists(atPath: src.path) else {
                errors.append("\((entry.originalPath as NSString).lastPathComponent): No longer in Trash")
                continue
            }
            var dest = URL(fileURLWithPath: entry.originalPath)
            let parent = dest.deletingLastPathComponent()
            if !fm.fileExists(atPath: parent.path) {
                try? fm.createDirectory(at: parent, withIntermediateDirectories: true)
            }
            if fm.fileExists(atPath: dest.path) {
                let ext = dest.pathExtension
                let stem = dest.deletingPathExtension().lastPathComponent
                let altName = ext.isEmpty ? "\(stem) (Restored)" : "\(stem) (Restored).\(ext)"
                dest = parent.appendingPathComponent(altName)
            }
            do {
                try fm.moveItem(at: src, to: dest)
                restored += 1
            } catch {
                errors.append("\(dest.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return (restored, errors)
    }

    // MARK: - Helpers

    public static func isExcluded(_ path: String, excludedPaths: Set<String>) -> Bool {
        guard !excludedPaths.isEmpty else { return false }
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        if excludedPaths.contains(normalized) { return true }
        return excludedPaths.contains(where: { normalized.hasPrefix($0 + "/") })
    }

    public static func isProtectedCache(_ name: String) -> Bool {
        protectedCachePrefixes.contains(where: { name.hasPrefix($0) })
    }

    public static func isCacheForRunningApp(
        cacheFolderName: String,
        runningBundleIDs: Set<String>,
        runningAppNames: Set<String>
    ) -> Bool {
        let lower = cacheFolderName.lowercased()
        if runningBundleIDs.contains(lower) { return true }
        if runningBundleIDs.contains(where: { lower.hasPrefix($0 + ".") }) { return true }
        if lower.count >= 4 && runningAppNames.contains(lower) { return true }
        return false
    }

    public static func friendlyCacheName(_ raw: String) -> String {
        // Prefer real installed app name via Launch Services when raw looks like a bundle ID
        if raw.contains("."),
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: raw) {
            let appName = appURL.deletingPathExtension().lastPathComponent
            if !appName.isEmpty {
                return appName
            }
        }
        // Handle helper/ShipIt bundle IDs like com.vendor.app.ShipIt
        if raw.hasPrefix("com.") || raw.hasPrefix("org.") || raw.hasPrefix("io.") || raw.hasPrefix("net.") {
            let parts = raw.split(separator: ".")
            if parts.count >= 3 {
                let cleaned = parts.dropFirst(1).filter { part in
                    // Drop long random hashes like 230313mzl4w4u92
                    !(part.count >= 12 && part.contains(where: \.isNumber) && part.contains(where: \.isLetter))
                }
                if !cleaned.isEmpty {
                    return cleaned.map { $0.capitalized }.joined(separator: " ")
                }
            }
        }
        return raw
    }
}
