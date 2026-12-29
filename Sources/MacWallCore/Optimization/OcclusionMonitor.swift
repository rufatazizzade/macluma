import AppKit
import CoreGraphics

@MainActor
public final class OcclusionMonitor {
    public private(set) var coverageByDisplay: [String: Double] = [:]
    public var onCoverageChanged: (([String: Double]) -> Void)?

    private var timer: Timer?
    private var isSuspended: Bool = false
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []

    private var displaysProvider: () -> [DisplayInfo]
    private var ownWindowsProvider: () -> Set<Int>

    public init(
        displaysProvider: @escaping () -> [DisplayInfo],
        ownWindowsProvider: @escaping () -> Set<Int>
    ) {
        self.displaysProvider = displaysProvider
        self.ownWindowsProvider = ownWindowsProvider
        installObservers()
        startTimer()
        evaluateNow()
    }

    deinit {
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
    }

    public func setSuspended(_ suspended: Bool) {
        guard isSuspended != suspended else { return }
        isSuspended = suspended
        if suspended {
            timer?.invalidate()
            timer = nil
        } else {
            startTimer()
            evaluateNow()
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func installObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]

        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.evaluateNow()
                }
            }
            workspaceObservers.append(token)
        }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateNow()
            }
        }
        timer?.tolerance = 0.5
    }

    public func evaluateNow() {
        guard !isSuspended else { return }

        let displays = displaysProvider()
        guard !displays.isEmpty else { return }

        let ownWindowNumbers = ownWindowsProvider()
        let visibleWindowRects = fetchOpaqueWindowRects(excludingWindowNumbers: ownWindowNumbers)

        var nextCoverage: [String: Double] = [:]
        for display in displays {
            let cgRect = CGDisplayBounds(display.displayID)
            let ratio = OcclusionCalculator.coverageRatio(of: cgRect, coveredBy: visibleWindowRects)
            nextCoverage[display.id] = ratio
        }

        if hasMeaningfulChange(from: coverageByDisplay, to: nextCoverage) {
            coverageByDisplay = nextCoverage
            onCoverageChanged?(nextCoverage)
        }
    }

    private func hasMeaningfulChange(from old: [String: Double], to new: [String: Double]) -> Bool {
        if old.keys != new.keys { return true }
        for (key, value) in new {
            let prev = old[key] ?? -1
            if abs(prev - value) >= 0.01 {
                return true
            }
        }
        return false
    }

    private func fetchOpaqueWindowRects(excludingWindowNumbers: Set<Int>) -> [CGRect] {
        guard let windowInfoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var rects: [CGRect] = []
        for info in windowInfoList {
            // Only standard application windows (layer 0)
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else {
                continue
            }

            // Exclude our own desktop wallpaper windows (but allow our settings window if it's large)
            if let windowNumber = info[kCGWindowNumber as String] as? Int,
               excludingWindowNumbers.contains(windowNumber) {
                continue
            }

            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha < 0.85 {
                continue
            }

            // Ignore Finder desktop background windows if any slip through
            if let ownerName = info[kCGWindowOwnerName as String] as? String,
               ownerName == "Window Server" || ownerName == "Dock" || ownerName == "Control Center" {
                continue
            }

            if let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
               ownerPID == ownPID {
                // Skip tiny menu bar popover windows of our own app
                if let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                   let rect = CGRect(dictionaryRepresentation: boundsDict),
                   rect.width < 420 && rect.height < 600 {
                    continue
                }
            }

            if let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
               let rect = CGRect(dictionaryRepresentation: boundsDict),
               rect.width >= 100 && rect.height >= 100 {
                rects.append(rect)
            }
        }
        return rects
    }
}
