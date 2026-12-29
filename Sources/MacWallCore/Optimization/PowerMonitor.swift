import Foundation
import AppKit
import IOKit.ps

@MainActor
public final class PowerMonitor {
    public private(set) var snapshot: PowerSnapshot
    public var onSnapshotChanged: ((PowerSnapshot) -> Void)?

    nonisolated(unsafe) private var runLoopSource: CFRunLoopSource?
    nonisolated(unsafe) private var defaultObservers: [NSObjectProtocol] = []
    nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []
    nonisolated(unsafe) private var distributedObservers: [NSObjectProtocol] = []

    public init() {
        self.snapshot = Self.readCurrentSnapshot(isScreenLocked: false, isDisplayAsleep: false)
        installPowerSourceObserver()
        installSystemObservers()
    }

    deinit {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
        }
        for obs in defaultObservers {
            NotificationCenter.default.removeObserver(obs)
        }
        for obs in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        for obs in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
    }

    public func refresh() {
        let updated = Self.readCurrentSnapshot(
            isScreenLocked: snapshot.isScreenLocked,
            isDisplayAsleep: snapshot.isDisplayAsleep
        )
        publishIfChanged(updated)
    }

    private func publishIfChanged(_ updated: PowerSnapshot) {
        guard updated != snapshot else { return }
        snapshot = updated
        onSnapshotChanged?(updated)
    }

    private func installPowerSourceObserver() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                monitor.refresh()
            }
        }

        if let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
    }

    private func installSystemObservers() {
        let nc = NotificationCenter.default
        defaultObservers.append(
            nc.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        )
        defaultObservers.append(
            nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        )

        let ws = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setDisplayAsleep(true)
                }
            }
        )
        workspaceObservers.append(
            ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setDisplayAsleep(false)
                }
            }
        )
        workspaceObservers.append(
            ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setDisplayAsleep(true)
                }
            }
        )
        workspaceObservers.append(
            ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setDisplayAsleep(false)
                }
            }
        )

        let dnc = DistributedNotificationCenter.default()
        distributedObservers.append(
            dnc.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setScreenLocked(true)
                }
            }
        )
        distributedObservers.append(
            dnc.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setScreenLocked(false)
                }
            }
        )
    }

    private func setDisplayAsleep(_ asleep: Bool) {
        var next = snapshot
        next.isDisplayAsleep = asleep
        publishIfChanged(next)
    }

    private func setScreenLocked(_ locked: Bool) {
        var next = snapshot
        next.isScreenLocked = locked
        publishIfChanged(next)
    }

    private static func readCurrentSnapshot(isScreenLocked: Bool, isDisplayAsleep: Bool) -> PowerSnapshot {
        var isOnBattery = false
        var batteryPercent: Int? = nil
        var isCharging = false

        if let powerInfo = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(powerInfo)?.takeRetainedValue() as? [CFTypeRef] {
            for source in sources {
                guard let desc = IOPSGetPowerSourceDescription(powerInfo, source)?.takeUnretainedValue() as? [String: Any] else {
                    continue
                }
                if let powerSourceState = desc[kIOPSPowerSourceStateKey as String] as? String {
                    isOnBattery = (powerSourceState == kIOPSBatteryPowerValue as String)
                }
                if let currentCap = desc[kIOPSCurrentCapacityKey as String] as? Int,
                   let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int,
                   maxCap > 0 {
                    batteryPercent = Int((Double(currentCap) / Double(maxCap) * 100.0).rounded())
                }
                if let charging = desc[kIOPSIsChargingKey as String] as? Bool {
                    isCharging = charging
                }
            }
        }

        let processInfo = ProcessInfo.processInfo
        return PowerSnapshot(
            isOnBattery: isOnBattery,
            batteryPercent: batteryPercent,
            isCharging: isCharging,
            isLowPowerMode: processInfo.isLowPowerModeEnabled,
            thermalState: processInfo.thermalState,
            isScreenLocked: isScreenLocked,
            isDisplayAsleep: isDisplayAsleep
        )
    }
}
