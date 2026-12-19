import Foundation
import Observation
import ServiceManagement

@Observable
@MainActor
public final class PreferencesStore {
    public var surfaceMode: LusterSurfaceMode = .system {
        didSet { persist() }
    }
    public var themeID: LusterThemeID = .atelierAstra {
        didSet { persist() }
    }
    public var isTranslucentGlass: Bool = true {
        didSet { persist() }
    }
    public var translucencyLevel: Double = 1.0 {
        didSet {
            let clamped = min(1.0, max(0.0, translucencyLevel))
            if clamped != translucencyLevel {
                translucencyLevel = clamped
                return
            }
            persist()
        }
    }
    public var subtleMotionEnabled: Bool = true {
        didSet { persist() }
    }
    public var hasCompletedOnboarding: Bool = false {
        didSet { persist() }
    }
    public var soundEnabled: Bool = true {
        didSet { persist() }
    }
    public var moveToTrashOnly: Bool = true {
        didSet { persist() }
    }
    public var showHiddenInSpaceLens: Bool = true {
        didSet { persist() }
    }
    public var menuBarMode: MenuBarDisplayMode = .freeDisk {
        didSet { persist() }
    }
    public var smartCareAutoRefresh: SmartCareAutoRefreshMode = .onFocus {
        didSet { persist() }
    }
    public var healthAlertsEnabled: Bool = false {
        didSet { persist() }
    }
    public var lowDiskAlertThresholdGB: Int = 15 {
        didSet { persist() }
    }
    public var projectRoots: [String] = [] {
        didSet { persist() }
    }
    public var excludedPaths: [String] = [] {
        didSet { persist() }
    }

    public var totalReclaimedAllTime: Int64 = 0
    public var totalTrashedAllTime: Int64 = 0
    public var cleanupHistory: [CleanupRecord] = []
    public var launchAtLogin: Bool = false

    private let prefsURL: URL
    private let persistenceEnabled: Bool
    private var isLoading = false

    public var excludedPathSet: Set<String> {
        Set(excludedPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path })
    }

    public init(prefsURL: URL? = nil, persistenceEnabled: Bool = true) {
        if let prefsURL {
            self.prefsURL = prefsURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let folder = appSupport.appendingPathComponent("Luster", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.prefsURL = folder.appendingPathComponent("preferences.json")
        }
        let isAutomatedCapture = CommandLine.arguments.contains("--export-screenshots")
            || CommandLine.arguments.contains("--record-promo")
        self.persistenceEnabled = persistenceEnabled && !isAutomatedCapture

        load()
        if isAutomatedCapture {
            isLoading = true
            hasCompletedOnboarding = true
            isLoading = false
        }
        if projectRoots.isEmpty {
            isLoading = true
            projectRoots = SystemScanner.discoverDefaultProjectRoots()
            isLoading = false
        }
        refreshLaunchAtLoginStatus()
    }

    public func toggleSurfaceMode(currentlyDark: Bool = true) {
        switch surfaceMode {
        case .blackboard: surfaceMode = .paper
        case .paper: surfaceMode = .blackboard
        case .system: surfaceMode = currentlyDark ? .paper : .blackboard
        }
    }

    public func refreshLaunchAtLoginStatus() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Registers or unregisters Luster with macOS Login Items via `SMAppService`.
    @discardableResult
    public func setLaunchAtLogin(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginStatus()
            return nil
        } catch {
            refreshLaunchAtLoginStatus()
            return "Launch at Login requires Luster.app in /Applications (\(error.localizedDescription))."
        }
    }

    public func addProjectRoot(_ path: String) {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard !projectRoots.contains(normalized) else { return }
        projectRoots.append(normalized)
    }

    public func removeProjectRoot(_ path: String) {
        projectRoots.removeAll { $0 == path }
    }

    public func resetDefaultProjectRoots() {
        projectRoots = SystemScanner.discoverDefaultProjectRoots()
    }

    public func addExclusion(_ path: String) {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard !excludedPaths.contains(normalized) else { return }
        excludedPaths.append(normalized)
    }

    public func removeExclusion(_ path: String) {
        excludedPaths.removeAll { $0 == path }
    }

    /// Records cleanup accurately without double-counting Trash moves as permanently reclaimed space.
    public func recordCleanup(permanentBytes: Int64, trashedBytes: Int64, count: Int, summary: String) {
        guard count > 0 else { return }
        if permanentBytes > 0 {
            totalReclaimedAllTime += permanentBytes
            cleanupHistory.insert(
                CleanupRecord(
                    reclaimedBytes: permanentBytes,
                    itemsCleaned: count,
                    summary: summary,
                    wasPermanent: true
                ),
                at: 0
            )
        }
        if trashedBytes > 0 {
            totalTrashedAllTime += trashedBytes
            cleanupHistory.insert(
                CleanupRecord(
                    reclaimedBytes: trashedBytes,
                    itemsCleaned: count,
                    summary: "\(summary) (Trash)",
                    wasPermanent: false
                ),
                at: 0
            )
        }
        if cleanupHistory.count > 40 {
            cleanupHistory = Array(cleanupHistory.prefix(40))
        }
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: prefsURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let prefs = try? decoder.decode(LusterPreferences.self, from: data) else { return }
        isLoading = true
        defer { isLoading = false }
        surfaceMode = prefs.surfaceMode
        themeID = prefs.themeID
        isTranslucentGlass = prefs.isTranslucentGlass
        translucencyLevel = min(1.0, max(0.0, prefs.translucencyLevel))
        subtleMotionEnabled = prefs.subtleMotionEnabled
        hasCompletedOnboarding = prefs.hasCompletedOnboarding
        soundEnabled = prefs.soundEnabled
        moveToTrashOnly = prefs.moveToTrashOnly
        showHiddenInSpaceLens = prefs.showHiddenInSpaceLens
        menuBarMode = prefs.menuBarMode
        smartCareAutoRefresh = prefs.smartCareAutoRefresh
        healthAlertsEnabled = prefs.healthAlertsEnabled
        lowDiskAlertThresholdGB = prefs.lowDiskAlertThresholdGB
        projectRoots = prefs.projectRoots
        excludedPaths = prefs.excludedPaths
        totalReclaimedAllTime = prefs.totalReclaimedAllTime
        totalTrashedAllTime = prefs.totalTrashedAllTime
        cleanupHistory = prefs.history
    }

    public func persist() {
        guard persistenceEnabled, !isLoading else { return }
        var prefs = LusterPreferences()
        prefs.surfaceMode = surfaceMode
        prefs.themeID = themeID
        prefs.isTranslucentGlass = isTranslucentGlass
        prefs.translucencyLevel = translucencyLevel
        prefs.subtleMotionEnabled = subtleMotionEnabled
        prefs.hasCompletedOnboarding = hasCompletedOnboarding
        prefs.soundEnabled = soundEnabled
        prefs.moveToTrashOnly = moveToTrashOnly
        prefs.showHiddenInSpaceLens = showHiddenInSpaceLens
        prefs.menuBarMode = menuBarMode
        prefs.smartCareAutoRefresh = smartCareAutoRefresh
        prefs.healthAlertsEnabled = healthAlertsEnabled
        prefs.lowDiskAlertThresholdGB = lowDiskAlertThresholdGB
        prefs.projectRoots = projectRoots
        prefs.excludedPaths = excludedPaths
        prefs.totalReclaimedAllTime = totalReclaimedAllTime
        prefs.totalTrashedAllTime = totalTrashedAllTime
        prefs.history = Array(cleanupHistory.prefix(40))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(prefs) {
            try? data.write(to: prefsURL, options: .atomic)
        }
    }
}
