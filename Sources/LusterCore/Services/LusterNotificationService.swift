import Foundation
import UserNotifications

/// Calm, rate-limited local macOS health alert service (max 1 notification per 24h per alert type).
/// Safely no-ops when running outside an `.app` bundle (e.g. `swift test` or CLI screenshot export).
@MainActor
public final class LusterNotificationService {
    private let cooldownSeconds: TimeInterval = 24 * 3600
    private let defaults = UserDefaults.standard

    public init() {}

    private var canUseUserNotifications: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
            && Bundle.main.bundleIdentifier != nil
            && !CommandLine.arguments.contains("--export-screenshots")
    }

    public func requestAuthorizationIfNeeded() {
        guard canUseUserNotifications else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    public func evaluateHealthAlerts(
        enabled: Bool,
        storage: StorageOverview,
        trashBytes: Int64,
        lowDiskThresholdGB: Int
    ) {
        guard enabled, canUseUserNotifications else { return }
        let thresholdBytes = Int64(max(5, lowDiskThresholdGB)) * 1_000_000_000
        if storage.totalBytes > 1 && storage.availableBytes < thresholdBytes {
            postIfCooldownElapsed(
                key: "lowDisk",
                title: "Low Disk Space on Your Mac",
                body: "Only \(ByteFormat.compactGB(storage.availableBytes)) remaining. Open Luster Smart Care to reclaim space safely."
            )
        } else if trashBytes >= 5_000_000_000 {
            postIfCooldownElapsed(
                key: "heavyTrash",
                title: "Trash Holding \(ByteFormat.string(trashBytes))",
                body: "Empty Trash in Luster whenever you're ready to reclaim that space permanently."
            )
        }
    }

    private func postIfCooldownElapsed(key: String, title: String, body: String) {
        let defaultsKey = "luster.alert.lastSent.\(key)"
        let now = Date().timeIntervalSince1970
        let last = defaults.double(forKey: defaultsKey)
        guard now - last >= cooldownSeconds else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "com.atelierastra.luster.\(key)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
        defaults.set(now, forKey: defaultsKey)
    }
}
