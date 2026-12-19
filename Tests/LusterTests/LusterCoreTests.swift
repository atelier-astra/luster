import CoreGraphics
import Darwin
import Foundation
import Testing
@testable import LusterCore

@Suite("LusterCore Formatting & Models")
struct FormattingAndModelsTests {
    @Test("ByteFormat formats zero cleanly, rates, and binary memory matches 16 GiB")
    func byteFormatConsistency() {
        #expect(ByteFormat.string(0) == "0 KB")
        #expect(ByteFormat.compactGB(0) == "0 GB")
        #expect(ByteFormat.memory(0) == "0 MB")
        #expect(ByteFormat.rate(0) == "0 KB/s")
        #expect(ByteFormat.rate(2_500_000).hasSuffix("/s"))

        let sixteenGiB: Int64 = 16 * 1_073_741_824
        let memStr = ByteFormat.memory(sixteenGiB)
        #expect(memStr.contains("16"))
        #expect(memStr.contains("GB"))

        let approx = ByteFormat.string(2_500_000, approximate: true)
        #expect(approx.hasPrefix("≥ "))
    }

    @Test("Pluralization helper handles singular and plural counts")
    func pluralization() {
        #expect(ByteFormat.count(0, singular: "item") == "0 items")
        #expect(ByteFormat.count(1, singular: "item") == "1 item")
        #expect(ByteFormat.count(1, singular: "support file") == "1 support file")
        #expect(ByteFormat.count(3, singular: "support file") == "3 support files")
    }

    @Test("Uptime string formats minutes, hours, and days")
    func uptimeFormatting() {
        #expect(ByteFormat.uptimeString(300) == "5m")
        #expect(ByteFormat.uptimeString(3_660) == "1h 1m")
        #expect(ByteFormat.uptimeString(90_060) == "1d 1h 1m")
    }

    @Test("LusterPreferences decodes legacy v1.0 JSON without v1.1/v2.0 fields")
    func legacyPreferencesDecoding() throws {
        let legacyJSON = """
        {
          "themeID": "kyotoSlate",
          "isTranslucentGlass": true,
          "soundEnabled": false,
          "moveToTrashOnly": true,
          "totalReclaimedAllTime": 42000000,
          "history": [
            {
              "id": "11111111-1111-1111-1111-111111111111",
              "date": "2026-12-01T10:00:00Z",
              "reclaimedBytes": 42000000,
              "itemsCleaned": 4,
              "summary": "Smart Care Cleanup"
            }
          ]
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(LusterPreferences.self, from: Data(legacyJSON.utf8))
        #expect(decoded.themeID == .kyotoSlate)
        #expect(decoded.surfaceMode == .system)
        #expect(decoded.isTranslucentGlass == true)
        #expect(decoded.translucencyLevel == 1.0)
        #expect(decoded.subtleMotionEnabled == true)
        #expect(decoded.hasCompletedOnboarding == true)
        #expect(decoded.soundEnabled == false)
        #expect(decoded.menuBarMode == .freeDisk)
        #expect(decoded.excludedPaths.isEmpty)
        #expect(decoded.totalReclaimedAllTime == 42_000_000)
        #expect(decoded.totalTrashedAllTime == 0)
        #expect(decoded.history[0].wasPermanent == true)
    }

    @Test("Safety defaults leave risky categories opt-in")
    func safetyDefaults() {
        #expect(CleanCategoryKind.trashBin.defaultSelected == false)
        #expect(CleanCategoryKind.oldInstallers.defaultSelected == false)
        #expect(CleanCategoryKind.iosBackups.defaultSelected == false)
        #expect(CleanCategoryKind.crashReports.defaultSelected == true)
        #expect(CleanCategoryKind.xcodeDeviceSupport.defaultSelected == false)
        #expect(CleanCategoryKind.aiAndContainerCaches.defaultSelected == false)
        #expect(CleanCategoryKind.projectBuildArtifacts.defaultSelected == false)
        #expect(CleanCategoryKind.userCaches.defaultSelected == true)
    }
}

@Suite("PreferencesStore Ledger & Exclusions")
@MainActor
struct PreferencesStoreTests {
    @Test("Moving to Trash never double-counts and exclusions persist cleanly")
    func ledgerAndExclusionsRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("luster-prefs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let prefsFile = tmpDir.appendingPathComponent("preferences.json")
        let store = PreferencesStore(prefsURL: prefsFile, persistenceEnabled: true)

        store.recordCleanup(permanentBytes: 0, trashedBytes: 10_000_000, count: 3, summary: "Smart Care Cleanup")
        #expect(store.totalReclaimedAllTime == 0)
        #expect(store.totalTrashedAllTime == 10_000_000)

        store.recordCleanup(permanentBytes: 10_000_000, trashedBytes: 0, count: 3, summary: "Emptied Trash")
        #expect(store.totalReclaimedAllTime == 10_000_000)

        store.addExclusion("/Users/test/Library/Caches/KeepMe")
        store.menuBarMode = .diskAndCPU
        #expect(store.surfaceMode == .system)
        #expect(store.translucencyLevel == 1.0)
        store.toggleSurfaceMode(currentlyDark: true)
        #expect(store.surfaceMode == .paper)
        #expect(store.subtleMotionEnabled == true)
        #expect(store.hasCompletedOnboarding == false)
        store.subtleMotionEnabled = false
        store.hasCompletedOnboarding = true
        store.translucencyLevel = 1.4 // clamps cleanly to 1.0
        #expect(store.translucencyLevel == 1.0)
        store.translucencyLevel = 0.72

        let reloaded = PreferencesStore(prefsURL: prefsFile, persistenceEnabled: true)
        #expect(reloaded.translucencyLevel == 0.72)
        #expect(reloaded.totalReclaimedAllTime == 10_000_000)
        #expect(reloaded.totalTrashedAllTime == 10_000_000)
        #expect(reloaded.excludedPaths.contains("/Users/test/Library/Caches/KeepMe"))
        #expect(reloaded.menuBarMode == .diskAndCPU)
        #expect(reloaded.surfaceMode == .paper)
        #expect(reloaded.subtleMotionEnabled == false)
        #expect(reloaded.hasCompletedOnboarding == true)
    }
}

@Suite("SystemTelemetry Accuracy")
struct TelemetryTests {
    @Test("CPU, Network, and Disk I/O delta math handles normal ticks and wraparound safely")
    func deltaCalculations() {
        let prev = CPUCounters(user: 100, system: 50, idle: 850, nice: 0)
        let curr = CPUCounters(user: 120, system: 60, idle: 920, nice: 0)
        let snap = SystemTelemetry.computeCPUDelta(previous: prev, current: curr)
        #expect(abs(snap.totalPercent - 30.0) < 0.001)

        let wrapped = SystemTelemetry.computeCPUDelta(
            previous: CPUCounters(user: 1000, system: 500, idle: 5000, nice: 10),
            current: CPUCounters(user: 10, system: 5, idle: 100, nice: 0)
        )
        #expect(wrapped.totalPercent == 0)

        let netSnap = SystemTelemetry.computeNetworkDelta(
            previous: NetCounters(rxBytes: 1_000, txBytes: 500, timestamp: 10.0),
            current: NetCounters(rxBytes: 11_000, txBytes: 3_000, timestamp: 12.0)
        )
        #expect(abs(netSnap.downloadBytesPerSec - 5_000.0) < 0.01)
        #expect(abs(netSnap.uploadBytesPerSec - 1_250.0) < 0.01)

        let diskSnap = SystemTelemetry.computeDiskIODelta(
            previous: DiskCounters(readBytes: 2_000, writeBytes: 4_000, timestamp: 100.0),
            current: DiskCounters(readBytes: 22_000, writeBytes: 14_000, timestamp: 104.0)
        )
        #expect(abs(diskSnap.readBytesPerSec - 5_000.0) < 0.01)
        #expect(abs(diskSnap.writeBytesPerSec - 2_500.0) < 0.01)
    }

    @Test("First CPU read returns nil baseline instead of fabricated numbers")
    func firstCPUReadIsBaselineOnly() {
        let tel = SystemTelemetry()
        #expect(tel.readCPUSnapshot() == nil)
    }

    @Test("Native Darwin libproc reads top processes in-process without spawning /bin/ps")
    func nativeLibprocTopProcesses() {
        let tel = SystemTelemetry()
        tel.primeBaselines()
        usleep(40_000)
        let procs = tel.readTopProcesses(limit: 10, sortBy: .memory)
        #expect(!procs.isEmpty)
        // All reported processes must have valid positive PIDs and non-negative memory/CPU
        for p in procs {
            #expect(p.id > 0)
            #expect(!p.name.isEmpty)
            #expect(p.memoryMB >= 0)
            #expect(p.cpuPercent >= 0)
        }
    }

    @Test("APFS snapshot parser extracts timestamps cleanly")
    func apfsSnapshotParsing() {
        let sample = """
        Snapshots for disk /:
        com.apple.TimeMachine.2026-12-16-143012.local
        com.apple.TimeMachine.2026-12-17-011500.local
        """
        let snaps = SystemTelemetry.parseAPFSSnapshots(from: sample)
        #expect(snaps.count == 2)
        #expect(snaps[0].timestampString == "2026-12-17-011500")
        #expect(snaps[0].date != nil)
    }
}

@Suite("Treemap, Duplicates & Toolchain Engines")
struct AdvancedEnginesTests {
    @Test("Squarified treemap tiles stay inside bounds with positive area and Other tail")
    func squarifiedTreemapGeometry() {
        let nodes = (0..<20).map { i in
            SpaceNode(
                name: "Folder \(i)",
                path: "/tmp/f\(i)",
                sizeBytes: Int64((20 - i) * 10_000_000),
                isDirectory: true
            )
        }
        let bounds = CGRect(x: 0, y: 0, width: 600, height: 400)
        let tiles = TreemapLayout.layout(nodes: nodes, in: bounds, maxTiles: 10)

        #expect(tiles.count == 11) // 10 primary + 1 Other tail
        #expect(tiles.last?.isOther == true)

        var totalArea: CGFloat = 0
        for t in tiles {
            #expect(t.rect.width > 0 && t.rect.height > 0)
            #expect(t.rect.minX >= bounds.minX - 0.1 && t.rect.maxX <= bounds.maxX + 0.1)
            #expect(t.rect.minY >= bounds.minY - 0.1 && t.rect.maxY <= bounds.maxY + 0.1)
            totalArea += t.rect.width * t.rect.height
        }
        #expect(abs(totalArea - (bounds.width * bounds.height)) < 5.0)
    }

    @Test("DuplicateScanner detects exact SHA-256 duplicates in parallel, skips unique & hardlinked files")
    func duplicateScannerVerification() async throws {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory
            .appendingPathComponent("luster-dups-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }

        // Identical 20 KB payload in two separate files
        let payloadA = Data((0..<20_480).map { UInt8($0 % 251) })
        let f1 = tmpDir.appendingPathComponent("copy-1.bin")
        let f2 = tmpDir.appendingPathComponent("copy-2.bin")
        let fHardlink = tmpDir.appendingPathComponent("copy-1-hardlink.bin")
        let fSameSizeDifferentTail = tmpDir.appendingPathComponent("different-tail.bin")

        try payloadA.write(to: f1)
        try payloadA.write(to: f2)
        try fm.linkItem(at: f1, to: fHardlink)

        var payloadB = payloadA
        payloadB[payloadB.count - 1] ^= 0xFF
        try payloadB.write(to: fSameSizeDifferentTail)

        var groups = await DuplicateScanner.scan(at: tmpDir, minBytes: 4_096, keepOldestByDefault: true)
        #expect(groups.count == 1)
        // Hardlink must be ignored, different-tail must be excluded -> exactly 2 files!
        #expect(groups[0].files.count == 2)
        #expect(groups[0].selectedCount == 1) // 1 kept, 1 selected for trash

        DuplicateScanner.applySelectionPreset(to: &groups, keepOldest: false)
        #expect(groups[0].selectedCount == 1)
    }

    @Test("DevToolchainService parses simctl unavailable devices and runtimes JSON")
    func simctlJSONParsing() {
        let devicesJSON = """
        {
          "devices": {
            "com.apple.CoreSimulator.SimRuntime.iOS-17-0": [
              {"udid": "1", "isAvailable": false},
              {"udid": "2", "isAvailable": true},
              {"udid": "3", "isAvailable": false}
            ]
          }
        }
        """
        #expect(DevToolchainService.parseUnavailableSimulatorCount(from: Data(devicesJSON.utf8)) == 2)

        let runtimesJSON = """
        {
          "AAAA-1111": {
            "identifier": "AAAA-1111",
            "platformIdentifier": "com.apple.platform.iphonesimulator",
            "version": "18.4",
            "build": "22E238",
            "sizeBytes": 7800000000,
            "state": "Ready",
            "deletable": true
          }
        }
        """
        let runtimes = DevToolchainService.parseSimulatorRuntimes(from: Data(runtimesJSON.utf8))
        #expect(runtimes.count == 1)
        #expect(runtimes[0].platform == "iOS")
        #expect(runtimes[0].sizeBytes == 7_800_000_000)
    }

    @Test("Docker parser handles system df, containers, dangling/unused images, volumes & reclaimed space")
    func dockerInspectorParsing() {
        #expect(DevToolchainService.parseDockerByteSize("0B") == 0)
        #expect(DevToolchainService.parseDockerByteSize("456MB") == 456_000_000)
        #expect(DevToolchainService.parseDockerByteSize("1.23GB (85%)") == 1_230_000_000)
        #expect(DevToolchainService.parseDockerByteSize("42.1MB (virtual 1.2GB)") == 42_100_000)
        #expect(DevToolchainService.parseDockerByteSize("2GiB") == 2 * 1_073_741_824)
        #expect(DevToolchainService.extractReclaimedBytes(from: "Deleted Images:\nTotal reclaimed space: 3.5GB\n") == 3_500_000_000)

        let dfNDJSON = """
        {"Active":"1","Reclaimable":"4.2GB (70%)","Size":"6.0GB","TotalCount":"3","Type":"Images"}
        {"Active":"1","Reclaimable":"120MB (50%)","Size":"240MB","TotalCount":"2","Type":"Containers"}
        {"Active":"1","Reclaimable":"800MB (80%)","Size":"1.0GB","TotalCount":"2","Type":"Local Volumes"}
        {"Active":"0","Reclaimable":"2.1GB","Size":"2.1GB","TotalCount":"14","Type":"Build Cache"}
        """
        let df = DevToolchainService.parseDockerSystemDF(from: dfNDJSON)
        #expect(df.count == 4)

        let psNDJSON = """
        {"ID":"aaa111","Names":"api-dev","Image":"node:22-alpine","State":"running","Status":"Up 2 hours","Size":"18MB (virtual 180MB)"}
        {"ID":"bbb222","Names":"old-job","Image":"python:3.12","State":"exited","Status":"Exited (0) 5 days ago","Size":"120MB (virtual 950MB)"}
        """
        let containers = DevToolchainService.parseDockerContainers(from: psNDJSON)
        #expect(containers.count == 2)
        #expect(containers[0].isRunning == true)
        #expect(containers[1].isStoppedOrDead == true)

        let imgNDJSON = """
        {"ID":"sha256:111111111111","Repository":"node","Tag":"22-alpine","Size":"180MB","CreatedSince":"2 weeks ago"}
        {"ID":"sha256:222222222222","Repository":"<none>","Tag":"<none>","Size":"900MB","CreatedSince":"3 weeks ago"}
        {"ID":"sha256:333333333333","Repository":"postgres","Tag":"16","Size":"430MB","CreatedSince":"2 months ago"}
        """
        let activeRefs = Set(containers.map { $0.image.lowercased() })
        let images = DevToolchainService.parseDockerImages(from: imgNDJSON, activeContainerImageRefs: activeRefs)
        #expect(images.count == 3)
        // Sorted dangling first, then unused tagged, then in-use
        #expect(images[0].isDangling == true)
        #expect(images[1].displayName == "postgres:16")
        #expect(images[1].isInUse == false)
        #expect(images[2].displayName == "node:22-alpine")
        #expect(images[2].isInUse == true)

        let dfVerbose = """
        Local Volumes space usage:

        VOLUME NAME         LINKS     SIZE
        pg_active_data      1         200MB
        orphan_vol_01       0         800MB

        Build cache usage: 2.1GB
        """
        let volUsage = DevToolchainService.parseDockerDFVerboseVolumes(from: dfVerbose)
        let volNDJSON = """
        {"Name":"pg_active_data","Driver":"local"}
        {"Name":"orphan_vol_01","Driver":"local"}
        """
        let volumes = DevToolchainService.parseDockerVolumes(from: volNDJSON, volumeUsageByName: volUsage)
        #expect(volumes.count == 2)
        #expect(volumes[0].name == "orphan_vol_01" && !volumes[0].isInUse && volumes[0].sizeBytes == 800_000_000)
        #expect(volumes[1].name == "pg_active_data" && volumes[1].isInUse)

        let overview = DockerOverview(
            isCLIInstalled: true,
            isDaemonRunning: true,
            runtimeLabel: "Docker Desktop",
            diskSummary: df,
            images: images,
            containers: containers,
            volumes: volumes
        )
        // Safe dead bytes = stopped containers (120MB) + dangling <none> images (900MB) + build cache (2.1GB) = 3.12GB
        // Volumes (800MB) and unused tagged images (postgres:16) are strictly excluded from safe one-click prune!
        #expect(overview.safeDeadReclaimableBytes == 120_000_000 + 900_000_000 + 2_100_000_000)
        #expect(overview.unusedVolumes.count == 1)
    }

    @Test("Podman v4/v5 JSON array parser handles df, containers, registry-port images, dangling & volumes")
    func podmanParsingAndSafeDeadReclaimable() {
        let podmanDF = """
        [
          {"Type":"Images","Total":3,"Active":1,"Size":"1.6GB","Reclaimable":"1.1GB (68%)"},
          {"Type":"Containers","Total":2,"Active":1,"Size":"180MB","Reclaimable":"95MB (52%)"},
          {"Type":"Local Volumes","Total":2,"Active":1,"Size":"640MB","Reclaimable":"400MB (62%)"},
          {"Type":"Build Cache","Total":8,"Active":0,"Size":"900MB","Reclaimable":"900MB (100%)"}
        ]
        """
        let df = DevToolchainService.parsePodmanSystemDF(from: podmanDF)
        #expect(df.count == 4)
        #expect(df[0].totalCount == 3)
        #expect(df[1].reclaimableBytes == 95_000_000)
        #expect(df[3].reclaimableBytes == 900_000_000)

        let podmanPS = """
        [
          {"Id":"aaaa11112222","Names":["api-live"],"Image":"localhost:5000/myapi:v2","State":"running","Status":"Up 4 hours","Size":{"rootFsSize":210000000,"rwSize":45000000}},
          {"Id":"bbbb33334444","Names":["old-worker"],"Image":"docker.io/library/redis:7","State":"exited","Status":"Exited (0) 3 days ago","Size":{"rootFsSize":140000000,"rwSize":95000000}}
        ]
        """
        let containers = DevToolchainService.parsePodmanContainers(from: podmanPS)
        #expect(containers.count == 2)
        #expect(containers[0].name == "api-live" && containers[0].isRunning && containers[0].sizeBytes == 45_000_000)
        #expect(containers[1].name == "old-worker" && containers[1].isStoppedOrDead && containers[1].sizeBytes == 95_000_000)

        let podmanImages = """
        [
          {"Id":"img111122223333","Names":["localhost:5000/myapi:v2"],"Size":500000000,"Created":1735000000,"Containers":1,"Dangling":false},
          {"Id":"img444455556666","Names":["docker.io/library/postgres:16"],"Size":420000000,"Created":1735000000,"Containers":0,"Dangling":false},
          {"Id":"img777788889999","Names":[],"Size":680000000,"Created":1735000000,"Containers":0,"Dangling":true}
        ]
        """
        let activeRefs = Set(containers.map { $0.image.lowercased() })
        let images = DevToolchainService.parsePodmanImages(from: podmanImages, activeContainerImageRefs: activeRefs)
        #expect(images.count == 3)
        #expect(images[0].isDangling == true && images[0].sizeBytes == 680_000_000)
        let apiImg = images.first { $0.id == "img111122223333" }
        #expect(apiImg?.repository == "localhost:5000/myapi" && apiImg?.tag == "v2" && apiImg?.isInUse == true)
        let pgImg = images.first { $0.id == "img444455556666" }
        #expect(pgImg?.repository == "docker.io/library/postgres" && pgImg?.tag == "16" && pgImg?.isInUse == false)

        let podmanVols = """
        [
          {"Name":"pg_live","Driver":"local"},
          {"Name":"scratch_vol","Driver":"local"}
        ]
        """
        let volumes = DevToolchainService.parsePodmanVolumes(
            from: podmanVols,
            volumeUsageByName: ["pg_live": (240_000_000, 1), "scratch_vol": (400_000_000, 0)]
        )
        #expect(volumes.count == 2)
        #expect(volumes[0].name == "scratch_vol" && volumes[0].isInUse == false)

        let overview = DockerOverview(
            engine: .podman,
            isCLIInstalled: true,
            isDaemonRunning: true,
            runtimeLabel: "Podman",
            diskSummary: df,
            images: images,
            containers: containers,
            volumes: volumes
        )
        // Safe dead = stopped containers (95MB) + dangling image (680MB) + build cache (900MB)
        #expect(overview.safeDeadReclaimableBytes == 95_000_000 + 680_000_000 + 900_000_000)
        #expect(overview.engine == .podman)
        #expect(overview.unusedVolumes.count == 1)

        // Podman machine list JSON (including fractional ISO8601 LastUp & stopped VM)
        let machineJSON = """
        [
          {
            "Name": "podman-machine-default",
            "Running": false,
            "LastUp": "2025-05-01T15:25:30.581871+02:00",
            "VMType": "applehv",
            "DiskSize": "99857989632"
          }
        ]
        """
        let machines = DevToolchainService.parsePodmanMachines(from: machineJSON)
        #expect(machines.count == 1)
        #expect(machines[0].name == "podman-machine-default")
        #expect(machines[0].vmType == "applehv")
        #expect(machines[0].isRunning == false)
        #expect(machines[0].lastUp.hasPrefix("Last up "))
        #expect(machines[0].configuredDiskBytes == 99_857_989_632)
    }

    @Test("LocalLLMService detects Ollama orphan blobs, partial pulls, HF incomplete files & preserves shared layers")
    func localLLMDeadWeightsDetectionAndSafeCleanup() throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("luster-llm-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tmp) }

        // 1. Build realistic Ollama manifest + blob graph
        let ollamaModels = tmp.appendingPathComponent("ollama/models", isDirectory: true)
        let blobsDir = ollamaModels.appendingPathComponent("blobs", isDirectory: true)
        let llamaDir = ollamaModels.appendingPathComponent("manifests/registry.ollama.ai/library/llama3.2", isDirectory: true)
        let qwenDir = ollamaModels.appendingPathComponent("manifests/registry.ollama.ai/library/qwen2.5", isDirectory: true)
        try fm.createDirectory(at: blobsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: llamaDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: qwenDir, withIntermediateDirectories: true)

        let payload2MB = Data(repeating: 0x33, count: 2_000_000)
        let payload1_5MB = Data(repeating: 0x44, count: 1_500_000)
        let uniqueBlob = blobsDir.appendingPathComponent("sha256-aaaa1111")
        let sharedBlob = blobsDir.appendingPathComponent("sha256-shared00")
        let orphanBlob = blobsDir.appendingPathComponent("sha256-dead9999")
        let partialBlob = blobsDir.appendingPathComponent("sha256-part8888-partial")
        try payload2MB.write(to: uniqueBlob)
        try payload1_5MB.write(to: sharedBlob)
        try payload2MB.write(to: orphanBlob)
        try payload2MB.write(to: partialBlob)

        let llamaManifest = """
        {"config":{"digest":"sha256:shared00","size":1500000},"layers":[{"digest":"sha256:aaaa1111","size":2000000}]}
        """
        let qwenManifest = """
        {"config":{"digest":"sha256:shared00","size":1500000},"layers":[]}
        """
        try Data(llamaManifest.utf8).write(to: llamaDir.appendingPathComponent("latest"))
        try Data(qwenManifest.utf8).write(to: qwenDir.appendingPathComponent("7b"))

        let ollamaItems = LocalLLMService.scanOllama(modelsDir: ollamaModels, enforceGraceWindow: false)
        let deadOllama = ollamaItems.filter(\.health.isDeadJunk)
        let modelsOllama = ollamaItems.filter { !$0.health.isDeadJunk }
        #expect(deadOllama.count == 2) // 1 orphan blob + 1 partial pull
        #expect(deadOllama.contains { $0.health == .deadOrphanBlob && URL(fileURLWithPath: $0.path).lastPathComponent == "sha256-dead9999" })
        #expect(deadOllama.contains { $0.health == .deadPartial && URL(fileURLWithPath: $0.path).lastPathComponent == "sha256-part8888-partial" })
        #expect(modelsOllama.count == 2)
        #expect(modelsOllama.contains { $0.name == "llama3.2:latest" })
        #expect(modelsOllama.contains { $0.name == "qwen2.5:7b" })

        // Prune dead files permanently in temp dir -> orphan & partial gone, models untouched!
        let pruneRes = LocalLLMService.pruneDeadFiles(ollamaItems, moveToTrashOnly: false)
        #expect(pruneRes.cleanedCount == 2)
        #expect(!fm.fileExists(atPath: orphanBlob.path))
        #expect(!fm.fileExists(atPath: partialBlob.path))
        #expect(fm.fileExists(atPath: uniqueBlob.path))
        #expect(fm.fileExists(atPath: sharedBlob.path))

        // Removing one model offline must delete its exclusive blob while preserving shared base layers!
        let llamaItem = try #require(modelsOllama.first { $0.name == "llama3.2:latest" })
        let rmOutcome = LocalLLMService.removeItem(llamaItem, moveToTrashOnly: false)
        #expect(rmOutcome.success == true)
        #expect(!fm.fileExists(atPath: uniqueBlob.path))
        #expect(fm.fileExists(atPath: sharedBlob.path)) // still referenced by qwen2.5:7b!

        // 2. Build realistic HuggingFace Hub repo with dead .incomplete blob
        let hfHub = tmp.appendingPathComponent("hf/hub", isDirectory: true)
        let hfBlobs = hfHub.appendingPathComponent("models--mlx-community--Qwen2.5-Coder-32B-4bit/blobs", isDirectory: true)
        try fm.createDirectory(at: hfBlobs, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 12_000_000).write(to: hfBlobs.appendingPathComponent("weights.safetensors"))
        let hfIncomplete = hfBlobs.appendingPathComponent("interrupted.incomplete")
        try payload2MB.write(to: hfIncomplete)

        let hfItems = LocalLLMService.scanHuggingFaceHub(hubDir: hfHub, enforceGraceWindow: false)
        #expect(hfItems.count == 2)
        #expect(hfItems.contains { $0.health == .deadPartial && URL(fileURLWithPath: $0.path).lastPathComponent == "interrupted.incomplete" })
        #expect(hfItems.contains { !$0.health.isDeadJunk && $0.name == "mlx-community/Qwen2.5-Coder-32B-4bit" && $0.sizeBytes >= 11_000_000 })
    }
}

@Suite("SystemScanner Safety, Undo & Exclusions")
struct ScannerTests {
    @Test("Darwin getattrlistbulk matches fts_open parity on nested trees, hardlinks, symlinks, and sparse files")
    func darwinBulkWalkerParity() throws {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory
            .appendingPathComponent("luster-bulk-\(UUID().uuidString)", isDirectory: true)
        let subA = tmpDir.appendingPathComponent("alpha/beta", isDirectory: true)
        try fm.createDirectory(at: subA, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }

        let f1 = tmpDir.appendingPathComponent("root.bin")
        let f2 = subA.appendingPathComponent("nested.bin")
        let hardlink = subA.appendingPathComponent("root-hardlink.bin")
        let symlink = tmpDir.appendingPathComponent("loop-link")
        try Data(repeating: 0x55, count: 32_768).write(to: f1)
        try Data(repeating: 0xAA, count: 16_384).write(to: f2)
        try fm.linkItem(at: f1, to: hardlink)
        try fm.createSymbolicLink(at: symlink, withDestinationURL: tmpDir) // symlink loop must NOT be followed!

        let bulkSerial = DarwinFastWalker.sizeOfItem(at: tmpDir, maxEntries: 10_000, maxDepth: 10, allowParallel: false)
        let bulkParallel = DarwinFastWalker.sizeOfItem(at: tmpDir, maxEntries: 10_000, maxDepth: 10, allowParallel: true)
        let fts = DarwinFastWalker.fallbackFTSSize(at: tmpDir, maxEntries: 10_000, maxDepth: 10)

        #expect(bulkSerial.bytes == fts.bytes)
        #expect(bulkParallel.bytes == fts.bytes)
        #expect(bulkParallel.bytes >= 49_152)
        #expect(bulkParallel.count == 2) // 2 unique files (hardlink deduplicated, symlink ignored)
        #expect(bulkParallel.truncated == false)

        let largeHits = DarwinFastWalker.findLargeFiles(at: tmpDir, minBytes: 20_000, includeHidden: false)
        #expect(largeHits.count == 1)
        #expect(largeHits[0].name == "root.bin")
    }

    @Test("Benchmark: parallel getattrlistbulk vs fts_open, large-file scan, & libproc latency")
    func performanceBenchmarkReport() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let target = home.appendingPathComponent("projects", isDirectory: true)
        if FileManager.default.fileExists(atPath: target.path) {
            // Warm VFS metadata cache first for a fair apples-to-apples comparison
            _ = DarwinFastWalker.sizeOfItem(at: target, maxEntries: 500_000, maxDepth: 8, allowParallel: true)

            let tFts = CFAbsoluteTimeGetCurrent()
            let fts = DarwinFastWalker.fallbackFTSSize(at: target, maxEntries: 500_000, maxDepth: 8)
            let ftsMs = (CFAbsoluteTimeGetCurrent() - tFts) * 1000.0

            let tBulk = CFAbsoluteTimeGetCurrent()
            let bulk = DarwinFastWalker.sizeOfItem(at: target, maxEntries: 500_000, maxDepth: 8, allowParallel: true)
            let bulkMs = (CFAbsoluteTimeGetCurrent() - tBulk) * 1000.0

            print(String(format: "[Luster Bench] ~/projects (warm): parallel getattrlistbulk=%.1fms (%d files, %lld B) vs fts_open=%.1fms (%d files, %lld B) -> %.2fx speedup", bulkMs, bulk.count, bulk.bytes, ftsMs, fts.count, fts.bytes, ftsMs / max(0.1, bulkMs)))
            #expect(bulk.bytes > 0)
            #expect(abs(bulk.bytes - fts.bytes) <= max(1_048_576, fts.bytes / 100))
        }

        let tLarge = CFAbsoluteTimeGetCurrent()
        let large = DarwinFastWalker.findLargeFiles(at: home, minBytes: 50_000_000, includeHidden: false, maxDepth: 6, maxEntries: 100_000, limit: 30)
        let largeMs = (CFAbsoluteTimeGetCurrent() - tLarge) * 1000.0
        print(String(format: "[Luster Bench] findLargeFiles(~): %.1fms (%d files >= 50 MB)", largeMs, large.count))

        let tel = SystemTelemetry()
        tel.primeBaselines()
        usleep(30_000)
        let tLib = CFAbsoluteTimeGetCurrent()
        let procs = tel.readTopProcesses(limit: 10, sortBy: .cpu)
        let libprocMs = (CFAbsoluteTimeGetCurrent() - tLib) * 1000.0
        print(String(format: "[Luster Bench] libproc readTopProcesses: %.2fms (%d processes, zero /bin/ps fork)", libprocMs, procs.count))
        #expect(!procs.isEmpty)
    }

    @Test("Hardlinks are deduplicated and sparse files report 0 physical blocks")
    func hardlinkAndSparseSizing() throws {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory
            .appendingPathComponent("luster-scan-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }

        let payload = Data(repeating: 0xAB, count: 65_536)
        let original = tmpDir.appendingPathComponent("payload.bin")
        let hardlink = tmpDir.appendingPathComponent("payload-hardlink.bin")
        try payload.write(to: original)
        try fm.linkItem(at: original, to: hardlink)

        let singleSize = SystemScanner.sizeOfItem(at: original).bytes
        let combinedSize = SystemScanner.sizeOfItem(at: tmpDir).bytes
        #expect(singleSize >= 65_536)
        #expect(combinedSize == singleSize)

        let sparseURL = tmpDir.appendingPathComponent("sparse.img")
        let fd = open(sparseURL.path, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
        #expect(fd >= 0)
        if fd >= 0 {
            _ = ftruncate(fd, 10 * 1024 * 1024)
            close(fd)
        }
        #expect(SystemScanner.sizeOfItem(at: sparseURL).bytes == 0)
    }

    @Test("Clean engine refuses protected roots, supports Undo restore, and matches exclusions")
    func cleanSafetyUndoAndExclusions() throws {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path

        let dangerous = CleanableItem(
            name: "Saved Application State Root",
            path: home + "/Library/Saved Application State",
            sizeBytes: 5_000_000,
            category: .mailAndQuickLook,
            isDirectory: true,
            isSelected: true
        )
        let refused = SystemScanner.cleanItems([dangerous], moveToTrashOnly: false)
        #expect(refused.cleanedCount == 0)
        #expect(!refused.errors.isEmpty)

        // Exclusion matching exact & child paths
        let exclusions: Set<String> = ["/Users/test/Library/Caches/KeepMe"]
        #expect(SystemScanner.isExcluded("/Users/test/Library/Caches/KeepMe", excludedPaths: exclusions))
        #expect(SystemScanner.isExcluded("/Users/test/Library/Caches/KeepMe/subfile", excludedPaths: exclusions))
        #expect(!SystemScanner.isExcluded("/Users/test/Library/Caches/Other", excludedPaths: exclusions))

        // Undo restore round-trip on a simulated trashed entry
        let tmpDir = fm.temporaryDirectory
            .appendingPathComponent("luster-undo-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }

        let trashedSim = tmpDir.appendingPathComponent("in-trash.txt")
        let originalTarget = tmpDir.appendingPathComponent("restored/original.txt")
        try Data("hello luster".utf8).write(to: trashedSim)

        let restored = SystemScanner.restoreTrashedEntries([
            TrashedEntry(originalPath: originalTarget.path, trashedPath: trashedSim.path, sizeBytes: 12)
        ])
        #expect(restored.restoredCount == 1)
        #expect(restored.errors.isEmpty)
        #expect(fm.fileExists(atPath: originalTarget.path))
    }

    @Test("Protected cache rules, dev exclusions, and running app detection")
    func cacheSafetyHeuristics() {
        #expect(SystemScanner.isProtectedCache("com.apple.CloudKit"))
        #expect(SystemScanner.isProtectedCache("SiriTTS"))
        #expect(SystemScanner.isProtectedCache("GeoServices"))
        #expect(SystemScanner.isProtectedCache("com.apple.intelligenceflow.intelligenceflowd"))
        #expect(!SystemScanner.isProtectedCache("com.spotify.client"))

        #expect(SystemScanner.devCacheExclusions.contains("CocoaPods"))
        #expect(SystemScanner.devCacheExclusions.contains("Homebrew"))

        let runningIDs: Set<String> = ["com.spotify.client", "com.google.chrome"]
        let runningNames: Set<String> = ["spotify", "google chrome"]
        #expect(SystemScanner.isCacheForRunningApp(cacheFolderName: "com.spotify.client", runningBundleIDs: runningIDs, runningAppNames: runningNames))
        #expect(SystemScanner.isCacheForRunningApp(cacheFolderName: "com.spotify.client.ShipIt", runningBundleIDs: runningIDs, runningAppNames: runningNames))
        #expect(!SystemScanner.isCacheForRunningApp(cacheFolderName: "com.example.closedapp", runningBundleIDs: runningIDs, runningAppNames: runningNames))
    }

    @Test("Smart Care scans Crash Reports and reads friendly device names for opt-in iOS Backups")
    func crashReportsAndIOSBackupsScanners() async throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("luster-sc-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tmp) }

        // 1. Crash Reports (root + Retired)
        let diag = tmp.appendingPathComponent("DiagnosticReports", isDirectory: true)
        let retired = diag.appendingPathComponent("Retired", isDirectory: true)
        try fm.createDirectory(at: retired, withIntermediateDirectories: true)
        try Data(repeating: 0x41, count: 16_384).write(to: diag.appendingPathComponent("AppCrash-2026.ips"))
        try Data(repeating: 0x42, count: 12_288).write(to: retired.appendingPathComponent("OldHang.hang"))
        try Data(repeating: 0x43, count: 16_384).write(to: diag.appendingPathComponent("notes.txt")) // ignored ext

        let crashes = await SystemScanner.scanCrashReports(in: diag)
        #expect(crashes.count == 2)
        #expect(crashes.allSatisfy { $0.category == .crashReports && $0.isSelected == true && !$0.isDirectory })
        #expect(crashes.contains { $0.name == "AppCrash-2026.ips" })
        #expect(crashes.contains { $0.name == "OldHang.hang" })

        // 2. iOS Backup with Info.plist
        let backupRoot = tmp.appendingPathComponent("Backup", isDirectory: true)
        let deviceDir = backupRoot.appendingPathComponent("00008130-001C559A1122001E", isDirectory: true)
        try fm.createDirectory(at: deviceDir, withIntermediateDirectories: true)
        try Data(repeating: 0x55, count: 1_500_000).write(to: deviceDir.appendingPathComponent("Manifest.db"))
        let plistDict: [String: Any] = [
            "Display Name": "Astra iPhone",
            "Product Version": "18.2",
            "Last Backup Date": Date(timeIntervalSince1970: 1_735_000_000)
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        try plistData.write(to: deviceDir.appendingPathComponent("Info.plist"))

        let backups = await SystemScanner.scanIOSBackups(in: backupRoot)
        #expect(backups.count == 1)
        #expect(backups[0].category == .iosBackups)
        #expect(backups[0].name == "Astra iPhone · iOS 18.2")
        #expect(backups[0].isSelected == false) // Strictly opt-in
        #expect(backups[0].sizeBytes >= 1_000_000)
    }
}

@Suite("Live Monitor Ports & Process Safety")
struct TelemetryPortsAndSafetyTests {
    @Test("Darwin libproc readListeningPorts detects an active in-process TCP listener")
    func libprocListeningPortDetection() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        #expect(fd >= 0)
        guard fd >= 0 else { return }
        defer { close(fd) }

        var opt: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &opt, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(0).bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        #expect(bindRes == 0)
        #expect(listen(fd, 1) == 0)

        var boundAddr = sockaddr_in()
        var boundLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameRes = withUnsafeMutablePointer(to: &boundAddr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                getsockname(fd, sockPtr, &boundLen)
            }
        }
        #expect(nameRes == 0)
        let ephemeralPort = UInt16(bigEndian: boundAddr.sin_port)
        #expect(ephemeralPort > 0)

        let tel = SystemTelemetry()
        let t0 = CFAbsoluteTimeGetCurrent()
        let ports = tel.readListeningPorts()
        let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        print(String(format: "[Luster Bench] libproc readListeningPorts: %.2fms (%d active user listeners, zero lsof fork)", ms, ports.count))

        let selfPID = getpid()
        let hit = try #require(ports.first { $0.pid == selfPID && $0.port == ephemeralPort })
        #expect(hit.bindAddress == "127.0.0.1")
        #expect(hit.displayBind == "localhost")
        #expect(hit.isExposedToNetwork == false)
        #expect(hit.copyableEndpoint == "localhost:\(ephemeralPort)")
        #expect(hit.canTerminate == false) // Luster protects its own PID
    }

    @Test("System process termination guards and ListeningPortSnapshot helpers")
    func processGuardsAndPortClassification() {
        let selfPID = getpid()
        #expect(SystemTelemetry.isProtectedProcess(pid: 1, name: "launchd", executablePath: "/sbin/launchd"))
        #expect(SystemTelemetry.isProtectedProcess(pid: selfPID, name: "Luster", executablePath: nil))
        #expect(SystemTelemetry.isProtectedProcess(pid: 420, name: "WindowServer", executablePath: nil))
        #expect(SystemTelemetry.isProtectedProcess(pid: 421, name: "Finder", executablePath: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder"))
        #expect(SystemTelemetry.isProtectedProcess(pid: 422, name: "Dock", executablePath: nil))
        #expect(SystemTelemetry.isProtectedProcess(pid: 423, name: "customhelper", executablePath: "/usr/libexec/customhelper"))

        #expect(!SystemTelemetry.isProtectedProcess(pid: 99_991, name: "node", executablePath: "/opt/homebrew/bin/node"))
        #expect(!SystemTelemetry.isProtectedProcess(pid: 99_992, name: "python3", executablePath: "/usr/local/bin/python3"))
        #expect(!SystemTelemetry.isProtectedProcess(pid: 99_993, name: "ollama", executablePath: "/opt/homebrew/bin/ollama"))

        let lanVite = ListeningPortSnapshot(port: 5173, pid: 12345, processName: "node", bindAddress: "0.0.0.0")
        #expect(lanVite.isExposedToNetwork == true)
        #expect(lanVite.displayBind == "0.0.0.0 (LAN)")
        #expect(lanVite.serviceHint == "Vite")

        let localOllama = ListeningPortSnapshot(port: 11434, pid: 12346, processName: "ollama", bindAddress: "127.0.0.1")
        #expect(localOllama.isExposedToNetwork == false)
        #expect(localOllama.displayBind == "localhost")
        #expect(localOllama.serviceHint == "Ollama")
    }

    @Test("Space Lens walks deep hierarchies accurately without truncation and protects macOS roots from trash")
    func spaceLensDeepHierarchyAndProtectedRootGuards() async throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("luster-deep-\(UUID().uuidString)", isDirectory: true)
        var cursor = tmp.appendingPathComponent("deep-root", isDirectory: true)
        for level in 1...16 {
            cursor = cursor.appendingPathComponent("lvl\(level)", isDirectory: true)
        }
        try fm.createDirectory(at: cursor, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }

        let deepFile = cursor.appendingPathComponent("payload.bin")
        try Data(repeating: 0x3C, count: 65_536).write(to: deepFile)

        let scan = await SystemScanner.scanDirectorySpace(at: tmp, includeHidden: true)
        let node = try #require(scan.nodes.first { $0.name == "deep-root" })
        #expect(node.sizeBytes >= 65_536)
        #expect(node.isApproximate == false)

        // Protected macOS & user root guard
        let home = fm.homeDirectoryForCurrentUser.path
        for protected in ["/", "/System", "/System/Library", "/Applications", "/Users", "/opt", "/private", "/usr", home, home + "/Library", home + "/Downloads"] {
            #expect(SystemScanner.isProtectedRootPath(protected))
        }
        #expect(!SystemScanner.isProtectedRootPath(deepFile.path))

        let refused = SystemScanner.trashPaths([(path: "/Applications", sizeBytes: 100), (path: home + "/Library", sizeBytes: 100)])
        #expect(refused.cleanedCount == 0)
        #expect(refused.errors.count == 2)
    }

    @Test("Benchmark: Space Lens exact scan of Home (~) and Macintosh HD (/) without APFS double-counting")
    func spaceLensLiveBenchmarkHomeAndMacintoshHD() async {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let tHome = CFAbsoluteTimeGetCurrent()
        let homeScan = await SystemScanner.scanDirectorySpace(at: home, includeHidden: true)
        let homeMs = (CFAbsoluteTimeGetCurrent() - tHome) * 1000.0
        let homeApproxCount = homeScan.nodes.filter(\.isApproximate).count
        let topHome = homeScan.nodes.prefix(5).map { "\($0.name)=\(ByteFormat.string($0.sizeBytes, approximate: $0.isApproximate))" }.joined(separator: ", ")
        print(String(format: "[Luster Bench] Space Lens Home (~): %.0fms | total=%@ | approx=%d | top: %@", homeMs, ByteFormat.string(homeScan.totalBytes), homeApproxCount, topHome))

        let root = URL(fileURLWithPath: "/", isDirectory: true)
        let tRoot = CFAbsoluteTimeGetCurrent()
        let rootScan = await SystemScanner.scanDirectorySpace(at: root, includeHidden: false)
        let rootMs = (CFAbsoluteTimeGetCurrent() - tRoot) * 1000.0
        let rootApproxCount = rootScan.nodes.filter(\.isApproximate).count
        let topRoot = rootScan.nodes.prefix(7).map { "\($0.name)=\(ByteFormat.string($0.sizeBytes, approximate: $0.isApproximate))" }.joined(separator: ", ")
        print(String(format: "[Luster Bench] Space Lens Macintosh HD (/): %.0fms | total=%@ | approx=%d | top: %@", rootMs, ByteFormat.string(rootScan.totalBytes), rootApproxCount, topRoot))

        #expect(homeScan.totalBytes > 0)
        #expect(rootScan.totalBytes >= homeScan.totalBytes)
        #expect(!rootScan.nodes.contains { $0.name == "Volumes" || $0.name == "dev" })
        // Verify /System does NOT double-count /System/Volumes/Data (should stay < 60 GB)
        if let sysNode = rootScan.nodes.first(where: { $0.name == "System" }) {
            #expect(sysNode.sizeBytes < 60_000_000_000)
        }
    }

    @Test("Smart Care auto-refresh honors stale-on-focus, intervals, manual edit lock, legacy JSON, and relative timestamps")
    @MainActor
    func smartCareAutoRefreshAndFreshness() throws {
        let store = CleanupStore()
        let now = Date()
        store.hasScannedSmartCare = true
        store.lastSmartCareScanAt = now.addingTimeInterval(-10 * 60) // 10 min ago

        // Fresh (< 15m): never triggers
        #expect(store.shouldAutoRefreshSmartCare(mode: .onFocus, now: now, isOnFocusTrigger: true) == false)
        #expect(store.shouldAutoRefreshSmartCare(mode: .every30Min, now: now, isOnFocusTrigger: false) == false)

        // 20 min ago: triggers .onFocus ONLY on focus trigger (never background tick), not yet .every30Min
        store.lastSmartCareScanAt = now.addingTimeInterval(-20 * 60)
        #expect(store.shouldAutoRefreshSmartCare(mode: .onFocus, now: now, isOnFocusTrigger: false) == false)
        #expect(store.shouldAutoRefreshSmartCare(mode: .onFocus, now: now, isOnFocusTrigger: true) == true)
        #expect(store.shouldAutoRefreshSmartCare(mode: .every30Min, now: now, isOnFocusTrigger: false) == false)
        #expect(store.shouldAutoRefreshSmartCare(mode: .manual, now: now, isOnFocusTrigger: true) == false)

        // 35 min ago: triggers .every30Min even on background tick, not yet .every60Min
        store.lastSmartCareScanAt = now.addingTimeInterval(-35 * 60)
        #expect(store.shouldAutoRefreshSmartCare(mode: .every30Min, now: now, isOnFocusTrigger: false) == true)
        #expect(store.shouldAutoRefreshSmartCare(mode: .every60Min, now: now, isOnFocusTrigger: false) == false)

        // 65 min ago: triggers .every60Min
        store.lastSmartCareScanAt = now.addingTimeInterval(-65 * 60)
        #expect(store.shouldAutoRefreshSmartCare(mode: .every60Min, now: now, isOnFocusTrigger: false) == true)

        // Manual checkbox edits block auto-refresh until safe defaults or rescan resets them
        store.deselectAll(inDev: false)
        #expect(store.hasManualSmartCareEdits == true)
        #expect(store.shouldAutoRefreshSmartCare(mode: .onFocus, now: now, isOnFocusTrigger: true) == false)
        #expect(store.shouldAutoRefreshSmartCare(mode: .every30Min, now: now, isOnFocusTrigger: false) == false)
        store.selectRecommended(inDev: false)
        #expect(store.hasManualSmartCareEdits == false)
        #expect(store.shouldAutoRefreshSmartCare(mode: .onFocus, now: now, isOnFocusTrigger: true) == true)

        // Legacy JSON without smartCareAutoRefresh defaults cleanly to .onFocus
        let legacyJSON = #"{"moveToTrashOnly": true, "soundEnabled": false}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(LusterPreferences.self, from: legacyJSON)
        #expect(decoded.smartCareAutoRefresh == .onFocus)

        // Relative freshness strings
        #expect(ByteFormat.relativeUpdated(since: now.addingTimeInterval(-20), now: now) == "just now")
        #expect(ByteFormat.relativeUpdated(since: now.addingTimeInterval(-12 * 60), now: now) == "12m ago")
        #expect(ByteFormat.relativeUpdated(since: now.addingTimeInterval(-135 * 60), now: now) == "2h ago")
        #expect(ByteFormat.relativeUpdated(since: now.addingTimeInterval(-50 * 3600), now: now) == "2d ago")
    }
}
