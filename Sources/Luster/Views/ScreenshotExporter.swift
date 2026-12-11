import AppKit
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
        if let firstNonEmpty = vm.smartCareGroups.firstIndex(where: { !$0.items.isEmpty }) {
            vm.smartCareGroups[firstNonEmpty].isExpanded = true
        }
        await vm.runDevJunkScan()
        if let firstDev = vm.devJunkGroups.firstIndex(where: { !$0.items.isEmpty }) {
            vm.devJunkGroups[firstDev].isExpanded = true
        }
        await vm.scanSpaceLens(at: FileManager.default.homeDirectoryForCurrentUser, pushStack: false)
        await vm.runAppsScan()

        // Take a quick live telemetry reading for Monitor view
        let tel = SystemTelemetry()
        _ = tel.readCPUSnapshot()
        try? await Task.sleep(for: .milliseconds(250))
        let cpuSnap = tel.readCPUSnapshot()
        vm.cpu = cpuSnap
        vm.cpuHistory = (0..<36).map { i in
            max(4, min(88, cpuSnap.totalPercent + sin(Double(i) * 0.45) * 8.0 + cos(Double(i) * 0.22) * 5.0))
        }
        vm.memory = tel.readMemorySnapshot()
        vm.storage = tel.readStorageOverview()
        vm.battery = tel.readBatterySnapshot()
        vm.topProcesses = tel.readTopProcesses(limit: 8)

        let size = NSSize(width: 980, height: 680)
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

        let hosting = NSHostingView(rootView: MainView(vm: vm).frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        window.contentView = hosting
        window.orderBack(nil)

        let shots: [(String, LusterTab)] = [
            ("luster-smartcare.png", .smartCare),
            ("luster-devjunk.png", .devJunk),
            ("luster-spacelens.png", .spaceLens),
            ("luster-apps.png", .apps),
            ("luster-monitor.png", .monitor)
        ]

        for (filename, tab) in shots {
            withTransaction(Transaction(animation: nil)) {
                vm.isShowingSettings = false
                vm.selectedTab = tab
            }
            hosting.needsLayout = true
            hosting.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(450))

            if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent(filename), options: .atomic)
                }
            }
        }
        print("Exported 5 Luster Retina screenshots to \(dir.path)")
    }
}
