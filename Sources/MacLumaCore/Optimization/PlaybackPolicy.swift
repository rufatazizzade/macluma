import Foundation

public enum PlaybackPolicy {
    public static func evaluate(
        hasWallpaper: Bool,
        isManuallyPaused: Bool,
        power: PowerSnapshot,
        occlusionRatio: Double,
        settings: PowerOptimizationSettings,
        matchedPauseAppName: String? = nil
    ) -> PlaybackState {
        guard hasWallpaper else {
            return .paused(.noWallpaper)
        }

        if isManuallyPaused {
            return .paused(.manual)
        }

        if settings.pauseOnDisplaySleep && power.isDisplayAsleep {
            return .paused(.displayAsleep)
        }

        if settings.pauseOnScreenLock && power.isScreenLocked {
            return .paused(.screenLocked)
        }

        if settings.pauseOnLowPowerMode && power.isLowPowerMode {
            return .paused(.lowPowerMode)
        }

        if settings.pauseOnThermalThrottling &&
            (power.thermalState == .serious || power.thermalState == .critical) {
            return .paused(.thermalThrottling)
        }

        if settings.pauseOnBattery && power.isOnBattery {
            return .paused(.onBattery)
        }

        if power.isOnBattery,
           let percent = power.batteryPercent,
           settings.pauseBelowBatteryPercent > 0,
           percent <= settings.pauseBelowBatteryPercent {
            return .paused(.lowBattery(percent: percent))
        }

        if let matchedPauseAppName {
            return .paused(.pausedApp(name: matchedPauseAppName))
        }

        if settings.pauseWhenOccluded && occlusionRatio >= settings.occlusionThreshold {
            return .paused(.displayOccluded(coverage: occlusionRatio))
        }

        return .playing
    }
}
