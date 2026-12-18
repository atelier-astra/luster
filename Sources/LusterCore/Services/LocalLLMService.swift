import Foundation

/// Surgical inspector and safe cleaner for local LLM weights & dead downloads across macOS:
/// - **Ollama** (`~/.ollama/models` / `$OLLAMA_MODELS`): parses OCI manifests + blob graphs to detect
///   dead unreferenced orphan blobs, interrupted `*-partial` downloads, and installed models with exact sizes.
/// - **HuggingFace Hub / MLX** (`~/.cache/huggingface/hub` / `$HF_HOME/hub`): detects dead `.incomplete`
///   downloads and individual `models--org--repo` caches with APFS-exact sizing and idle age.
/// - **LM Studio** (`~/.lmstudio/models`, `~/.cache/lm-studio/models`): detects dead `.part`/`.tmp`/`.download`
///   fragments and individual GGUF/MLX model repositories.
/// - **Jan & GPT4All** (`~/Library/Application Support/Jan/data/models`, `~/Library/Application Support/nomic.ai/GPT4All`).
///
/// Safety guarantees:
/// - Active downloads modified within the last 10 minutes are NEVER flagged as dead/partial.
/// - Unreferenced Ollama blobs are ONLY flagged when `manifests/` was cleanly traversed without errors.
/// - Removing an Ollama model tries official `ollama rm <ref>` first; offline fallback deletes only
///   blobs exclusively owned by that model (never shared base layers).
public enum LocalLLMService {
    /// Models untouched for at least this many days are tagged as `.staleModel` for opt-in review.
    public static let staleThresholdDays = 45
    /// Guard window so an in-progress pull/download is never treated as dead partial junk.
    private static let activeDownloadGraceSeconds: TimeInterval = 600 // 10 minutes
    private static let partialExtensions: Set<String> = ["incomplete", "part", "partial", "tmp", "download"]

    public static func inspectAll(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        excludedPaths: Set<String> = [],
        now: Date = Date()
    ) -> LocalLLMOverview {
        let env = ProcessInfo.processInfo.environment
        var items: [LocalLLMItem] = []
        var providers = Set<LocalLLMProvider>()

        // 1. Ollama
        let ollamaDir: URL = if let custom = env["OLLAMA_MODELS"], !custom.isEmpty {
            URL(fileURLWithPath: custom, isDirectory: true)
        } else {
            home.appendingPathComponent(".ollama/models", isDirectory: true)
        }
        let ollamaItems = scanOllama(modelsDir: ollamaDir, now: now)
        if !ollamaItems.isEmpty {
            providers.insert(.ollama)
            items.append(contentsOf: ollamaItems)
        }

        // 2. HuggingFace Hub / MLX
        let hfHubDir: URL = if let custom = env["HUGGINGFACE_HUB_CACHE"], !custom.isEmpty {
            URL(fileURLWithPath: custom, isDirectory: true)
        } else if let hfHome = env["HF_HOME"], !hfHome.isEmpty {
            URL(fileURLWithPath: hfHome, isDirectory: true).appendingPathComponent("hub", isDirectory: true)
        } else {
            home.appendingPathComponent(".cache/huggingface/hub", isDirectory: true)
        }
        let hfItems = scanHuggingFaceHub(hubDir: hfHubDir, now: now)
        if !hfItems.isEmpty {
            providers.insert(.huggingFace)
            items.append(contentsOf: hfItems)
        }

        // 3. LM Studio
        let lmRoots = [
            home.appendingPathComponent(".lmstudio/models", isDirectory: true),
            home.appendingPathComponent(".cache/lm-studio/models", isDirectory: true)
        ]
        let lmItems = scanLMStudio(roots: lmRoots, now: now)
        if !lmItems.isEmpty {
            providers.insert(.lmStudio)
            items.append(contentsOf: lmItems)
        }

        // 4. Jan & GPT4All
        let janDir = home.appendingPathComponent("Library/Application Support/Jan/data/models", isDirectory: true)
        let janItems = scanGenericGGUFDirectory(root: janDir, provider: .jan, now: now)
        if !janItems.isEmpty {
            providers.insert(.jan)
            items.append(contentsOf: janItems)
        }

        let gpt4AllDir = home.appendingPathComponent("Library/Application Support/nomic.ai/GPT4All", isDirectory: true)
        let gpt4AllItems = scanGenericGGUFDirectory(root: gpt4AllDir, provider: .gpt4All, now: now)
        if !gpt4AllItems.isEmpty {
            providers.insert(.gpt4All)
            items.append(contentsOf: gpt4AllItems)
        }

        let visible = items
            .filter { !SystemScanner.isExcluded($0.path, excludedPaths: excludedPaths) }
            .sorted { lhs, rhs in
                if lhs.health.isDeadJunk != rhs.health.isDeadJunk {
                    return lhs.health.isDeadJunk && !rhs.health.isDeadJunk
                }
                if lhs.health == .staleModel && rhs.health != .staleModel { return true }
                if rhs.health == .staleModel && lhs.health != .staleModel { return false }
                return lhs.sizeBytes > rhs.sizeBytes
            }

        let orderedProviders = LocalLLMProvider.allCases.filter { providers.contains($0) }
        return LocalLLMOverview(items: visible, detectedProviders: orderedProviders)
    }

    // MARK: - 1. Ollama Manifest & Orphan Blob Graph Scanner

    public static func scanOllama(modelsDir: URL, now: Date = Date(), enforceGraceWindow: Bool = true) -> [LocalLLMItem] {
        let fm = FileManager.default
        let manifestsDir = modelsDir.appendingPathComponent("manifests", isDirectory: true)
        let blobsDir = modelsDir.appendingPathComponent("blobs", isDirectory: true)
        guard fm.fileExists(atPath: blobsDir.path) || fm.fileExists(atPath: manifestsDir.path) else {
            return []
        }

        var items: [LocalLLMItem] = []
        var referencedBlobs = Set<String>()
        var manifestsTraversedCleanly = true

        // Walk manifests/<registry>/<namespace>/<model>/<tag>
        let canonicalManifestsDir = manifestsDir.resolvingSymlinksInPath().standardizedFileURL
        if fm.fileExists(atPath: canonicalManifestsDir.path) {
            if let enumerator = fm.enumerator(
                at: canonicalManifestsDir,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) {
                let baseCount = canonicalManifestsDir.pathComponents.count
                for case let fileURL as URL in enumerator {
                    guard let rv = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                          rv.isRegularFile == true
                    else { continue }

                    guard let data = try? Data(contentsOf: fileURL),
                          let parsed = parseOllamaManifest(data: data)
                    else {
                        // If a manifest can't be parsed, don't risk falsely marking its blobs as orphans.
                        manifestsTraversedCleanly = false
                        continue
                    }

                    var modelBytes: Int64 = 0
                    var missingBlobs = 0
                    for blobName in parsed.blobFileNames {
                        referencedBlobs.insert(blobName)
                        let blobURL = blobsDir.appendingPathComponent(blobName)
                        let sz = DarwinFastWalker.sizeOfItem(at: blobURL, maxEntries: 1, maxDepth: 0).bytes
                        if sz > 0 {
                            modelBytes += sz
                        } else if !fm.fileExists(atPath: blobURL.path) {
                            missingBlobs += 1
                        }
                    }
                    if modelBytes == 0 {
                        modelBytes = parsed.declaredSizeBytes
                    }

                    let canonicalFile = fileURL.resolvingSymlinksInPath().standardizedFileURL
                    let relComponents = canonicalFile.pathComponents.dropFirst(baseCount)
                    let modelRef = formatOllamaModelRef(Array(relComponents))
                    let modDate = rv.contentModificationDate
                    let idle = idleDaysCount(from: modDate, now: now)
                    let health: LocalLLMHealthState = (idle ?? 0) >= staleThresholdDays ? .staleModel : .activeModel
                    let detailPrefix = missingBlobs > 0 ? "Incomplete blobs · " : ""
                    let idleSuffix = idle.map { "Idle \($0)d" } ?? "Ollama model"

                    items.append(
                        LocalLLMItem(
                            id: "ollama:model:\(modelRef)",
                            provider: .ollama,
                            name: modelRef,
                            detail: "\(detailPrefix)\(idleSuffix) · \(parsed.blobFileNames.count) layers",
                            path: fileURL.path,
                            ollamaModelRef: modelRef,
                            sizeBytes: modelBytes,
                            modifiedAt: modDate,
                            idleDays: idle,
                            health: health,
                            isDirectory: false
                        )
                    )
                }
            } else {
                manifestsTraversedCleanly = false
            }
        } else {
            manifestsTraversedCleanly = false
        }

        // Scan blobs/ for interrupted *-partial files and unreferenced dead orphan blobs
        if let blobFiles = try? fm.contentsOfDirectory(
            at: blobsDir,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            for blobURL in blobFiles {
                guard let rv = try? blobURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                      rv.isRegularFile == true
                else { continue }

                let filename = blobURL.lastPathComponent
                let modDate = rv.contentModificationDate
                if enforceGraceWindow, let modDate, now.timeIntervalSince(modDate) < activeDownloadGraceSeconds {
                    continue // Never touch an in-progress `ollama pull`
                }

                let sizeBytes = DarwinFastWalker.sizeOfItem(at: blobURL, maxEntries: 1, maxDepth: 0).bytes
                guard sizeBytes >= 1_000_000 else { continue }

                let lower = filename.lowercased()
                let isPartial = lower.contains("-partial") || partialExtensions.contains(blobURL.pathExtension.lowercased())
                if isPartial {
                    items.append(
                        LocalLLMItem(
                            id: "ollama:partial:\(blobURL.path)",
                            provider: .ollama,
                            name: "Interrupted Ollama Pull (\(shortHashLabel(filename)))",
                            detail: "Dead partial download · safe to remove",
                            path: blobURL.path,
                            sizeBytes: sizeBytes,
                            modifiedAt: modDate,
                            idleDays: idleDaysCount(from: modDate, now: now),
                            health: .deadPartial,
                            isDirectory: false
                        )
                    )
                } else if manifestsTraversedCleanly && filename.hasPrefix("sha256-") && !referencedBlobs.contains(filename) {
                    items.append(
                        LocalLLMItem(
                            id: "ollama:orphan:\(blobURL.path)",
                            provider: .ollama,
                            name: "Orphaned Ollama Blob (\(shortHashLabel(filename)))",
                            detail: "Unreferenced by any model manifest · safe to remove",
                            path: blobURL.path,
                            sizeBytes: sizeBytes,
                            modifiedAt: modDate,
                            idleDays: idleDaysCount(from: modDate, now: now),
                            health: .deadOrphanBlob,
                            isDirectory: false
                        )
                    )
                }
            }
        }

        return items
    }

    public static func parseOllamaManifest(data: Data) -> (blobFileNames: [String], declaredSizeBytes: Int64)? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        var blobs: [String] = []
        var totalSize: Int64 = 0

        if let config = root["config"] as? [String: Any],
           let digest = config["digest"] as? String
        {
            blobs.append(digest.replacingOccurrences(of: ":", with: "-"))
            totalSize += (config["size"] as? NSNumber)?.int64Value ?? 0
        }
        if let layers = root["layers"] as? [[String: Any]] {
            for layer in layers {
                if let digest = layer["digest"] as? String {
                    blobs.append(digest.replacingOccurrences(of: ":", with: "-"))
                }
                totalSize += (layer["size"] as? NSNumber)?.int64Value ?? 0
            }
        }
        guard !blobs.isEmpty else { return nil }
        return (blobs, totalSize)
    }

    public static func formatOllamaModelRef(_ components: [String]) -> String {
        // Standard path: ["registry.ollama.ai", "library", "llama3.2", "latest"] -> "llama3.2:latest"
        // Third-party:   ["hf.co", "mlx-community", "qwen", "q4"] -> "hf.co/mlx-community/qwen:q4"
        guard components.count >= 2 else { return components.joined(separator: "/") }
        let tag = components.last ?? "latest"
        let prefix = Array(components.dropLast())
        if prefix.count == 3 && prefix[0] == "registry.ollama.ai" && prefix[1] == "library" {
            return "\(prefix[2]):\(tag)"
        }
        if prefix.count == 3 && prefix[0] == "registry.ollama.ai" {
            return "\(prefix[1])/\(prefix[2]):\(tag)"
        }
        return "\(prefix.joined(separator: "/")):\(tag)"
    }

    // MARK: - 2. HuggingFace Hub / MLX Scanner

    public static func scanHuggingFaceHub(hubDir: URL, now: Date = Date(), enforceGraceWindow: Bool = true) -> [LocalLLMItem] {
        let fm = FileManager.default
        guard let repos = try? fm.contentsOfDirectory(
            at: hubDir,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [LocalLLMItem] = []
        for repoURL in repos {
            let folderName = repoURL.lastPathComponent
            guard folderName.hasPrefix("models--") || folderName.hasPrefix("datasets--") else { continue }
            guard let rv = try? repoURL.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]),
                  rv.isDirectory == true
            else { continue }

            let displayName = parseHuggingFaceRepoName(folderName)
            var incompleteBytes: Int64 = 0

            // Detect dead `.incomplete` blobs inside repo/blobs/
            let blobsURL = repoURL.appendingPathComponent("blobs", isDirectory: true)
            if let blobFiles = try? fm.contentsOfDirectory(
                at: blobsURL,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) {
                for blob in blobFiles where blob.pathExtension.lowercased() == "incomplete" {
                    let bRV = try? blob.resourceValues(forKeys: [.contentModificationDateKey])
                    let bMod = bRV?.contentModificationDate
                    if enforceGraceWindow, let bMod, now.timeIntervalSince(bMod) < activeDownloadGraceSeconds {
                        continue
                    }
                    let bSize = DarwinFastWalker.sizeOfItem(at: blob, maxEntries: 1, maxDepth: 0).bytes
                    guard bSize >= 1_000_000 else { continue }
                    incompleteBytes += bSize
                    items.append(
                        LocalLLMItem(
                            id: "hf:incomplete:\(blob.path)",
                            provider: .huggingFace,
                            name: "Incomplete Download · \(displayName)",
                            detail: "Dead .incomplete blob · safe to remove",
                            path: blob.path,
                            sizeBytes: bSize,
                            modifiedAt: bMod,
                            idleDays: idleDaysCount(from: bMod, now: now),
                            health: .deadPartial,
                            isDirectory: false
                        )
                    )
                }
            }

            let totalSize = DarwinFastWalker.sizeOfItem(at: repoURL, maxEntries: 25_000, maxDepth: 6).bytes
            let modelSize = max(0, totalSize - incompleteBytes)
            guard modelSize >= 10_000_000 else { continue }

            let modDate = latestModificationDate(in: repoURL) ?? rv.contentModificationDate
            let idle = idleDaysCount(from: modDate, now: now)
            let health: LocalLLMHealthState = (idle ?? 0) >= staleThresholdDays ? .staleModel : .activeModel
            let kindTag = folderName.hasPrefix("datasets--") ? "Dataset" : "HF / MLX"
            let idleLabel = idle.map { "Idle \($0)d" } ?? kindTag

            items.append(
                LocalLLMItem(
                    id: "hf:repo:\(repoURL.path)",
                    provider: .huggingFace,
                    name: displayName,
                    detail: "\(kindTag) · \(idleLabel)",
                    path: repoURL.path,
                    sizeBytes: modelSize,
                    modifiedAt: modDate,
                    idleDays: idle,
                    health: health,
                    isDirectory: true
                )
            )
        }
        return items
    }

    public static func parseHuggingFaceRepoName(_ folderName: String) -> String {
        let stripped: String
        if folderName.hasPrefix("models--") {
            stripped = String(folderName.dropFirst("models--".count))
        } else if folderName.hasPrefix("datasets--") {
            stripped = String(folderName.dropFirst("datasets--".count))
        } else {
            stripped = folderName
        }
        return stripped.replacingOccurrences(of: "--", with: "/")
    }

    // MARK: - 3. LM Studio & Generic GGUF Scanners

    public static func scanLMStudio(roots: [URL], now: Date = Date(), enforceGraceWindow: Bool = true) -> [LocalLLMItem] {
        let fm = FileManager.default
        var seenCanonical = Set<String>()
        var items: [LocalLLMItem] = []

        for root in roots {
            guard fm.fileExists(atPath: root.path) else { continue }
            let canon = root.resolvingSymlinksInPath().standardizedFileURL.path
            guard seenCanonical.insert(canon).inserted else { continue }

            // LM Studio layout: models/<publisher>/<model-repo>/*.gguf (or MLX safetensors)
            guard let publishers = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for pubURL in publishers {
                guard let pubRV = try? pubURL.resourceValues(forKeys: [.isDirectoryKey]),
                      pubRV.isDirectory == true
                else { continue }

                guard let repos = try? fm.contentsOfDirectory(
                    at: pubURL,
                    includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for repoURL in repos {
                    let rRV = try? repoURL.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
                    let label = "\(pubURL.lastPathComponent)/\(repoURL.lastPathComponent)"

                    if rRV?.isDirectory == true {
                        // Scan for dead partial downloads inside this model folder
                        var partialBytes: Int64 = 0
                        if let children = try? fm.contentsOfDirectory(
                            at: repoURL,
                            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
                            options: [.skipsHiddenFiles]
                        ) {
                            for f in children where partialExtensions.contains(f.pathExtension.lowercased()) {
                                let fRV = try? f.resourceValues(forKeys: [.contentModificationDateKey])
                                if enforceGraceWindow, let d = fRV?.contentModificationDate, now.timeIntervalSince(d) < activeDownloadGraceSeconds {
                                    continue
                                }
                                let fSize = DarwinFastWalker.sizeOfItem(at: f, maxEntries: 1, maxDepth: 0).bytes
                                guard fSize >= 1_000_000 else { continue }
                                partialBytes += fSize
                                items.append(
                                    LocalLLMItem(
                                        id: "lmstudio:partial:\(f.path)",
                                        provider: .lmStudio,
                                        name: "Partial Download · \(f.lastPathComponent)",
                                        detail: "LM Studio dead partial · safe to remove",
                                        path: f.path,
                                        sizeBytes: fSize,
                                        modifiedAt: fRV?.contentModificationDate,
                                        idleDays: idleDaysCount(from: fRV?.contentModificationDate, now: now),
                                        health: .deadPartial,
                                        isDirectory: false
                                    )
                                )
                            }
                        }

                        let total = DarwinFastWalker.sizeOfItem(at: repoURL, maxEntries: 10_000, maxDepth: 4).bytes
                        let cleanSize = max(0, total - partialBytes)
                        guard cleanSize >= 20_000_000 else { continue }
                        let modDate = latestModificationDate(in: repoURL) ?? rRV?.contentModificationDate
                        let idle = idleDaysCount(from: modDate, now: now)
                        let health: LocalLLMHealthState = (idle ?? 0) >= staleThresholdDays ? .staleModel : .activeModel
                        items.append(
                            LocalLLMItem(
                                id: "lmstudio:repo:\(repoURL.path)",
                                provider: .lmStudio,
                                name: label,
                                detail: idle.map { "LM Studio · Idle \($0)d" } ?? "LM Studio model",
                                path: repoURL.path,
                                sizeBytes: cleanSize,
                                modifiedAt: modDate,
                                idleDays: idle,
                                health: health,
                                isDirectory: true
                            )
                        )
                    } else if repoURL.pathExtension.lowercased() == "gguf" {
                        let sz = DarwinFastWalker.sizeOfItem(at: repoURL, maxEntries: 1, maxDepth: 0).bytes
                        guard sz >= 20_000_000 else { continue }
                        let modDate = rRV?.contentModificationDate
                        let idle = idleDaysCount(from: modDate, now: now)
                        let health: LocalLLMHealthState = (idle ?? 0) >= staleThresholdDays ? .staleModel : .activeModel
                        items.append(
                            LocalLLMItem(
                                id: "lmstudio:file:\(repoURL.path)",
                                provider: .lmStudio,
                                name: label,
                                detail: idle.map { "LM Studio GGUF · Idle \($0)d" } ?? "LM Studio GGUF",
                                path: repoURL.path,
                                sizeBytes: sz,
                                modifiedAt: modDate,
                                idleDays: idle,
                                health: health,
                                isDirectory: false
                            )
                        )
                    }
                }
            }
        }
        return items
    }

    public static func scanGenericGGUFDirectory(
        root: URL,
        provider: LocalLLMProvider,
        now: Date = Date(),
        enforceGraceWindow: Bool = true
    ) -> [LocalLLMItem] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [LocalLLMItem] = []
        for child in children {
            let rv = try? child.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
            let isDir = rv?.isDirectory ?? false
            let ext = child.pathExtension.lowercased()

            if !isDir && partialExtensions.contains(ext) {
                if enforceGraceWindow, let d = rv?.contentModificationDate, now.timeIntervalSince(d) < activeDownloadGraceSeconds {
                    continue
                }
                let sz = DarwinFastWalker.sizeOfItem(at: child, maxEntries: 1, maxDepth: 0).bytes
                guard sz >= 1_000_000 else { continue }
                items.append(
                    LocalLLMItem(
                        id: "\(provider.rawValue):partial:\(child.path)",
                        provider: provider,
                        name: "Partial Download · \(child.lastPathComponent)",
                        detail: "\(provider.title) dead partial · safe to remove",
                        path: child.path,
                        sizeBytes: sz,
                        modifiedAt: rv?.contentModificationDate,
                        idleDays: idleDaysCount(from: rv?.contentModificationDate, now: now),
                        health: .deadPartial,
                        isDirectory: false
                    )
                )
            } else if isDir || ext == "gguf" || ext == "bin" || ext == "safetensors" {
                let sz = DarwinFastWalker.sizeOfItem(at: child, maxEntries: 10_000, maxDepth: 4).bytes
                guard sz >= 20_000_000 else { continue }
                let modDate = isDir ? (latestModificationDate(in: child) ?? rv?.contentModificationDate) : rv?.contentModificationDate
                let idle = idleDaysCount(from: modDate, now: now)
                let health: LocalLLMHealthState = (idle ?? 0) >= staleThresholdDays ? .staleModel : .activeModel
                items.append(
                    LocalLLMItem(
                        id: "\(provider.rawValue):model:\(child.path)",
                        provider: provider,
                        name: child.lastPathComponent,
                        detail: idle.map { "\(provider.title) · Idle \($0)d" } ?? provider.title,
                        path: child.path,
                        sizeBytes: sz,
                        modifiedAt: modDate,
                        idleDays: idle,
                        health: health,
                        isDirectory: isDir
                    )
                )
            }
        }
        return items
    }

    // MARK: - Safe Pruning & Individual Model Removal

    /// Safely removes ONLY dead partial downloads & unreferenced Ollama orphan blobs (with Undo when Trash-first).
    public static func pruneDeadFiles(
        _ items: [LocalLLMItem],
        moveToTrashOnly: Bool
    ) -> CleanExecutionResult {
        let deadOnly = items.filter(\.health.isDeadJunk)
        let cleanables = deadOnly.map {
            CleanableItem(
                name: $0.name,
                path: $0.path,
                sizeBytes: $0.sizeBytes,
                category: .aiAndContainerCaches,
                isDirectory: $0.isDirectory,
                isSelected: true
            )
        }
        return SystemScanner.cleanItems(cleanables, moveToTrashOnly: moveToTrashOnly)
    }

    /// Removes a single local LLM item. For Ollama models, runs `ollama rm <ref>` when available,
    /// falling back safely to removing the manifest + exclusively-owned blobs without touching shared layers.
    public static func removeItem(
        _ item: LocalLLMItem,
        moveToTrashOnly: Bool
    ) -> (success: Bool, message: String, result: CleanExecutionResult?) {
        if item.health.isDeadJunk {
            let res = pruneDeadFiles([item], moveToTrashOnly: moveToTrashOnly)
            if res.cleanedCount > 0 {
                return (true, "Removed \(item.name) (\(ByteFormat.string(res.totalHandledBytes)))", res)
            }
            return (false, res.errors.first ?? "Could not remove \(item.name).", res)
        }

        if item.provider == .ollama, let modelRef = item.ollamaModelRef {
            // Try official `ollama rm <modelRef>` first
            if let ollamaBin = DevToolchainService.resolveExecutable("ollama") {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: ollamaBin)
                proc.arguments = ["rm", modelRef]
                let errPipe = Pipe()
                proc.standardError = errPipe
                proc.standardOutput = Pipe()
                if (try? proc.run()) != nil {
                    proc.waitUntilExit()
                    if proc.terminationStatus == 0 {
                        let synth = CleanExecutionResult(
                            cleanedPaths: [item.path],
                            trashedEntries: [],
                            permanentBytes: item.sizeBytes,
                            movedToTrashBytes: 0,
                            cleanedCount: 1,
                            errors: []
                        )
                        return (true, "Removed Ollama model \(modelRef) (\(ByteFormat.string(item.sizeBytes)))", synth)
                    }
                }
            }

            // Offline fallback when Ollama daemon isn't running:
            // Remove the manifest + only blobs NOT referenced by any other manifest!
            return removeOllamaModelOffline(item: item, moveToTrashOnly: moveToTrashOnly)
        }

        // HuggingFace / LM Studio / Jan / GPT4All -> clean Trash-first removal with Undo support!
        let cleanable = CleanableItem(
            name: item.name,
            path: item.path,
            sizeBytes: item.sizeBytes,
            category: .aiAndContainerCaches,
            isDirectory: item.isDirectory,
            isSelected: true
        )
        let res = SystemScanner.cleanItems([cleanable], moveToTrashOnly: moveToTrashOnly)
        if res.cleanedCount > 0 {
            let verb = moveToTrashOnly ? "Moved to Trash:" : "Removed"
            return (true, "\(verb) \(item.name) (\(ByteFormat.string(res.totalHandledBytes)))", res)
        }
        return (false, res.errors.first ?? "Could not remove \(item.name).", res)
    }

    private static func removeOllamaModelOffline(
        item: LocalLLMItem,
        moveToTrashOnly: Bool
    ) -> (success: Bool, message: String, result: CleanExecutionResult?) {
        let fm = FileManager.default
        let manifestURL = URL(fileURLWithPath: item.path)
        guard let targetData = try? Data(contentsOf: manifestURL),
              let targetParsed = parseOllamaManifest(data: targetData)
        else {
            return (false, "Could not read Ollama manifest for \(item.name).", nil)
        }

        // Locate parent `manifests/` and sibling `blobs/`
        var cursor = manifestURL.deletingLastPathComponent()
        while cursor.path != "/" && cursor.lastPathComponent != "manifests" {
            cursor = cursor.deletingLastPathComponent()
        }
        guard cursor.lastPathComponent == "manifests" else {
            return (false, "Unexpected Ollama manifest layout.", nil)
        }
        let manifestsRoot = cursor
        let blobsRoot = manifestsRoot.deletingLastPathComponent().appendingPathComponent("blobs", isDirectory: true)

        // Collect all blobs referenced by OTHER manifests so shared layers are NEVER deleted
        var otherReferenced = Set<String>()
        var allOtherManifestsReadable = true
        if let enumerator = fm.enumerator(at: manifestsRoot, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for case let otherURL as URL in enumerator {
                if otherURL.standardizedFileURL.path == manifestURL.standardizedFileURL.path { continue }
                guard let rv = try? otherURL.resourceValues(forKeys: [.isRegularFileKey]),
                      rv.isRegularFile == true
                else { continue }
                guard let data = try? Data(contentsOf: otherURL),
                      let parsed = parseOllamaManifest(data: data)
                else {
                    allOtherManifestsReadable = false
                    continue
                }
                for blob in parsed.blobFileNames {
                    otherReferenced.insert(blob)
                }
            }
        }

        var targets: [CleanableItem] = [
            CleanableItem(name: item.name, path: manifestURL.path, sizeBytes: 0, category: .aiAndContainerCaches, isDirectory: false, isSelected: true)
        ]
        if allOtherManifestsReadable {
            for blob in Set(targetParsed.blobFileNames) where !otherReferenced.contains(blob) {
                let blobURL = blobsRoot.appendingPathComponent(blob)
                if fm.fileExists(atPath: blobURL.path) {
                    let sz = DarwinFastWalker.sizeOfItem(at: blobURL, maxEntries: 1, maxDepth: 0).bytes
                    targets.append(
                        CleanableItem(name: blob, path: blobURL.path, sizeBytes: sz, category: .aiAndContainerCaches, isDirectory: false, isSelected: true)
                    )
                }
            }
        }

        let res = SystemScanner.cleanItems(targets, moveToTrashOnly: moveToTrashOnly)
        if res.cleanedCount > 0 {
            let verb = moveToTrashOnly ? "Moved to Trash:" : "Removed"
            return (true, "\(verb) Ollama model \(item.name) (\(ByteFormat.string(res.totalHandledBytes)))", res)
        }
        return (false, res.errors.first ?? "Could not remove Ollama model \(item.name).", res)
    }

    // MARK: - Helpers

    private static func shortHashLabel(_ filename: String) -> String {
        let cleaned = filename.replacingOccurrences(of: "sha256-", with: "")
        return String(cleaned.prefix(10))
    }

    private static func idleDaysCount(from date: Date?, now: Date) -> Int? {
        guard let date else { return nil }
        return max(0, Int(now.timeIntervalSince(date) / 86_400))
    }

    private static func latestModificationDate(in directory: URL) -> Date? {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }
        var newest: Date?
        for child in children {
            if let d = (try? child.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate {
                if newest == nil || d > newest! {
                    newest = d
                }
            }
        }
        return newest
    }
}
