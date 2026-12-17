import Foundation

/// Safe, official developer CLI toolchain inspector & pruner (`simctl`, `brew`, `pnpm`, `docker`).
/// Explicitly resolves Homebrew / user binary paths so it works reliably when launched from `/Applications/Luster.app`.
public enum DevToolchainService {
    private static let extraBinDirs: [String] = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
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
            "\(home)/.volta/bin/\(name)"
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    public static func inspectToolsAndRuntimes() -> (tools: [DevToolchainToolStatus], runtimes: [SimulatorRuntimeItem]) {
        let xcrunPath = resolveExecutable("xcrun")
        let brewPath = resolveExecutable("brew")
        let pnpmPath = resolveExecutable("pnpm")
        let dockerPath = resolveExecutable("docker")

        var unavailableCount = 0
        var runtimes: [SimulatorRuntimeItem] = []

        if let xcrunPath {
            unavailableCount = countUnavailableSimulators(xcrunPath: xcrunPath)
            runtimes = listSimulatorRuntimes(xcrunPath: xcrunPath)
        }

        let dockerRunning: Bool = if let dockerPath {
            runCommand(executable: dockerPath, arguments: ["info", "--format", "{{.ID}}"], timeoutSeconds: 2.5).status == 0
        } else {
            false
        }

        let tools: [DevToolchainToolStatus] = [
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
            ),
            DevToolchainToolStatus(
                kind: .dockerBuilderPrune,
                isAvailable: dockerRunning,
                detailBadge: dockerPath == nil ? "Not installed" : (dockerRunning ? "Running" : "Daemon stopped")
            )
        ]

        return (tools, runtimes)
    }

    public static func runPruneAction(_ kind: DevToolchainActionKind) -> (success: Bool, message: String) {
        switch kind {
        case .simctlDeleteUnavailable:
            guard let xcrun = resolveExecutable("xcrun") else {
                return (false, "Xcode command-line tools (xcrun) not found.")
            }
            let res = runCommand(executable: xcrun, arguments: ["simctl", "delete", "unavailable"], timeoutSeconds: 45)
            return res.status == 0
                ? (true, "Pruned unavailable Xcode simulator devices.")
                : (false, res.stderr.isEmpty ? "simctl exited with status \(res.status)." : res.stderr)

        case .brewCleanup:
            guard let brew = resolveExecutable("brew") else {
                return (false, "Homebrew is not installed.")
            }
            let res = runCommand(executable: brew, arguments: ["cleanup", "--prune=all", "-s"], timeoutSeconds: 60)
            if res.status == 0 {
                let summary = res.stdout.split(separator: "\n").last.map(String.init) ?? "Homebrew downloads and old kegs pruned."
                return (true, summary)
            }
            return (false, res.stderr.isEmpty ? "brew cleanup exited with status \(res.status)." : res.stderr)

        case .pnpmStorePrune:
            guard let pnpm = resolveExecutable("pnpm") else {
                return (false, "pnpm is not installed.")
            }
            let res = runCommand(executable: pnpm, arguments: ["store", "prune"], timeoutSeconds: 45)
            if res.status == 0 {
                let summary = res.stdout.split(separator: "\n").last.map(String.init) ?? "pnpm store pruned cleanly."
                return (true, summary)
            }
            return (false, res.stderr.isEmpty ? "pnpm store prune exited with status \(res.status)." : res.stderr)

        case .dockerBuilderPrune:
            guard let docker = resolveExecutable("docker") else {
                return (false, "Docker CLI is not installed.")
            }
            let res = runCommand(executable: docker, arguments: ["builder", "prune", "-f"], timeoutSeconds: 45)
            if res.status == 0 {
                let reclaimed = res.stdout.split(separator: "\n").first(where: { $0.localizedCaseInsensitiveContains("reclaimed") }).map(String.init)
                return (true, reclaimed ?? "Docker build cache pruned cleanly.")
            }
            return (false, res.stderr.isEmpty ? "Docker daemon may not be running." : res.stderr)
        }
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

    // MARK: - JSON Parsing (Pure & Unit-Testable)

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
