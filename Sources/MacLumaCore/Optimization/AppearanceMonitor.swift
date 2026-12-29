import Foundation
import AppKit

@MainActor
public final class AppearanceMonitor {
    public private(set) var isDarkMode: Bool
    public var onAppearanceChanged: ((Bool) -> Void)?

    nonisolated(unsafe) private var distributedObserver: NSObjectProtocol?
    nonisolated(unsafe) private var appearanceObservation: NSKeyValueObservation?

    public init() {
        self.isDarkMode = Self.detectDarkMode()
        installObservers()
    }

    deinit {
        if let observer = distributedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        appearanceObservation?.invalidate()
    }

    public func refresh() {
        let updated = Self.detectDarkMode()
        guard updated != isDarkMode else { return }
        isDarkMode = updated
        onAppearanceChanged?(updated)
    }

    private func installObservers() {
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }

        if let app = NSApp {
            appearanceObservation = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        }
    }

    public static func detectDarkMode() -> Bool {
        if let app = NSApp {
            return app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        return UserDefaults.standard.string(forKey: "AppleInterfaceStyle")?
            .caseInsensitiveCompare("dark") == .orderedSame
    }
}
