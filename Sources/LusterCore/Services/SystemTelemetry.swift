import AppKit
import Darwin
import Foundation
import IOKit
import IOKit.ps
import os

public struct CPUCounters: Equatable, Sendable {
    public let user: UInt64
    public let system: UInt64
    public let idle: UInt64
    public let nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

public struct NetCounters: Equatable, Sendable {
    public let rxBytes: UInt64
    public let txBytes: UInt64
    public let timestamp: TimeInterval

    public init(rxBytes: UInt64, txBytes: UInt64, timestamp: TimeInterval) {
        self.rxBytes = rxBytes
        self.txBytes = txBytes
        self.timestamp = timestamp
    }
}

public struct DiskCounters: Equatable, Sendable {
    public let readBytes: UInt64
    public let writeBytes: UInt64
    public let timestamp: TimeInterval

    public init(readBytes: UInt64, writeBytes: UInt64, timestamp: TimeInterval) {
        self.readBytes = readBytes
        self.writeBytes = writeBytes
        self.timestamp = timestamp
    }
}

/// Real-time native Darwin / Mach / IOKit telemetry provider for macOS.
/// Thread-safe, zero Mach-port/IOKit leaks, and caches static hardware specs.
public final class SystemTelemetry: Sendable {
    private struct ProcTimeBaseline {
        let timestamp: TimeInterval
        let cpuNsByPID: [Int32: UInt64]
    }

    private let prevCPU = OSAllocatedUnfairLock<CPUCounters?>(initialState: nil)
    private let prevNet = OSAllocatedUnfairLock<NetCounters?>(initialState: nil)
    private let prevDisk = OSAllocatedUnfairLock<DiskCounters?>(initialState: nil)
    private let prevProcs = OSAllocatedUnfairLock<ProcTimeBaseline?>(initialState: nil)

    private let timebaseNumer: UInt64
    private let timebaseDenom: UInt64
    private let cachedChipName: String
    private let cachedOSVersion: String
    private let cachedCoreCount: Int
    private let cachedMemoryGB: Int

    public init() {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        self.timebaseNumer = UInt64(max(1, tb.numer))
        self.timebaseDenom = UInt64(max(1, tb.denom))
        self.cachedChipName = Self.readSysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        let v = ProcessInfo.processInfo.operatingSystemVersion
        self.cachedOSVersion = "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        self.cachedCoreCount = ProcessInfo.processInfo.processorCount
        self.cachedMemoryGB = Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0).rounded())
    }

    public func readStorageOverview() -> StorageOverview {
        let rootURL = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]
        guard let rv = try? rootURL.resourceValues(forKeys: keys) else {
            return .empty
        }
        let total = Int64(rv.volumeTotalCapacity ?? 0)
        let standardAvail = Int64(rv.volumeAvailableCapacity ?? 0)
        let importantAvail = rv.volumeAvailableCapacityForImportantUsage ?? standardAvail
        let purgeable = max(0, importantAvail - standardAvail)
        return StorageOverview(
            totalBytes: max(1, total),
            availableBytes: max(0, importantAvail),
            purgeableBytes: purgeable
        )
    }

    public func readMemorySnapshot() -> MemorySnapshot {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        var vmStat = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let hostPort = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, hostPort) }

        let result = withUnsafeMutablePointer(to: &vmStat) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(hostPort, HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return MemorySnapshot(
                totalBytes: max(1, total),
                appBytes: 0,
                wiredBytes: 0,
                compressedBytes: 0,
                freeBytes: max(1, total),
                pressureLevel: .normal
            )
        }

        var pageSizeRaw: vm_size_t = 0
        host_page_size(hostPort, &pageSizeRaw)
        let pageSize = Int64(pageSizeRaw > 0 ? pageSizeRaw : 16384)

        let internalPages = Int64(vmStat.internal_page_count)
        let purgeablePages = Int64(vmStat.purgeable_count)
        let app = max(0, internalPages - purgeablePages) * pageSize
        let wired = Int64(vmStat.wire_count) * pageSize
        let compressed = Int64(vmStat.compressor_page_count) * pageSize
        let used = app + wired + compressed
        let free = max(0, total - used)

        let rawPressure = Self.readSysctlInt32("kern.memorystatus_vm_pressure_level") ?? 1
        let pressure = MemoryPressureLevel(rawValue: Int(rawPressure)) ?? (rawPressure >= 4 ? .critical : (rawPressure >= 2 ? .warn : .normal))

        return MemorySnapshot(
            totalBytes: max(1, total),
            appBytes: app,
            wiredBytes: wired,
            compressedBytes: compressed,
            freeBytes: free,
            pressureLevel: pressure
        )
    }

    /// Captures initial CPU, Network, and Disk I/O baselines so subsequent ticks produce real deltas immediately.
    public func primeBaselines() {
        if let counters = readRawCPUCounters() {
            prevCPU.withLock { $0 = counters }
        }
        if let net = readRawNetworkCounters() {
            prevNet.withLock { $0 = net }
        }
        if let disk = readRawDiskCounters() {
            prevDisk.withLock { $0 = disk }
        }
        let procSnap = sampleRawProcessTimes()
        prevProcs.withLock { $0 = ProcTimeBaseline(timestamp: procSnap.timestamp, cpuNsByPID: procSnap.cpuNsByPID) }
    }

    public func primeCPUBaseline() {
        primeBaselines()
    }

    /// Returns a real CPU load snapshot, or `nil` on the very first baseline sample.
    public func readCPUSnapshot() -> CPUSnapshot? {
        guard let current = readRawCPUCounters() else { return nil }
        let previous: CPUCounters? = prevCPU.withLock { state in
            let prev = state
            state = current
            return prev
        }
        guard let previous else { return nil }
        return Self.computeCPUDelta(previous: previous, current: current)
    }

    public static func computeCPUDelta(previous: CPUCounters, current: CPUCounters) -> CPUSnapshot {
        let dUser = Double(current.user >= previous.user ? current.user - previous.user : 0)
            + Double(current.nice >= previous.nice ? current.nice - previous.nice : 0)
        let dSys = Double(current.system >= previous.system ? current.system - previous.system : 0)
        let dIdle = Double(current.idle >= previous.idle ? current.idle - previous.idle : 0)
        let total = dUser + dSys + dIdle
        guard total > 0 else {
            return .empty
        }
        return CPUSnapshot(
            userPercent: (dUser / total) * 100.0,
            systemPercent: (dSys / total) * 100.0,
            idlePercent: (dIdle / total) * 100.0
        )
    }

    // MARK: - Live Network Throughput (`getifaddrs`)

    public func readNetworkSnapshot() -> NetworkSnapshot? {
        guard let current = readRawNetworkCounters() else { return nil }
        let previous: NetCounters? = prevNet.withLock { state in
            let prev = state
            state = current
            return prev
        }
        guard let previous else { return nil }
        return Self.computeNetworkDelta(previous: previous, current: current)
    }

    public static func computeNetworkDelta(previous: NetCounters, current: NetCounters) -> NetworkSnapshot {
        let dt = current.timestamp - previous.timestamp
        guard dt > 0.05 else { return .empty }
        let dRx = Double(current.rxBytes >= previous.rxBytes ? current.rxBytes - previous.rxBytes : 0)
        let dTx = Double(current.txBytes >= previous.txBytes ? current.txBytes - previous.txBytes : 0)
        return NetworkSnapshot(
            downloadBytesPerSec: dRx / dt,
            uploadBytesPerSec: dTx / dt
        )
    }

    private func readRawNetworkCounters() -> NetCounters? {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let first = ifaddrPtr else { return nil }
        defer { freeifaddrs(ifaddrPtr) }

        var rx: UInt64 = 0
        var tx: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first

        while let current = ptr {
            let ifa = current.pointee
            let flags = Int32(ifa.ifa_flags)
            if (flags & IFF_UP) != 0,
               (flags & IFF_LOOPBACK) == 0,
               let addr = ifa.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let namePtr = ifa.ifa_name,
               let dataPtr = ifa.ifa_data {
                let name = String(cString: namePtr)
                // Sum physical Wi-Fi/Ethernet interfaces (en*) to avoid double-counting VPN tunnels
                if name.hasPrefix("en") {
                    let ifData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                    rx &+= UInt64(ifData.ifi_ibytes)
                    tx &+= UInt64(ifData.ifi_obytes)
                }
            }
            ptr = ifa.ifa_next
        }
        return NetCounters(rxBytes: rx, txBytes: tx, timestamp: ProcessInfo.processInfo.systemUptime)
    }

    // MARK: - Live Disk I/O (`IOKit IOBlockStorageDriver`)

    public func readDiskIOSnapshot() -> DiskIOSnapshot? {
        guard let current = readRawDiskCounters() else { return nil }
        let previous: DiskCounters? = prevDisk.withLock { state in
            let prev = state
            state = current
            return prev
        }
        guard let previous else { return nil }
        return Self.computeDiskIODelta(previous: previous, current: current)
    }

    public static func computeDiskIODelta(previous: DiskCounters, current: DiskCounters) -> DiskIOSnapshot {
        let dt = current.timestamp - previous.timestamp
        guard dt > 0.05 else { return .empty }
        let dRead = Double(current.readBytes >= previous.readBytes ? current.readBytes - previous.readBytes : 0)
        let dWrite = Double(current.writeBytes >= previous.writeBytes ? current.writeBytes - previous.writeBytes : 0)
        return DiskIOSnapshot(
            readBytesPerSec: dRead / dt,
            writeBytesPerSec: dWrite / dt
        )
    }

    private func readRawDiskCounters() -> DiskCounters? {
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var totalRead: UInt64 = 0
        var totalWrite: UInt64 = 0

        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }

            if let statsRef = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue(),
               let stats = statsRef as? [String: Any] {
                if let r = stats["Bytes (Read)"] as? NSNumber {
                    totalRead &+= r.uint64Value
                }
                if let w = stats["Bytes (Write)"] as? NSNumber {
                    totalWrite &+= w.uint64Value
                }
            }
        }
        return DiskCounters(readBytes: totalRead, writeBytes: totalWrite, timestamp: ProcessInfo.processInfo.systemUptime)
    }

    private func readRawCPUCounters() -> CPUCounters? {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let hostPort = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, hostPort) }

        let result = host_processor_info(
            hostPort,
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )
        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return nil
        }
        defer {
            let size = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var user: UInt64 = 0
        var system: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0

        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(numCPUs) {
            let base = i * stride
            user += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            system += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            idle += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            nice += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }
        return CPUCounters(user: user, system: system, idle: idle, nice: nice)
    }

    public func readBatterySnapshot() -> BatterySnapshot {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
              let first = list.first,
              let desc = IOPSGetPowerSourceDescription(blob, first)?.takeUnretainedValue() as? [String: Any]
        else {
            return .desktop
        }
        let current = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 100
        let maxCap = max(1, desc[kIOPSMaxCapacityKey as String] as? Int ?? 100)
        let pct = min(100, max(0, Int((Double(current) / Double(maxCap) * 100.0).rounded())))
        let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
        let powerState = (desc[kIOPSPowerSourceStateKey as String] as? String) ?? ""
        return BatterySnapshot(
            percent: pct,
            isCharging: isCharging,
            isPluggedIn: powerState == kIOPSACPowerValue,
            hasBattery: true
        )
    }

    public func readSystemInfo() -> SystemInfoSummary {
        SystemInfoSummary(
            chipName: cachedChipName,
            osVersion: cachedOSVersion,
            coreCount: cachedCoreCount,
            memoryGB: cachedMemoryGB,
            uptimeSeconds: ProcessInfo.processInfo.systemUptime
        )
    }

    public func readThermalSeverity() -> ThermalSeverity {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .nominal
        }
    }

    /// Native in-process Darwin `libproc` (`proc_listpids` + `proc_pidinfo`) top-processes reader.
    /// Zero `/bin/ps` fork/exec overhead — runs in <1ms directly against Mach task counters.
    public func readTopProcesses(limit: Int = 10, sortBy: ProcessSortMode = .cpu) -> [ProcessSnapshot] {
        // Ensure a baseline exists so the very first call computes live CPU% deltas immediately
        let hadBaseline = prevProcs.withLock { $0 != nil }
        if !hadBaseline {
            let initial = sampleRawProcessTimes()
            prevProcs.withLock { $0 = ProcTimeBaseline(timestamp: initial.timestamp, cpuNsByPID: initial.cpuNsByPID) }
            usleep(120_000) // 120ms one-time warm-up only if primeBaselines() was not called earlier
        }

        let current = sampleRawProcessTimes()
        let previous = prevProcs.withLock { state -> ProcTimeBaseline? in
            let prev = state
            state = ProcTimeBaseline(timestamp: current.timestamp, cpuNsByPID: current.cpuNsByPID)
            return prev
        }

        let dt = max(0.05, current.timestamp - (previous?.timestamp ?? current.timestamp))
        let dtNs = dt * 1_000_000_000.0
        var results: [ProcessSnapshot] = []
        results.reserveCapacity(current.entries.count)

        for entry in current.entries {
            let cpuPct: Double
            if let prevNs = previous?.cpuNsByPID[entry.pid], entry.cpuNs >= prevNs {
                cpuPct = (Double(entry.cpuNs - prevNs) / dtNs) * 100.0
            } else {
                cpuPct = 0.0
            }
            results.append(
                ProcessSnapshot(
                    id: entry.pid,
                    name: entry.name,
                    cpuPercent: cpuPct,
                    memoryMB: entry.memoryMB
                )
            )
        }

        switch sortBy {
        case .cpu:
            results.sort {
                if abs($0.cpuPercent - $1.cpuPercent) > 0.05 {
                    return $0.cpuPercent > $1.cpuPercent
                }
                return $0.memoryMB > $1.memoryMB
            }
        case .memory:
            results.sort {
                if abs($0.memoryMB - $1.memoryMB) > 0.1 {
                    return $0.memoryMB > $1.memoryMB
                }
                return $0.cpuPercent > $1.cpuPercent
            }
        }
        return Array(results.prefix(limit))
    }

    private struct RawProcEntry {
        let pid: Int32
        let name: String
        let cpuNs: UInt64
        let memoryMB: Double
    }

    private func sampleRawProcessTimes() -> (timestamp: TimeInterval, cpuNsByPID: [Int32: UInt64], entries: [RawProcEntry]) {
        let neededBytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard neededBytes > 0 else {
            return (ProcessInfo.processInfo.systemUptime, [:], [])
        }
        let pidCapacity = Int(neededBytes) / MemoryLayout<pid_t>.stride + 64
        var pids = [pid_t](repeating: 0, count: pidCapacity)
        let actualBytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pidCapacity * MemoryLayout<pid_t>.stride))
        guard actualBytes > 0 else {
            return (ProcessInfo.processInfo.systemUptime, [:], [])
        }
        let pidCount = Int(actualBytes) / MemoryLayout<pid_t>.stride

        let now = ProcessInfo.processInfo.systemUptime
        var cpuMap: [Int32: UInt64] = [:]
        cpuMap.reserveCapacity(pidCount)
        var entries: [RawProcEntry] = []
        entries.reserveCapacity(pidCount)

        let taskInfoSize = Int32(MemoryLayout<proc_taskinfo>.size)
        var nameBuf = [UInt8](repeating: 0, count: Int(MAXPATHLEN))

        func decodeCString(_ buf: [UInt8]) -> String {
            if let nul = buf.firstIndex(of: 0) {
                return String(decoding: buf[..<nul], as: UTF8.self)
            }
            return String(decoding: buf, as: UTF8.self)
        }

        for i in 0..<pidCount {
            let pid = pids[i]
            guard pid > 0 else { continue }
            var info = proc_taskinfo()
            let res = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, taskInfoSize)
            guard res == taskInfoSize else { continue }

            let ticks = info.pti_total_user &+ info.pti_total_system
            // Multiply safely without UInt64 overflow on long-running processes
            let (q, r) = ticks.quotientAndRemainder(dividingBy: timebaseDenom)
            let cpuNs = (q &* timebaseNumer) &+ ((r &* timebaseNumer) / timebaseDenom)
            cpuMap[pid] = cpuNs

            let memMB = Double(info.pti_resident_size) / 1_048_576.0
            let nameLen = proc_name(pid, &nameBuf, UInt32(nameBuf.count))
            let name: String
            if nameLen > 0 {
                name = decodeCString(nameBuf)
            } else {
                let pathLen = proc_pidpath(pid, &nameBuf, UInt32(nameBuf.count))
                if pathLen > 0 {
                    name = (decodeCString(nameBuf) as NSString).lastPathComponent
                } else {
                    name = "PID \(pid)"
                }
            }
            entries.append(RawProcEntry(pid: pid, name: name, cpuNs: cpuNs, memoryMB: memMB))
        }
        return (now, cpuMap, entries)
    }

    // MARK: - APFS Local Snapshots & Maintenance

    public func listAPFSSnapshots() -> [APFSSnapshotItem] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        proc.arguments = ["listlocalsnapshots", "/"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0, let text = String(data: data, encoding: .utf8) else {
                return []
            }
            return Self.parseAPFSSnapshots(from: text)
        } catch {
            return []
        }
    }

    public static func parseAPFSSnapshots(from output: String) -> [APFSSnapshotItem] {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd-HHmmss"

        var items: [APFSSnapshotItem] = []
        for rawLine in output.split(separator: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard trimmed.contains("com.apple.TimeMachine.") else { continue }
            var stamp = trimmed.replacingOccurrences(of: "com.apple.TimeMachine.", with: "")
            if stamp.hasSuffix(".local") {
                stamp = String(stamp.dropLast(".local".count))
            }
            let parsedDate = df.date(from: stamp)
            items.append(APFSSnapshotItem(id: trimmed, timestampString: stamp, date: parsedDate))
        }
        return items.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Requests macOS to gently thin up to 5 GB of local Time Machine APFS snapshots (safe, non-root).
    public func thinAPFSSnapshots() -> (success: Bool, message: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        proc.arguments = ["thinlocalsnapshots", "/", "5000000000", "1"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            let out = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if proc.terminationStatus == 0 {
                let thinned = out.split(separator: "\n").filter { $0.contains("com.apple.TimeMachine.") }.count
                if thinned > 0 {
                    return (true, "Thinned \(ByteFormat.count(thinned, singular: "local APFS snapshot")).")
                }
                return (true, "No eligible local snapshots needed thinning.")
            }
            return (false, "tmutil exited with status \(proc.terminationStatus).")
        } catch {
            return (false, error.localizedDescription)
        }
    }

    public func runMaintenanceTask(_ kind: MaintenanceTaskKind) -> (success: Bool, message: String) {
        let proc = Process()
        let outPipe = Pipe()
        switch kind {
        case .flushDNS:
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/dscacheutil")
            proc.arguments = ["-flushcache"]
        case .resetQuickLook:
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
            proc.arguments = ["-r", "cache"]
        case .rebuildLaunchServices:
            proc.executableURL = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
            proc.arguments = ["-r", "-domain", "local", "-domain", "user"]
        case .inspectLocalSnapshots:
            let snaps = listAPFSSnapshots()
            if snaps.isEmpty {
                return (true, "No local APFS Time Machine snapshots found.")
            }
            return (true, "\(ByteFormat.count(snaps.count, singular: "local APFS snapshot")) found.")
        }
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            _ = outPipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 {
                return (true, kind.doneMessage)
            }
            return (false, "Exited with status \(proc.terminationStatus)")
        } catch {
            return (false, error.localizedDescription)
        }
    }

    private static func readSysctlString(_ name: String) -> String? {
        var size = 0
        sysctlbyname(name, nil, &size, nil, 0)
        guard size > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        sysctlbyname(name, &buf, &size, nil, 0)
        if let nul = buf.firstIndex(of: 0) {
            return String(decoding: buf[..<nul], as: UTF8.self)
        }
        return String(decoding: buf, as: UTF8.self)
    }

    private static func readSysctlInt32(_ name: String) -> Int32? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }
}

public enum MaintenanceTaskKind: String, CaseIterable, Identifiable, Sendable {
    case flushDNS
    case resetQuickLook
    case rebuildLaunchServices
    case inspectLocalSnapshots

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .flushDNS: "Flush DNS Cache"
        case .resetQuickLook: "Reset QuickLook Cache"
        case .rebuildLaunchServices: "Refresh Open With Menu"
        case .inspectLocalSnapshots: "APFS Snapshots Timeline"
        }
    }

    public var subtitle: String {
        switch self {
        case .flushDNS: "Clears local directory DNS lookups"
        case .resetQuickLook: "Rebuilds Finder preview thumbnails"
        case .rebuildLaunchServices: "Fixes duplicate Open With entries"
        case .inspectLocalSnapshots: "Inspect or thin Time Machine snapshots"
        }
    }

    public var icon: String {
        switch self {
        case .flushDNS: "network"
        case .resetQuickLook: "eye.trianglebadge.exclamationmark"
        case .rebuildLaunchServices: "square.stack.3d.up"
        case .inspectLocalSnapshots: "clock.arrow.circlepath"
        }
    }

    public var doneMessage: String {
        switch self {
        case .flushDNS: "Local directory DNS cache flushed (system mDNSResponder requires admin)."
        case .resetQuickLook: "QuickLook thumbnail cache refreshed."
        case .rebuildLaunchServices: "Launch Services database refreshed cleanly."
        case .inspectLocalSnapshots: "Checked local APFS snapshots."
        }
    }
}
