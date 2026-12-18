import AppKit
import Foundation
import Observation

@Observable
@MainActor
public final class TelemetryStore {
    public var storage: StorageOverview = .empty
    public var memory: MemorySnapshot = .empty
    public var cpu: CPUSnapshot = .empty
    public var hasCPUReading: Bool = false
    public var cpuHistory: [Double] = []
    public var network: NetworkSnapshot = .empty
    public var networkHistory: [Double] = []
    public var diskIO: DiskIOSnapshot = .empty
    public var diskIOHistory: [Double] = []
    public var battery: BatterySnapshot = .desktop
    public var systemInfo: SystemInfoSummary
    public var topProcesses: [ProcessSnapshot] = []
    public var listeningPorts: [ListeningPortSnapshot] = []
    public var processSortMode: ProcessSortMode = .cpu
    public var monitorLedgerTab: MonitorLedgerTab = .cpu
    public var thermal: ThermalSeverity = .nominal
    public var runningMaintenanceTask: MaintenanceTaskKind?
    public var completedMaintenanceTasks: [MaintenanceTaskKind: Date] = [:]

    public var apfsSnapshots: [APFSSnapshotItem] = []
    public var isLoadingSnapshots: Bool = false
    public var isThinningSnapshots: Bool = false
    public var showSnapshotsSheet: Bool = false

    public var isMainWindowVisible: Bool = true
    public var isMonitorTabActive: Bool = false
    public var trackNetworkInMenuBar: Bool = false

    @ObservationIgnored
    public var onTelemetryTick: (@MainActor () -> Void)?

    private let provider: SystemTelemetry
    private var loopTask: Task<Void, Never>?

    public func menuBarLabel(for mode: MenuBarDisplayMode) -> String {
        switch mode {
        case .freeDisk:
            return ByteFormat.compactGB(storage.availableBytes)
        case .cpu:
            return hasCPUReading ? "\(Int(cpu.totalPercent.rounded()))%" : "—"
        case .memory:
            return "\(Int((memory.usedFraction * 100).rounded()))%"
        case .diskAndCPU:
            let cpuTxt = hasCPUReading ? "\(Int(cpu.totalPercent.rounded()))%" : "—"
            return "\(ByteFormat.compactGB(storage.availableBytes)) · \(cpuTxt)"
        case .network:
            return "↓ \(ByteFormat.rate(network.downloadBytesPerSec))"
        case .iconOnly:
            return ""
        }
    }

    public init(provider: SystemTelemetry = SystemTelemetry()) {
        self.provider = provider
        self.systemInfo = provider.readSystemInfo()
        self.storage = provider.readStorageOverview()
        self.memory = provider.readMemorySnapshot()
        self.battery = provider.readBatterySnapshot()
        self.thermal = provider.readThermalSeverity()
        provider.primeBaselines()
    }

    public func startPolling() {
        loopTask?.cancel()
        loopTask = Task { [weak self] in
            var tick = 0
            try? await Task.sleep(for: .milliseconds(350))
            while !Task.isCancelled {
                guard let self else { break }
                let tel = self.provider
                let monitorActive = self.isMainWindowVisible && self.isMonitorTabActive
                let fetchProcs = monitorActive && (tick % 2 == 0)
                let fetchPorts = fetchProcs || (self.isMainWindowVisible && tick % 5 == 0)
                let fetchIO = monitorActive || self.trackNetworkInMenuBar
                let sortMode = self.processSortMode

                let snap = await Task.detached(priority: .utility) {
                    (
                        tel.readStorageOverview(),
                        tel.readMemorySnapshot(),
                        tel.readCPUSnapshot(),
                        tel.readBatterySnapshot(),
                        tel.readSystemInfo(),
                        tel.readThermalSeverity(),
                        fetchProcs ? tel.readTopProcesses(limit: 14, sortBy: sortMode) : nil,
                        fetchPorts ? tel.readListeningPorts() : nil,
                        fetchIO ? tel.readNetworkSnapshot() : nil,
                        monitorActive ? tel.readDiskIOSnapshot() : nil
                    )
                }.value

                guard !Task.isCancelled else { break }
                self.storage = snap.0
                self.memory = snap.1
                if let cpuSnap = snap.2 {
                    self.cpu = cpuSnap
                    self.hasCPUReading = true
                    self.cpuHistory.append(cpuSnap.totalPercent)
                    if self.cpuHistory.count > 36 {
                        self.cpuHistory.removeFirst(self.cpuHistory.count - 36)
                    }
                }
                self.battery = snap.3
                self.systemInfo = snap.4
                self.thermal = snap.5
                if let procs = snap.6 {
                    self.topProcesses = procs
                }
                if let ports = snap.7 {
                    self.listeningPorts = ports
                }
                if let netSnap = snap.8 {
                    self.network = netSnap
                    self.networkHistory.append(netSnap.totalBytesPerSec)
                    if self.networkHistory.count > 24 {
                        self.networkHistory.removeFirst(self.networkHistory.count - 24)
                    }
                }
                if let diskSnap = snap.9 {
                    self.diskIO = diskSnap
                    self.diskIOHistory.append(diskSnap.totalBytesPerSec)
                    if self.diskIOHistory.count > 24 {
                        self.diskIOHistory.removeFirst(self.diskIOHistory.count - 24)
                    }
                }

                if tick % 10 == 0 {
                    self.onTelemetryTick?()
                }

                tick += 1
                let delaySeconds: Int = if !self.isMainWindowVisible {
                    self.trackNetworkInMenuBar ? 3 : 6
                } else if self.isMonitorTabActive {
                    2
                } else {
                    3
                }
                try? await Task.sleep(for: .seconds(delaySeconds))
            }
        }
    }

    public func stopPolling() {
        loopTask?.cancel()
        loopTask = nil
    }

    public func refreshStorage() {
        storage = provider.readStorageOverview()
    }

    public func refreshTopProcessesNow() async {
        let tel = provider
        let sortMode = processSortMode
        let (procs, ports) = await Task.detached(priority: .userInitiated) {
            (tel.readTopProcesses(limit: 14, sortBy: sortMode), tel.readListeningPorts())
        }.value
        topProcesses = procs
        listeningPorts = ports
    }

    public func refreshListeningPortsNow() async {
        let tel = provider
        let ports = await Task.detached(priority: .userInitiated) {
            tel.readListeningPorts()
        }.value
        listeningPorts = ports
    }

    public func setProcessSortMode(_ mode: ProcessSortMode) async {
        processSortMode = mode
        monitorLedgerTab = (mode == .cpu) ? .cpu : .memory
        await refreshTopProcessesNow()
    }

    public func selectMonitorLedgerTab(_ tab: MonitorLedgerTab) async {
        monitorLedgerTab = tab
        switch tab {
        case .cpu:
            processSortMode = .cpu
            await refreshTopProcessesNow()
        case .memory:
            processSortMode = .memory
            await refreshTopProcessesNow()
        case .ports:
            await refreshListeningPortsNow()
        }
    }

    public func refreshAPFSSnapshots() async {
        guard !isLoadingSnapshots else { return }
        isLoadingSnapshots = true
        let tel = provider
        let snaps = await Task.detached(priority: .userInitiated) {
            tel.listAPFSSnapshots()
        }.value
        apfsSnapshots = snaps
        isLoadingSnapshots = false
    }

    public func thinAPFSSnapshots() async -> (success: Bool, message: String) {
        guard !isThinningSnapshots else { return (false, "Already thinning snapshots…") }
        isThinningSnapshots = true
        let tel = provider
        let res = await Task.detached(priority: .userInitiated) {
            tel.thinAPFSSnapshots()
        }.value
        isThinningSnapshots = false
        await refreshAPFSSnapshots()
        refreshStorage()
        return res
    }

    public func runMaintenance(_ task: MaintenanceTaskKind) async -> (success: Bool, message: String)? {
        if task == .inspectLocalSnapshots {
            showSnapshotsSheet = true
            await refreshAPFSSnapshots()
            let count = apfsSnapshots.count
            return (
                true,
                count == 0
                    ? "No local APFS Time Machine snapshots found."
                    : "\(ByteFormat.count(count, singular: "local APFS snapshot")) listed."
            )
        }
        guard runningMaintenanceTask == nil else { return nil }
        runningMaintenanceTask = task
        let tel = provider
        let res = await Task.detached(priority: .userInitiated) {
            tel.runMaintenanceTask(task)
        }.value
        runningMaintenanceTask = nil
        if res.success {
            completedMaintenanceTasks[task] = Date()
        }
        return res
    }

    /// Gracefully stops (SIGTERM / app.terminate) or force-kills (SIGKILL) any user-owned non-protected process.
    public func quitUserProcess(_ proc: ProcessSnapshot, forceKill: Bool = false) -> (success: Bool, message: String) {
        provider.terminateUserProcess(
            pid: proc.id,
            name: proc.name,
            executablePath: proc.executablePath,
            forceKill: forceKill
        )
    }

    /// Stops or force-kills the user-owned process holding an active listening TCP port.
    public func stopPortProcess(_ port: ListeningPortSnapshot, forceKill: Bool = false) -> (success: Bool, message: String) {
        provider.terminateUserProcess(
            pid: port.pid,
            name: "\(port.processName) (:\(port.port))",
            executablePath: port.executablePath,
            forceKill: forceKill
        )
    }
}
