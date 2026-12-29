import Foundation
import AppKit

public enum AppPauseMatcher {
    public static func matchingRule(
        rules: [AppPauseRule],
        frontmostBundleID: String?,
        runningBundleIDs: Set<String>
    ) -> AppPauseRule? {
        guard !rules.isEmpty else { return nil }

        for rule in rules {
            switch rule.trigger {
            case .frontmost:
                if let frontmostBundleID, frontmostBundleID == rule.bundleIdentifier {
                    return rule
                }
            case .running:
                if runningBundleIDs.contains(rule.bundleIdentifier) {
                    return rule
                }
            }
        }

        return nil
    }
}

@MainActor
public final class AppActivityMonitor {
    public private(set) var frontmostBundleID: String?
    public private(set) var runningBundleIDs: Set<String>
    public var onActivityChanged: (() -> Void)?

    nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []

    public init() {
        self.frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        self.runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )
        installObservers()
    }

    deinit {
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
    }

    public func refresh() {
        let nextFrontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let nextRunning = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )

        guard nextFrontmost != frontmostBundleID || nextRunning != runningBundleIDs else {
            return
        }

        frontmostBundleID = nextFrontmost
        runningBundleIDs = nextRunning
        onActivityChanged?()
    }

    private func installObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification
        ]

        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
            workspaceObservers.append(token)
        }
    }
}
