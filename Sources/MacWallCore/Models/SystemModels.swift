import Foundation
import AVFoundation
import AppKit

public enum PauseReason: Equatable, Hashable, Sendable {
    case manual
    case noWallpaper
    case screenLocked
    case displayAsleep
    case lowPowerMode
    case onBattery
    case lowBattery(percent: Int)
    case thermalThrottling
    case pausedApp(name: String)
    case displayOccluded(coverage: Double)

    public var label: String {
        switch self {
        case .manual:
            return "Paused by user"
        case .noWallpaper:
            return "No wallpaper selected"
        case .screenLocked:
            return "Screen locked"
        case .displayAsleep:
            return "Display asleep"
        case .lowPowerMode:
            return "Low Power Mode active"
        case .onBattery:
            return "Running on battery"
        case .lowBattery(let percent):
            return "Battery low (\(percent)%)"
        case .thermalThrottling:
            return "High thermal state"
        case .pausedApp(let name):
            return "Paused for \(name)"
        case .displayOccluded(let coverage):
            return "Desktop covered (\(Int((coverage * 100).rounded()))%)"
        }
    }

    public var symbolName: String {
        switch self {
        case .manual: return "pause.circle.fill"
        case .noWallpaper: return "photo.on.rectangle"
        case .screenLocked: return "lock.fill"
        case .displayAsleep: return "moon.zzz.fill"
        case .lowPowerMode: return "battery.25percent"
        case .onBattery: return "battery.75percent"
        case .lowBattery: return "battery.25percent"
        case .thermalThrottling: return "thermometer.high"
        case .pausedApp: return "app.badge.checkmark"
        case .displayOccluded: return "macwindow.on.rectangle"
        }
    }
}

public enum PlaybackState: Equatable, Sendable {
    case playing
    case paused(PauseReason)

    public var isPlaying: Bool {
        if case .playing = self { return true }
        return false
    }

    public var statusText: String {
        switch self {
        case .playing: return "Playing"
        case .paused(let reason): return "Paused · \(reason.label)"
        }
    }
}

public struct PowerSnapshot: Equatable, Sendable {
    public var isOnBattery: Bool
    public var batteryPercent: Int?
    public var isCharging: Bool
    public var isLowPowerMode: Bool
    public var thermalState: ProcessInfo.ThermalState
    public var isScreenLocked: Bool
    public var isDisplayAsleep: Bool

    public init(
        isOnBattery: Bool = false,
        batteryPercent: Int? = nil,
        isCharging: Bool = false,
        isLowPowerMode: Bool = false,
        thermalState: ProcessInfo.ThermalState = .nominal,
        isScreenLocked: Bool = false,
        isDisplayAsleep: Bool = false
    ) {
        self.isOnBattery = isOnBattery
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.isLowPowerMode = isLowPowerMode
        self.thermalState = thermalState
        self.isScreenLocked = isScreenLocked
        self.isDisplayAsleep = isDisplayAsleep
    }

    public var thermalLabel: String {
        switch thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
}

public struct DisplayInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayID: CGDirectDisplayID
    public let name: String
    public let frame: CGRect
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isMain: Bool

    public init(
        id: String,
        displayID: CGDirectDisplayID,
        name: String,
        frame: CGRect,
        pixelWidth: Int,
        pixelHeight: Int,
        isMain: Bool
    ) {
        self.id = id
        self.displayID = displayID
        self.name = name
        self.frame = frame
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isMain = isMain
    }

    public var resolutionText: String {
        "\(pixelWidth)×\(pixelHeight)"
    }
}
