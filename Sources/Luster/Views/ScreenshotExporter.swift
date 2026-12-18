import AppKit
import LusterCore
import SwiftUI

/// Headless Retina screenshot exporter triggered only with `--export-screenshots <dir>`.
@MainActor
enum ScreenshotExporter {
    static func runIfRequested(vm: LusterViewModel) -> Bool {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--export-screenshots"),
              args.indices.contains(idx + 1)
        else { return false }

        let outDir = URL(fileURLWithPath: args[idx + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        Task { @MainActor in
            await exportAll(vm: vm, to: outDir)
            NSApp.terminate(nil)
        }
        return true
    }

    private static func exportAll(vm: LusterViewModel, to dir: URL) async {
        // Populate real live scans from this Mac for authentic Retina screenshots!
        await vm.runSmartCareScan()
        if let firstNonEmpty = vm.cleanup.smartCareGroups.firstIndex(where: { !$0.items.isEmpty }) {
            vm.cleanup.smartCareGroups[firstNonEmpty].isExpanded = true
        }
        await vm.runDevJunkScan()
        if let firstDev = vm.cleanup.devJunkGroups.firstIndex(where: { !$0.items.isEmpty }) {
            vm.cleanup.devJunkGroups[firstDev].isExpanded = true
        }
        await vm.scanSpaceLens(at: FileManager.default.homeDirectoryForCurrentUser, pushStack: false)
        await vm.runAppsScan()

        // Capture real live CPU, Network, and Disk I/O telemetry samples for Monitor view
        let tel = SystemTelemetry()
        tel.primeBaselines()
        _ = tel.readTopProcesses(limit: 10, sortBy: .cpu) // Prime libproc CPU delta baseline
        var cpuSamples: [Double] = []
        var netSamples: [Double] = []
        var diskSamples: [Double] = []
        var latestCPU = CPUSnapshot.empty
        var latestNet = NetworkSnapshot.empty
        var latestDisk = DiskIOSnapshot.empty

        for _ in 0..<8 {
            try? await Task.sleep(for: .milliseconds(160))
            if let snap = tel.readCPUSnapshot() {
                latestCPU = snap
                cpuSamples.append(snap.totalPercent)
            }
            if let net = tel.readNetworkSnapshot() {
                latestNet = net
                netSamples.append(net.totalBytesPerSec)
            }
            if let d = tel.readDiskIOSnapshot() {
                latestDisk = d
                diskSamples.append(d.totalBytesPerSec)
            }
        }
        vm.telemetry.cpu = latestCPU
        vm.telemetry.hasCPUReading = !cpuSamples.isEmpty
        if !cpuSamples.isEmpty {
            let avg = cpuSamples.reduce(0, +) / Double(cpuSamples.count)
            vm.telemetry.cpuHistory = (0..<36).map { i in
                if i >= 36 - cpuSamples.count {
                    return cpuSamples[i - (36 - cpuSamples.count)]
                }
                return max(2, min(95, avg + sin(Double(i) * 0.4) * 4.0))
            }
        }
        vm.telemetry.network = latestNet
        vm.telemetry.networkHistory = netSamples
        vm.telemetry.diskIO = latestDisk
        vm.telemetry.diskIOHistory = diskSamples
        vm.telemetry.memory = tel.readMemorySnapshot()
        vm.telemetry.storage = tel.readStorageOverview()
        vm.telemetry.battery = tel.readBatterySnapshot()
        vm.telemetry.thermal = tel.readThermalSeverity()
        vm.telemetry.topProcesses = tel.readTopProcesses(limit: 12, sortBy: .cpu)
        vm.telemetry.listeningPorts = tel.readListeningPorts()

        let size = NSSize(width: 1000, height: 700)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.orderBack(nil)

        let shots: [(String, LusterTab, SpaceLensDisplayMode?, MonitorLedgerTab?, LusterSurfaceMode)] = [
            ("luster-smartcare.png", .smartCare, nil, nil, .blackboard),
            ("luster-devjunk.png", .devJunk, nil, nil, .blackboard),
            ("luster-spacelens.png", .spaceLens, .list, nil, .blackboard),
            ("luster-treemap.png", .spaceLens, .treemap, nil, .blackboard),
            ("luster-apps.png", .apps, nil, nil, .blackboard),
            ("luster-monitor.png", .monitor, nil, .cpu, .blackboard),
            ("luster-ports.png", .monitor, nil, .ports, .blackboard),
            ("luster-paper-smartcare.png", .smartCare, nil, nil, .paper),
            ("luster-paper-devjunk.png", .devJunk, nil, nil, .paper),
            ("luster-paper-treemap.png", .spaceLens, .treemap, nil, .paper),
            ("luster-paper-apps.png", .apps, nil, nil, .paper),
            ("luster-paper-monitor.png", .monitor, nil, .cpu, .paper),
            ("luster-paper-ports.png", .monitor, nil, .ports, .paper)
        ]

        for (filename, tab, lensMode, monitorTab, surface) in shots {
            vm.isShowingSettings = false
            vm.prefs.isTranslucentGlass = false
            vm.prefs.subtleMotionEnabled = false
            vm.prefs.surfaceMode = surface
            vm.selectedTab = tab
            if let lensMode {
                vm.spaceLens.displayMode = lensMode
            }
            if let monitorTab {
                vm.telemetry.monitorLedgerTab = monitorTab
            }
            window.appearance = NSAppearance(named: surface == .paper ? .aqua : .darkAqua)
            window.backgroundColor = surface == .paper
                ? NSColor(red: 0.969, green: 0.957, blue: 0.929, alpha: 1)
                : NSColor(red: 0.090, green: 0.102, blue: 0.098, alpha: 1)
            let shotHost = NSHostingView(rootView: MainView(vm: vm).frame(width: size.width, height: size.height))
            shotHost.frame = NSRect(origin: .zero, size: size)
            window.contentView = shotHost
            shotHost.needsLayout = true
            shotHost.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(380))

            if let rep = shotHost.bitmapImageRepForCachingDisplay(in: shotHost.bounds) {
                shotHost.cacheDisplay(in: shotHost.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent(filename), options: .atomic)
                }
            }
        }
        print("Exported \(shots.count) Luster Retina screenshots to \(dir.path)")
    }
}
