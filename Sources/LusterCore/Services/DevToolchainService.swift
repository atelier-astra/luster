import Foundation

/// Safe, official developer CLI toolchain inspector & pruner (`simctl`, `brew`, `pnpm`, `docker` / OrbStack / Colima, `podman`).
/// Explicitly resolves Homebrew / user / Podman binary paths so it works reliably when launched from `/Applications/Luster.app`.
public enum DevToolchainService {
    private static let extraBinDirs: [String] = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/opt/podman/bin",
        "/usr/bin",
        "/bin"
    ]

    public static func resolveExecutable(_ name: String) -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let candidates = extraBinDirs.map { "\($0)/\(name)" } + [
            "\(home)/.local/bin/\(name)",
            "\(home)/Library/pnpm/\(name)",
            "\(home)/.bun/bin/\(name)",
            "\(home)/.volta/bin/\(name)",
            "\(home)/.orbstack/bin/\(name)"
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    public static func inspectToolsAndRuntimes() -> (
        tools: [DevToolchainToolStatus],
        runtimes: [SimulatorRuntimeItem],
        docker: DockerOverview,
        podman: DockerOverview
    ) {
        let xcrunPath = resolveExecutable("xcrun")
        let brewPath = resolveExecutable("brew")
        let pnpmPath = resolveExecutable("pnpm")
        let docker = inspectDocker()
        let podman = inspectPodman()

        var unavailableCount = 0
        var runtimes: [SimulatorRuntimeItem] = []

        if let xcrunPath {
            unavailableCount = countUnavailableSimulators(xcrunPath: xcrunPath)
            runtimes = listSimulatorRuntimes(xcrunPath: xcrunPath)
        }

        func badge(for overview: DockerOverview, stoppedLabel: String) -> String {
            guard overview.isCLIInstalled else { return "Not installed" }
            if !overview.isDaemonRunning {
                if overview.machinesDiskBytes >= 1_000_000 {
                    return "\(ByteFormat.string(overview.machinesDiskBytes)) VM stopped"
                }
                return stoppedLabel
            }
            if overview.safeDeadReclaimableBytes >= 1_000_000 {
                return "\(ByteFormat.string(overview.safeDeadReclaimableBytes)) dead"
            }
            if overview.stoppedContainers.count + overview.danglingImageCount > 0 {
                return "\(overview.stoppedContainers.count + overview.danglingImageCount) dead"
            }
            if overview.totalReclaimableBytes >= 1_000_000 {
                return "\(ByteFormat.string(overview.totalReclaimableBytes)) unused"
            }
            return "\(overview.runtimeLabel) · Clean"
        }

        var tools: [DevToolchainToolStatus] = [
            DevToolchainToolStatus(
                kind: .simctlDeleteUnavailable,
                isAvailable: xcrunPath != nil,
                detailBadge: unavailableCount > 0 ? "\(unavailableCount) dead" : (xcrunPath != nil ? "Ready" : "Unavailable")
            ),
            DevToolchainToolStatus(
                kind: .brewCleanup,
                isAvailable: brewPath != nil,
                detailBadge: brewPath != nil ? "Installed" : "Not installed"
            ),
            DevToolchainToolStatus(
                kind: .pnpmStorePrune,
                isAvailable: pnpmPath != nil,
                detailBadge: pnpmPath != nil ? "Installed" : "Not installed"
            )
        ]

        if docker.isCLIInstalled || !podman.isCLIInstalled {
            tools.append(
                DevToolchainToolStatus(
                    kind: .dockerPruneDead,
                    isAvailable: docker.isDaemonRunning,
                    detailBadge: badge(for: docker, stoppedLabel: "Daemon stopped")
                )
            )
        }

        if podman.isCLIInstalled {
            tools.append(
                DevToolchainToolStatus(
                    kind: .podmanPruneDead,
                    isAvailable: podman.isDaemonRunning,
                    detailBadge: badge(for: podman, stoppedLabel: "Machine stopped")
                )
            )
        }

        return (tools, runtimes, docker, podman)
    }

    // MARK: - Live Docker / OrbStack / Colima Inspection

    public static func inspectDocker() -> DockerOverview {
        guard let dockerPath = resolveExecutable("docker") else {
            return .empty
        }

        let infoRes = runCommand(
            executable: dockerPath,
            arguments: ["info", "--format", "{{.Name}}|{{.OperatingSystem}}"],
            timeoutSeconds: 2.5
        )
        guard infoRes.status == 0 else {
            return DockerOverview(
                isCLIInstalled: true,
                isDaemonRunning: false,
                runtimeLabel: "Docker",
                diskSummary: [],
                images: [],
                containers: [],
                volumes: []
            )
        }

        let infoLower = infoRes.stdout.lowercased()
        let runtimeLabel: String
        if infoLower.contains("orbstack") {
            runtimeLabel = "OrbStack"
        } else if infoLower.contains("colima") {
            runtimeLabel = "Colima"
        } else if infoLower.contains("rancher") {
            runtimeLabel = "Rancher"
        } else if infoLower.contains("docker desktop") {
            runtimeLabel = "Docker Desktop"
        } else {
            runtimeLabel = "Docker"
        }

        let dfRes = runCommand(executable: dockerPath, arguments: ["system", "df", "--format", "{{json .}}"], timeoutSeconds: 5)
        let psRes = runCommand(executable: dockerPath, arguments: ["ps", "-a", "--size", "--format", "{{json .}}"], timeoutSeconds: 5)
        let imgRes = runCommand(executable: dockerPath, arguments: ["images", "--format", "{{json .}}"], timeoutSeconds: 5)
        let volRes = runCommand(executable: dockerPath, arguments: ["volume", "ls", "--format", "{{json .}}"], timeoutSeconds: 5)
        let dfVerboseRes = runCommand(executable: dockerPath, arguments: ["system", "df", "-v"], timeoutSeconds: 5)

        let diskSummary = dfRes.status == 0 ? parseDockerSystemDF(from: dfRes.stdout) : []
        let containers = psRes.status == 0 ? parseDockerContainers(from: psRes.stdout) : []

        let activeImageRefs = Set(containers.map { $0.image.lowercased() })
        let images = imgRes.status == 0
            ? parseDockerImages(from: imgRes.stdout, activeContainerImageRefs: activeImageRefs)
            : []

        let volMeta = dfVerboseRes.status == 0 ? parseDockerDFVerboseVolumes(from: dfVerboseRes.stdout) : [:]
        let volumes = volRes.status == 0 ? parseDockerVolumes(from: volRes.stdout, volumeUsageByName: volMeta) : []

        return DockerOverview(
            engine: .docker,
            isCLIInstalled: true,
            isDaemonRunning: true,
            runtimeLabel: runtimeLabel,
            diskSummary: diskSummary,
            images: images,
            containers: containers,
            volumes: volumes
        )
    }

    // MARK: - Live Podman / Podman Machine Inspection

    public static func inspectPodman() -> DockerOverview {
        guard let podmanPath = resolveExecutable("podman") else {
            return .empty(engine: .podman)
        }

        let infoRes = runCommand(
            executable: podmanPath,
            arguments: ["info", "--format", "json"],
            timeoutSeconds: 3.0
        )
        let machineRes = runCommand(
            executable: podmanPath,
            arguments: ["machine", "list", "--format", "json"],
            timeoutSeconds: 3.5
        )
        let machineBaseDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/containers/podman/machine", isDirectory: true)
        let machines = machineRes.status == 0
            ? parsePodmanMachines(from: machineRes.stdout, machineBaseDir: machineBaseDir)
            : []

        let hasDesktopApp = FileManager.default.fileExists(atPath: "/Applications/Podman Desktop.app")
        let runtimeLabel = hasDesktopApp ? "Podman Desktop" : "Podman"

        guard infoRes.status == 0 else {
            return DockerOverview(
                engine: .podman,
                isCLIInstalled: true,
                isDaemonRunning: false,
                runtimeLabel: runtimeLabel,
                diskSummary: [],
                images: [],
                containers: [],
                volumes: [],
                machines: machines
            )
        }

        let dfRes = runCommand(executable: podmanPath, arguments: ["system", "df", "--format", "json"], timeoutSeconds: 5)
        let psRes = runCommand(executable: podmanPath, arguments: ["ps", "-a", "--size", "--format", "json"], timeoutSeconds: 5)
        let imgRes = runCommand(executable: podmanPath, arguments: ["images", "--format", "json"], timeoutSeconds: 5)
        let volRes = runCommand(executable: podmanPath, arguments: ["volume", "ls", "--format", "json"], timeoutSeconds: 5)
        let dfVerboseRes = runCommand(executable: podmanPath, arguments: ["system", "df", "-v"], timeoutSeconds: 5)

        let diskSummary = dfRes.status == 0 ? parsePodmanSystemDF(from: dfRes.stdout) : []
        let containers = psRes.status == 0 ? parsePodmanContainers(from: psRes.stdout) : []

        let activeImageRefs = Set(containers.map { $0.image.lowercased() })
        let images = imgRes.status == 0
            ? parsePodmanImages(from: imgRes.stdout, activeContainerImageRefs: activeImageRefs)
            : []

        let volMeta = dfVerboseRes.status == 0 ? parseDockerDFVerboseVolumes(from: dfVerboseRes.stdout) : [:]
        let volumes = volRes.status == 0 ? parsePodmanVolumes(from: volRes.stdout, volumeUsageByName: volMeta) : []

        return DockerOverview(
            engine: .podman,
            isCLIInstalled: true,
            isDaemonRunning: true,
            runtimeLabel: runtimeLabel,
            diskSummary: diskSummary,
            images: images,
            containers: containers,
            volumes: volumes,
            machines: machines
        )
    }

    public static func stopPodmanMachine(name: String) -> (success: Bool, message: String) {
        guard let podman = resolveExecutable("podman") else {
            return (false, "Podman CLI is not installed.")
        }
        let res = runCommand(executable: podman, arguments: ["machine", "stop", name], timeoutSeconds: 30)
        if res.status == 0 {
            return (true, "Stopped Podman machine \(name).")
        }
        return (false, res.stderr.isEmpty ? "Could not stop Podman machine \(name)." : res.stderr)
    }

    public static func removePodmanMachine(name: String) -> (success: Bool, message: String) {
        guard let podman = resolveExecutable("podman") else {
            return (false, "Podman CLI is not installed.")
        }
        let res = runCommand(executable: podman, arguments: ["machine", "rm", "-f", name], timeoutSeconds: 30)
        if res.status == 0 {
            return (true, "Removed Podman machine \(name).")
        }
        return (false, res.stderr.isEmpty ? "Could not remove Podman machine \(name)." : res.stderr)
    }

    // MARK: - Toolchain Prune Actions

    public static func runPruneAction(_ kind: DevToolchainActionKind) -> (success: Bool, message: String, reclaimedBytes: Int64) {
        switch kind {
        case .simctlDeleteUnavailable:
            guard let xcrun = resolveExecutable("xcrun") else {
                return (false, "Xcode command-line tools (xcrun) not found.", 0)
            }
            let res = runCommand(executable: xcrun, arguments: ["simctl", "delete", "unavailable"], timeoutSeconds: 45)
            return res.status == 0
                ? (true, "Pruned unavailable Xcode simulator devices.", 0)
                : (false, res.stderr.isEmpty ? "simctl exited with status \(res.status)." : res.stderr, 0)

        case .brewCleanup:
            guard let brew = resolveExecutable("brew") else {
                return (false, "Homebrew is not installed.", 0)
            }
            let res = runCommand(executable: brew, arguments: ["cleanup", "--prune=all", "-s"], timeoutSeconds: 60)
            if res.status == 0 {
                let summary = res.stdout.split(separator: "\n").last.map(String.init) ?? "Homebrew downloads and old kegs pruned."
                return (true, summary, 0)
            }
            return (false, res.stderr.isEmpty ? "brew cleanup exited with status \(res.status)." : res.stderr, 0)

        case .pnpmStorePrune:
            guard let pnpm = resolveExecutable("pnpm") else {
                return (false, "pnpm is not installed.", 0)
            }
            let res = runCommand(executable: pnpm, arguments: ["store", "prune"], timeoutSeconds: 45)
            if res.status == 0 {
                let summary = res.stdout.split(separator: "\n").last.map(String.init) ?? "pnpm store pruned cleanly."
                return (true, summary, 0)
            }
            return (false, res.stderr.isEmpty ? "pnpm store prune exited with status \(res.status)." : res.stderr, 0)

        case .dockerPruneDead:
            return pruneDeadDocker(engine: .docker)

        case .podmanPruneDead:
            return pruneDeadDocker(engine: .podman)
        }
    }

    /// Safe one-click container cleanup: clears stopped containers, dangling `<none>` images, and build cache.
    /// Never stops running containers, never deletes tagged images, and never touches local volumes.
    public static func pruneDeadDocker(engine: ContainerEngineKind = .docker) -> (success: Bool, message: String, reclaimedBytes: Int64) {
        guard let cli = resolveExecutable(engine.cliName) else {
            return (false, "\(engine.title) CLI is not installed.", 0)
        }

        let beforeBytes: Int64 = (engine == .podman) ? inspectPodman().safeDeadReclaimableBytes : 0

        let cRes = runCommand(executable: cli, arguments: ["container", "prune", "-f"], timeoutSeconds: 30)
        guard cRes.status == 0 else {
            let fallback = engine == .podman ? "Podman machine may not be running." : "Docker daemon may not be running."
            return (false, cRes.stderr.isEmpty ? fallback : cRes.stderr, 0)
        }
        let iRes = runCommand(executable: cli, arguments: ["image", "prune", "-f"], timeoutSeconds: 45)
        let bRes = runCommand(executable: cli, arguments: ["builder", "prune", "-f"], timeoutSeconds: 45)

        var reclaimed = extractReclaimedBytes(from: cRes.stdout)
            + (iRes.status == 0 ? extractReclaimedBytes(from: iRes.stdout) : 0)
            + (bRes.status == 0 ? extractReclaimedBytes(from: bRes.stdout) : 0)

        if engine == .podman && reclaimed == 0 && beforeBytes > 0 {
            let afterBytes = inspectPodman().safeDeadReclaimableBytes
            reclaimed = max(0, beforeBytes - afterBytes)
        }

        if reclaimed > 0 {
            return (true, "Pruned dead \(engine.title) containers, dangling images & build cache · freed \(ByteFormat.string(reclaimed))", reclaimed)
        }
        return (true, "\(engine.title) dead containers, dangling images & build cache are already spotless.", 0)
    }

    public static func removeDockerImage(id: String, engine: ContainerEngineKind = .docker) -> (success: Bool, message: String) {
        guard let cli = resolveExecutable(engine.cliName) else {
            return (false, "\(engine.title) CLI is not installed.")
        }
        // Safe removal without `-f`: refuses if an active container depends on the image.
        let res = runCommand(executable: cli, arguments: ["rmi", id], timeoutSeconds: 30)
        if res.status == 0 {
            return (true, "Removed \(engine.title) image \(id).")
        }
        return (false, res.stderr.isEmpty ? "Could not remove image (may be in use by a container)." : res.stderr)
    }

    public static func stopOrKillDockerContainer(id: String, forceKill: Bool, engine: ContainerEngineKind = .docker) -> (success: Bool, message: String) {
        guard let cli = resolveExecutable(engine.cliName) else {
            return (false, "\(engine.title) CLI is not installed.")
        }
        let args = forceKill ? ["kill", id] : ["stop", "-t", "5", id]
        let res = runCommand(executable: cli, arguments: args, timeoutSeconds: 20)
        if res.status == 0 {
            return (true, forceKill ? "Killed \(engine.title) container \(id)." : "Stopped \(engine.title) container \(id).")
        }
        return (false, res.stderr.isEmpty ? "Could not stop container." : res.stderr)
    }

    public static func removeDockerContainer(id: String, engine: ContainerEngineKind = .docker) -> (success: Bool, message: String) {
        guard let cli = resolveExecutable(engine.cliName) else {
            return (false, "\(engine.title) CLI is not installed.")
        }
        let res = runCommand(executable: cli, arguments: ["rm", id], timeoutSeconds: 20)
        if res.status == 0 {
            return (true, "Removed stopped \(engine.title) container \(id).")
        }
        return (false, res.stderr.isEmpty ? "Could not remove container (stop it first)." : res.stderr)
    }

    /// Strictly opt-in: prunes unused anonymous/local container volumes.
    public static func pruneUnusedDockerVolumes(engine: ContainerEngineKind = .docker) -> (success: Bool, message: String, reclaimedBytes: Int64) {
        guard let cli = resolveExecutable(engine.cliName) else {
            return (false, "\(engine.title) CLI is not installed.", 0)
        }
        let res = runCommand(executable: cli, arguments: ["volume", "prune", "-f"], timeoutSeconds: 30)
        if res.status == 0 {
            let reclaimed = extractReclaimedBytes(from: res.stdout)
            let msg = reclaimed > 0
                ? "Pruned unused \(engine.title) volumes · freed \(ByteFormat.string(reclaimed))"
                : "No unused \(engine.title) volumes to prune."
            return (true, msg, reclaimed)
        }
        return (false, res.stderr.isEmpty ? "Could not prune \(engine.title) volumes." : res.stderr, 0)
    }

    public static func removeDockerVolume(name: String, engine: ContainerEngineKind = .docker) -> (success: Bool, message: String) {
        guard let cli = resolveExecutable(engine.cliName) else {
            return (false, "\(engine.title) CLI is not installed.")
        }
        let res = runCommand(executable: cli, arguments: ["volume", "rm", name], timeoutSeconds: 20)
        if res.status == 0 {
            return (true, "Removed \(engine.title) volume \(name).")
        }
        return (false, res.stderr.isEmpty ? "Could not remove volume (may be mounted by a container)." : res.stderr)
    }

    public static func deleteSimulatorRuntime(id: String) -> (success: Bool, message: String) {
        guard let xcrun = resolveExecutable("xcrun") else {
            return (false, "xcrun not found.")
        }
        let res = runCommand(executable: xcrun, arguments: ["simctl", "runtime", "delete", id], timeoutSeconds: 60)
        if res.status == 0 {
            return (true, "Deleted simulator runtime \(id).")
        }
        return (false, res.stderr.isEmpty ? "Could not delete simulator runtime (status \(res.status))." : res.stderr)
    }

    // MARK: - Pure Unit-Testable Parsers (Docker & simctl)

    /// Parses Docker CLI human byte sizes like `"0B"`, `"12.4kB"`, `"456MB"`, `"1.23GB (85%)"`,
    /// `"42.1MB (virtual 1.2GB)"`, `"512MiB"`, or `"2.1GiB"` into `Int64` bytes.
    public static func parseDockerByteSize(_ raw: String) -> Int64 {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let primary = trimmed.split(separator: "(").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? trimmed

        var numPart = ""
        var unitPart = ""
        for ch in primary {
            if (ch.isNumber || ch == ".") && unitPart.isEmpty {
                numPart.append(ch)
            } else if !ch.isWhitespace {
                unitPart.append(ch)
            }
        }

        guard let value = Double(numPart), value > 0 else { return 0 }
        let multiplier: Double = switch unitPart.lowercased() {
        case "b", "": 1
        case "kb": 1_000
        case "kib": 1_024
        case "mb": 1_000_000
        case "mib": 1_048_576
        case "gb": 1_000_000_000
        case "gib": 1_073_741_824
        case "tb": 1_000_000_000_000
        case "tib": 1_099_511_627_776
        default: 1
        }
        return Int64((value * multiplier).rounded())
    }

    public static func extractReclaimedBytes(from output: String) -> Int64 {
        for line in output.split(separator: "\n") {
            let s = String(line)
            if let range = s.range(of: "reclaimed space:", options: .caseInsensitive) {
                let tail = String(s[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                return parseDockerByteSize(tail)
            }
        }
        return 0
    }

    public static func parseDockerSystemDF(from ndjson: String) -> [DockerDiskCategorySummary] {
        var out: [DockerDiskCategorySummary] = []
        for rawLine in ndjson.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = obj["Type"] as? String
            else { continue }

            let totalCount = Int("\(obj["TotalCount"] ?? "0")") ?? 0
            let activeCount = Int("\(obj["Active"] ?? "0")") ?? 0
            let sizeBytes = parseDockerByteSize("\(obj["Size"] ?? "0B")")
            let reclaimBytes = parseDockerByteSize("\(obj["Reclaimable"] ?? "0B")")
            out.append(
                DockerDiskCategorySummary(
                    type: type,
                    totalCount: totalCount,
                    activeCount: activeCount,
                    sizeBytes: sizeBytes,
                    reclaimableBytes: reclaimBytes
                )
            )
        }
        return out
    }

    public static func parseDockerContainers(from ndjson: String) -> [DockerContainerItem] {
        var out: [DockerContainerItem] = []
        for rawLine in ndjson.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = obj["ID"] as? String
            else { continue }

            let names = (obj["Names"] as? String)?.trimmingCharacters(in: .whitespaces) ?? id
            let image = (obj["Image"] as? String) ?? ""
            let state = (obj["State"] as? String) ?? ""
            let status = (obj["Status"] as? String) ?? state
            let sizeBytes = parseDockerByteSize("\(obj["Size"] ?? "0B")")
            out.append(
                DockerContainerItem(
                    id: id,
                    name: names,
                    image: image,
                    state: state,
                    status: status,
                    sizeBytes: sizeBytes
                )
            )
        }
        return out.sorted { lhs, rhs in
            if lhs.isRunning != rhs.isRunning { return lhs.isRunning && !rhs.isRunning }
            return lhs.sizeBytes > rhs.sizeBytes
        }
    }

    public static func parseDockerImages(
        from ndjson: String,
        activeContainerImageRefs: Set<String>
    ) -> [DockerImageItem] {
        var out: [DockerImageItem] = []
        var seen = Set<String>()
        for rawLine in ndjson.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = obj["ID"] as? String
            else { continue }

            let repo = (obj["Repository"] as? String) ?? "<none>"
            let tag = (obj["Tag"] as? String) ?? "<none>"
            let dedupKey = "\(id)|\(repo):\(tag)"
            guard seen.insert(dedupKey).inserted else { continue }

            let sizeBytes = parseDockerByteSize("\(obj["Size"] ?? "0B")")
            let createdSince = (obj["CreatedSince"] as? String) ?? ""
            let isDangling = repo == "<none>" && tag == "<none>"

            let fullRef = "\(repo):\(tag)".lowercased()
            let repoOnly = repo.lowercased()
            let cleanID = (id.hasPrefix("sha256:") ? String(id.dropFirst(7)) : id).lowercased()
            let isInUse = activeContainerImageRefs.contains { ref in
                ref == fullRef
                    || (tag == "latest" && ref == repoOnly)
                    || (!cleanID.isEmpty && (ref == cleanID || cleanID.hasPrefix(ref) || ref.hasPrefix(String(cleanID.prefix(12)))))
            }

            out.append(
                DockerImageItem(
                    id: id,
                    repository: repo,
                    tag: tag,
                    sizeBytes: sizeBytes,
                    createdSince: createdSince,
                    isDangling: isDangling,
                    isInUse: isInUse
                )
            )
        }
        return out.sorted { lhs, rhs in
            if lhs.isDangling != rhs.isDangling { return lhs.isDangling && !rhs.isDangling }
            if lhs.isInUse != rhs.isInUse { return !lhs.isInUse && rhs.isInUse }
            return lhs.sizeBytes > rhs.sizeBytes
        }
    }

    /// Parses the `Local Volumes space usage:` table from `docker system df -v` for per-volume Links & Size.
    public static func parseDockerDFVerboseVolumes(from output: String) -> [String: (sizeBytes: Int64, links: Int)] {
        var result: [String: (Int64, Int)] = [:]
        var inVolumesSection = false
        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.localizedCaseInsensitiveContains("Local Volumes space usage") {
                inVolumesSection = true
                continue
            }
            if inVolumesSection {
                if line.isEmpty {
                    if !result.isEmpty { break }
                    continue
                }
                if line.hasPrefix("VOLUME NAME") { continue }
                if line.localizedCaseInsensitiveContains("Build cache usage") { break }

                let cols = line.split(whereSeparator: \.isWhitespace).map(String.init)
                if cols.count >= 3, let links = Int(cols[1]) {
                    let sizeBytes = parseDockerByteSize(cols[2])
                    result[cols[0]] = (sizeBytes, links)
                }
            }
        }
        return result
    }

    public static func parseDockerVolumes(
        from ndjson: String,
        volumeUsageByName: [String: (sizeBytes: Int64, links: Int)]
    ) -> [DockerVolumeItem] {
        var out: [DockerVolumeItem] = []
        for rawLine in ndjson.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let name = obj["Name"] as? String
            else { continue }

            let driver = (obj["Driver"] as? String) ?? "local"
            let meta = volumeUsageByName[name]
            let sizeBytes = meta?.sizeBytes ?? 0
            let isInUse = (meta?.links ?? 0) > 0
            out.append(
                DockerVolumeItem(
                    name: name,
                    driver: driver,
                    sizeBytes: sizeBytes,
                    isInUse: isInUse
                )
            )
        }
        return out.sorted { lhs, rhs in
            if lhs.isInUse != rhs.isInUse { return !lhs.isInUse && rhs.isInUse }
            return lhs.sizeBytes > rhs.sizeBytes
        }
    }

    // MARK: - Pure Unit-Testable Podman JSON Array Parsers (Podman v4 & v5)

    private static func decodeJSONObjects(from text: String) -> [[String: Any]] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return [] }
        if let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            return arr
        }
        if let single = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return [single]
        }
        // Fallback: NDJSON lines
        var out: [[String: Any]] = []
        for line in trimmed.split(separator: "\n") {
            let s = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if let d = s.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                out.append(obj)
            }
        }
        return out
    }

    private static func parseFlexibleBytes(_ raw: Any?) -> Int64 {
        if let n = raw as? Int64 { return max(0, n) }
        if let n = raw as? Int { return max(0, Int64(n)) }
        if let n = raw as? Double { return max(0, Int64(n.rounded())) }
        if let n = raw as? NSNumber { return max(0, n.int64Value) }
        if let s = raw as? String { return parseDockerByteSize(s) }
        return 0
    }

    private static func splitImageRef(_ full: String) -> (repo: String, tag: String) {
        let trimmed = full.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "<none>:<none>" else { return ("<none>", "<none>") }
        // Split on last ":" that comes after the last "/" (preserves registry ports like localhost:5000/app:v1)
        let lastSlash = trimmed.lastIndex(of: "/")
        if let colon = trimmed.lastIndex(of: ":"), (lastSlash == nil || colon > lastSlash!) {
            let repo = String(trimmed[..<colon])
            let tag = String(trimmed[trimmed.index(after: colon)...])
            return (repo.isEmpty ? "<none>" : repo, tag.isEmpty ? "<none>" : tag)
        }
        return (trimmed, "latest")
    }

    private static func relativeAgeString(unixSeconds: TimeInterval, now: Date = Date()) -> String {
        let diff = max(0, Int(now.timeIntervalSince1970 - unixSeconds))
        if diff < 3600 { return "\(max(1, diff / 60))m ago" }
        if diff < 86_400 { return "\(diff / 3600)h ago" }
        if diff < 86_400 * 60 { return "\(diff / 86_400)d ago" }
        return "\(diff / (86_400 * 30))mo ago"
    }

    public static func parsePodmanSystemDF(from jsonText: String) -> [DockerDiskCategorySummary] {
        var out: [DockerDiskCategorySummary] = []
        for obj in decodeJSONObjects(from: jsonText) {
            guard let type = obj["Type"] as? String else { continue }
            let totalCount = (obj["Total"] as? Int)
                ?? (obj["TotalCount"] as? Int)
                ?? Int("\(obj["Total"] ?? obj["TotalCount"] ?? "0")")
                ?? 0
            let activeCount = (obj["Active"] as? Int)
                ?? Int("\(obj["Active"] ?? "0")")
                ?? 0
            let sizeBytes = parseFlexibleBytes(obj["RawSize"] ?? obj["Size"])
            let reclaimBytes = parseFlexibleBytes(obj["RawReclaimable"] ?? obj["Reclaimable"])
            out.append(
                DockerDiskCategorySummary(
                    type: type,
                    totalCount: totalCount,
                    activeCount: activeCount,
                    sizeBytes: sizeBytes,
                    reclaimableBytes: reclaimBytes
                )
            )
        }
        return out
    }

    public static func parsePodmanContainers(from jsonText: String) -> [DockerContainerItem] {
        var out: [DockerContainerItem] = []
        for obj in decodeJSONObjects(from: jsonText) {
            guard let id = (obj["Id"] as? String) ?? (obj["ID"] as? String) else { continue }
            let name: String = {
                if let names = obj["Names"] as? [String], let first = names.first, !first.isEmpty {
                    return first
                }
                if let s = obj["Names"] as? String, !s.isEmpty {
                    return s
                }
                return String(id.prefix(12))
            }()
            let image = (obj["Image"] as? String) ?? ""
            let state = (obj["State"] as? String) ?? ""
            let status = (obj["Status"] as? String) ?? state
            let sizeBytes: Int64 = {
                if let sizeDict = obj["Size"] as? [String: Any] {
                    let rw = parseFlexibleBytes(sizeDict["rwSize"])
                    let rootFs = parseFlexibleBytes(sizeDict["rootFsSize"])
                    return rw > 0 ? rw : rootFs
                }
                return parseFlexibleBytes(obj["Size"])
            }()
            out.append(
                DockerContainerItem(
                    id: id,
                    name: name,
                    image: image,
                    state: state,
                    status: status,
                    sizeBytes: sizeBytes
                )
            )
        }
        return out.sorted { lhs, rhs in
            if lhs.isRunning != rhs.isRunning { return lhs.isRunning && !rhs.isRunning }
            return lhs.sizeBytes > rhs.sizeBytes
        }
    }

    public static func parsePodmanImages(
        from jsonText: String,
        activeContainerImageRefs: Set<String>
    ) -> [DockerImageItem] {
        var out: [DockerImageItem] = []
        var seen = Set<String>()
        for obj in decodeJSONObjects(from: jsonText) {
            guard let id = (obj["Id"] as? String) ?? (obj["ID"] as? String) else { continue }

            let namesList: [String] = (obj["Names"] as? [String])
                ?? (obj["RepoTags"] as? [String])
                ?? []
            let firstRef = namesList.first(where: { !$0.isEmpty && $0 != "<none>:<none>" })

            let repo: String
            let tag: String
            if let firstRef {
                let parts = splitImageRef(firstRef)
                repo = parts.repo
                tag = parts.tag
            } else if let r = obj["Repository"] as? String {
                repo = r
                tag = (obj["Tag"] as? String) ?? "<none>"
            } else {
                repo = "<none>"
                tag = "<none>"
            }

            let dedupKey = "\(id)|\(repo):\(tag)"
            guard seen.insert(dedupKey).inserted else { continue }

            let sizeBytes = parseFlexibleBytes(obj["Size"] ?? obj["VirtualSize"])
            let createdSince: String = {
                if let cs = obj["CreatedSince"] as? String, !cs.isEmpty { return cs }
                if let ts = obj["Created"] as? TimeInterval, ts > 0 {
                    return relativeAgeString(unixSeconds: ts)
                }
                if let ts = obj["Created"] as? Int, ts > 0 {
                    return relativeAgeString(unixSeconds: TimeInterval(ts))
                }
                return ""
            }()

            let explicitDangling = (obj["Dangling"] as? Bool) ?? false
            let isDangling = explicitDangling || (repo == "<none>" && tag == "<none>")

            let containerCount = (obj["Containers"] as? Int) ?? 0
            let fullRef = "\(repo):\(tag)".lowercased()
            let repoOnly = repo.lowercased()
            let cleanID = (id.hasPrefix("sha256:") ? String(id.dropFirst(7)) : id).lowercased()
            let refInUse = activeContainerImageRefs.contains { ref in
                ref == fullRef
                    || (tag == "latest" && ref == repoOnly)
                    || (!cleanID.isEmpty && (ref == cleanID || cleanID.hasPrefix(ref) || ref.hasPrefix(String(cleanID.prefix(12)))))
            }
            let isInUse = containerCount > 0 || refInUse

            out.append(
                DockerImageItem(
                    id: id,
                    repository: repo,
                    tag: tag,
                    sizeBytes: sizeBytes,
                    createdSince: createdSince,
                    isDangling: isDangling,
                    isInUse: isInUse
                )
            )
        }
        return out.sorted { lhs, rhs in
            if lhs.isDangling != rhs.isDangling { return lhs.isDangling && !rhs.isDangling }
            if lhs.isInUse != rhs.isInUse { return !lhs.isInUse && rhs.isInUse }
            return lhs.sizeBytes > rhs.sizeBytes
        }
    }

    public static func parsePodmanVolumes(
        from jsonText: String,
        volumeUsageByName: [String: (sizeBytes: Int64, links: Int)]
    ) -> [DockerVolumeItem] {
        var out: [DockerVolumeItem] = []
        for obj in decodeJSONObjects(from: jsonText) {
            guard let name = obj["Name"] as? String else { continue }
            let driver = (obj["Driver"] as? String) ?? "local"
            let meta = volumeUsageByName[name]
            let sizeBytes = meta?.sizeBytes ?? 0
            let isInUse = (meta?.links ?? 0) > 0
            out.append(
                DockerVolumeItem(
                    name: name,
                    driver: driver,
                    sizeBytes: sizeBytes,
                    isInUse: isInUse
                )
            )
        }
        return out.sorted { lhs, rhs in
            if lhs.isInUse != rhs.isInUse { return !lhs.isInUse && rhs.isInUse }
            return lhs.sizeBytes > rhs.sizeBytes
        }
    }

    public static func parsePodmanMachines(
        from jsonText: String,
        machineBaseDir: URL? = nil,
        now: Date = Date()
    ) -> [PodmanMachineItem] {
        let isoWithFrac = ISO8601DateFormatter()
        isoWithFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        var out: [PodmanMachineItem] = []
        for obj in decodeJSONObjects(from: jsonText) {
            guard let name = obj["Name"] as? String, !name.isEmpty else { continue }
            let vmType = (obj["VMType"] as? String) ?? "applehv"
            let running = (obj["Running"] as? Bool) ?? false
            let configuredDisk = parseFlexibleBytes(obj["DiskSize"])

            let lastUpLabel: String = {
                if running { return "Running now" }
                if let raw = obj["LastUp"] as? String, !raw.isEmpty {
                    if let d = isoWithFrac.date(from: raw) ?? isoPlain.date(from: raw) {
                        return "Last up \(relativeAgeString(unixSeconds: d.timeIntervalSince1970, now: now))"
                    }
                    return raw
                }
                return "Stopped"
            }()

            // Measure real physical APFS blocks consumed by this machine's VM disk image(s)
            var physicalDisk: Int64 = 0
            if let baseDir = machineBaseDir {
                let vmDir = baseDir.appendingPathComponent(vmType, isDirectory: true)
                let fm = FileManager.default
                if let entries = try? fm.contentsOfDirectory(at: vmDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                    for entry in entries where entry.lastPathComponent.localizedCaseInsensitiveContains(name) {
                        physicalDisk += SystemScanner.sizeOfItem(at: entry, maxEntries: 50, maxDepth: 2).bytes
                    }
                }
                if physicalDisk == 0 && fm.fileExists(atPath: vmDir.path) {
                    physicalDisk = SystemScanner.sizeOfItem(at: vmDir, maxEntries: 200, maxDepth: 3).bytes
                }
            }

            out.append(
                PodmanMachineItem(
                    name: name,
                    vmType: vmType,
                    isRunning: running,
                    lastUp: lastUpLabel,
                    diskBytes: physicalDisk,
                    configuredDiskBytes: configuredDisk
                )
            )
        }
        return out.sorted { lhs, rhs in
            if lhs.isRunning != rhs.isRunning { return lhs.isRunning && !rhs.isRunning }
            return lhs.diskBytes > rhs.diskBytes
        }
    }

    public static func parseUnavailableSimulatorCount(from jsonData: Data) -> Int {
        guard let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let devicesMap = root["devices"] as? [String: [[String: Any]]]
        else { return 0 }

        var count = 0
        for (_, list) in devicesMap {
            for dev in list {
                let isAvailable = (dev["isAvailable"] as? Bool) ?? true
                if !isAvailable {
                    count += 1
                }
            }
        }
        return count
    }

    public static func parseSimulatorRuntimes(from jsonData: Data) -> [SimulatorRuntimeItem] {
        guard let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: [String: Any]] else {
            return []
        }
        var items: [SimulatorRuntimeItem] = []
        for (key, obj) in root {
            let identifier = (obj["identifier"] as? String) ?? key
            let platform = (obj["platformIdentifier"] as? String)?
                .replacingOccurrences(of: "com.apple.platform.", with: "")
                .replacingOccurrences(of: "iphonesimulator", with: "iOS")
                .replacingOccurrences(of: "watchsimulator", with: "watchOS")
                .replacingOccurrences(of: "appletvsimulator", with: "tvOS")
                .replacingOccurrences(of: "xrsimulator", with: "visionOS")
                ?? "Simulator"
            let version = (obj["version"] as? String) ?? ""
            let build = (obj["build"] as? String) ?? ""
            let size = (obj["sizeBytes"] as? NSNumber)?.int64Value ?? 0
            let state = (obj["state"] as? String) ?? "Ready"
            let deletable = (obj["deletable"] as? Bool) ?? true
            items.append(
                SimulatorRuntimeItem(
                    id: identifier,
                    platform: platform,
                    version: version,
                    build: build,
                    sizeBytes: size,
                    state: state,
                    isDeletable: deletable
                )
            )
        }
        return items.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private static func countUnavailableSimulators(xcrunPath: String) -> Int {
        let res = runCommand(executable: xcrunPath, arguments: ["simctl", "list", "devices", "-j"], timeoutSeconds: 6)
        guard res.status == 0, let data = res.stdout.data(using: .utf8) else { return 0 }
        return parseUnavailableSimulatorCount(from: data)
    }

    private static func listSimulatorRuntimes(xcrunPath: String) -> [SimulatorRuntimeItem] {
        let res = runCommand(executable: xcrunPath, arguments: ["simctl", "runtime", "list", "-j"], timeoutSeconds: 6)
        guard res.status == 0, let data = res.stdout.data(using: .utf8) else { return [] }
        return parseSimulatorRuntimes(from: data)
    }

    private static func runCommand(
        executable: String,
        arguments: [String],
        timeoutSeconds: TimeInterval
    ) -> (status: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments

        var env = ProcessInfo.processInfo.environment
        let currentPath = env["PATH"] ?? "/usr/bin:/bin"
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + currentPath
        proc.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }

        // Drain stdout and stderr concurrently to avoid pipe-buffer deadlocks on large output.
        final class DataBox: @unchecked Sendable {
            var data = Data()
        }
        let outBox = DataBox()
        let errBox = DataBox()
        let ioGroup = DispatchGroup()

        ioGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            outBox.data = outPipe.fileHandleForReading.readDataToEndOfFile()
            ioGroup.leave()
        }
        ioGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            ioGroup.leave()
        }

        let sem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in sem.signal() }
        if sem.wait(timeout: .now() + timeoutSeconds) == .timedOut {
            proc.terminate()
            _ = ioGroup.wait(timeout: .now() + 1)
            return (-2, "", "Command timed out.")
        }

        _ = ioGroup.wait(timeout: .now() + 2)
        return (
            proc.terminationStatus,
            String(data: outBox.data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            String(data: errBox.data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        )
    }
}
