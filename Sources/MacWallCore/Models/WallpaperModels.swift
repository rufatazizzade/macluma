import Foundation
import AVFoundation

public enum VideoScalingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case fill
    case fit
    case stretch

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fill: return "Fill Screen"
        case .fit: return "Fit to Screen"
        case .stretch: return "Stretch"
        }
    }

    public var videoGravity: AVLayerVideoGravity {
        switch self {
        case .fill: return .resizeAspectFill
        case .fit: return .resizeAspect
        case .stretch: return .resize
        }
    }
}

public struct WallpaperItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var filePath: String
    public var thumbnailPath: String?
    public var durationSeconds: Double
    public var width: Int
    public var height: Int
    public var fileSizeBytes: Int64
    public var dateAdded: Date

    public init(
        id: UUID = UUID(),
        name: String,
        filePath: String,
        thumbnailPath: String? = nil,
        durationSeconds: Double = 0,
        width: Int = 0,
        height: Int = 0,
        fileSizeBytes: Int64 = 0,
        dateAdded: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.filePath = filePath
        self.thumbnailPath = thumbnailPath
        self.durationSeconds = durationSeconds
        self.width = width
        self.height = height
        self.fileSizeBytes = fileSizeBytes
        self.dateAdded = dateAdded
    }

    public var fileURL: URL {
        URL(fileURLWithPath: filePath)
    }

    public var thumbnailURL: URL? {
        thumbnailPath.map { URL(fileURLWithPath: $0) }
    }

    public var fileExists: Bool {
        FileManager.default.fileExists(atPath: filePath)
    }

    public var resolutionString: String {
        guard width > 0, height > 0 else { return "Unknown" }
        return "\(width)×\(height)"
    }

    public var formattedDuration: String {
        let total = Int(durationSeconds.rounded())
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    public var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }
}

public struct PowerOptimizationSettings: Codable, Equatable, Sendable {
    public var pauseOnBattery: Bool
    public var pauseBelowBatteryPercent: Int
    public var pauseOnLowPowerMode: Bool
    public var pauseOnThermalThrottling: Bool
    public var pauseWhenOccluded: Bool
    public var occlusionThreshold: Double
    public var pauseOnScreenLock: Bool
    public var pauseOnDisplaySleep: Bool
    public var playbackRate: Float
    public var muteAudio: Bool
    public var volume: Float
    public var scalingMode: VideoScalingMode
    public var syncAcrossDisplays: Bool
    public var syncStaticWallpaper: Bool
    public var launchAtLogin: Bool
    public var appearanceSyncEnabled: Bool
    public var lightModeWallpaperID: UUID?
    public var darkModeWallpaperID: UUID?
    public var playlistEnabled: Bool
    public var playlistIntervalMinutes: Int
    public var playlistShuffle: Bool
    public var playlistWallpaperIDs: [UUID]

    public init(
        pauseOnBattery: Bool = false,
        pauseBelowBatteryPercent: Int = 20,
        pauseOnLowPowerMode: Bool = true,
        pauseOnThermalThrottling: Bool = true,
        pauseWhenOccluded: Bool = true,
        occlusionThreshold: Double = 0.90,
        pauseOnScreenLock: Bool = true,
        pauseOnDisplaySleep: Bool = true,
        playbackRate: Float = 1.0,
        muteAudio: Bool = true,
        volume: Float = 0.0,
        scalingMode: VideoScalingMode = .fill,
        syncAcrossDisplays: Bool = true,
        syncStaticWallpaper: Bool = true,
        launchAtLogin: Bool = false,
        appearanceSyncEnabled: Bool = false,
        lightModeWallpaperID: UUID? = nil,
        darkModeWallpaperID: UUID? = nil,
        playlistEnabled: Bool = false,
        playlistIntervalMinutes: Int = 15,
        playlistShuffle: Bool = false,
        playlistWallpaperIDs: [UUID] = []
    ) {
        self.pauseOnBattery = pauseOnBattery
        self.pauseBelowBatteryPercent = pauseBelowBatteryPercent
        self.pauseOnLowPowerMode = pauseOnLowPowerMode
        self.pauseOnThermalThrottling = pauseOnThermalThrottling
        self.pauseWhenOccluded = pauseWhenOccluded
        self.occlusionThreshold = occlusionThreshold
        self.pauseOnScreenLock = pauseOnScreenLock
        self.pauseOnDisplaySleep = pauseOnDisplaySleep
        self.playbackRate = playbackRate
        self.muteAudio = muteAudio
        self.volume = volume
        self.scalingMode = scalingMode
        self.syncAcrossDisplays = syncAcrossDisplays
        self.syncStaticWallpaper = syncStaticWallpaper
        self.launchAtLogin = launchAtLogin
        self.appearanceSyncEnabled = appearanceSyncEnabled
        self.lightModeWallpaperID = lightModeWallpaperID
        self.darkModeWallpaperID = darkModeWallpaperID
        self.playlistEnabled = playlistEnabled
        self.playlistIntervalMinutes = playlistIntervalMinutes
        self.playlistShuffle = playlistShuffle
        self.playlistWallpaperIDs = playlistWallpaperIDs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = PowerOptimizationSettings()
        self.pauseOnBattery = try container.decodeIfPresent(Bool.self, forKey: .pauseOnBattery) ?? defaults.pauseOnBattery
        self.pauseBelowBatteryPercent = try container.decodeIfPresent(Int.self, forKey: .pauseBelowBatteryPercent) ?? defaults.pauseBelowBatteryPercent
        self.pauseOnLowPowerMode = try container.decodeIfPresent(Bool.self, forKey: .pauseOnLowPowerMode) ?? defaults.pauseOnLowPowerMode
        self.pauseOnThermalThrottling = try container.decodeIfPresent(Bool.self, forKey: .pauseOnThermalThrottling) ?? defaults.pauseOnThermalThrottling
        self.pauseWhenOccluded = try container.decodeIfPresent(Bool.self, forKey: .pauseWhenOccluded) ?? defaults.pauseWhenOccluded
        self.occlusionThreshold = try container.decodeIfPresent(Double.self, forKey: .occlusionThreshold) ?? defaults.occlusionThreshold
        self.pauseOnScreenLock = try container.decodeIfPresent(Bool.self, forKey: .pauseOnScreenLock) ?? defaults.pauseOnScreenLock
        self.pauseOnDisplaySleep = try container.decodeIfPresent(Bool.self, forKey: .pauseOnDisplaySleep) ?? defaults.pauseOnDisplaySleep
        self.playbackRate = try container.decodeIfPresent(Float.self, forKey: .playbackRate) ?? defaults.playbackRate
        self.muteAudio = try container.decodeIfPresent(Bool.self, forKey: .muteAudio) ?? defaults.muteAudio
        self.volume = try container.decodeIfPresent(Float.self, forKey: .volume) ?? defaults.volume
        self.scalingMode = try container.decodeIfPresent(VideoScalingMode.self, forKey: .scalingMode) ?? defaults.scalingMode
        self.syncAcrossDisplays = try container.decodeIfPresent(Bool.self, forKey: .syncAcrossDisplays) ?? defaults.syncAcrossDisplays
        self.syncStaticWallpaper = try container.decodeIfPresent(Bool.self, forKey: .syncStaticWallpaper) ?? defaults.syncStaticWallpaper
        self.launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? defaults.launchAtLogin
        self.appearanceSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .appearanceSyncEnabled) ?? defaults.appearanceSyncEnabled
        self.lightModeWallpaperID = try container.decodeIfPresent(UUID.self, forKey: .lightModeWallpaperID)
        self.darkModeWallpaperID = try container.decodeIfPresent(UUID.self, forKey: .darkModeWallpaperID)
        self.playlistEnabled = try container.decodeIfPresent(Bool.self, forKey: .playlistEnabled) ?? defaults.playlistEnabled
        self.playlistIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .playlistIntervalMinutes) ?? defaults.playlistIntervalMinutes
        self.playlistShuffle = try container.decodeIfPresent(Bool.self, forKey: .playlistShuffle) ?? defaults.playlistShuffle
        self.playlistWallpaperIDs = try container.decodeIfPresent([UUID].self, forKey: .playlistWallpaperIDs) ?? defaults.playlistWallpaperIDs
    }
}

public struct AppPersistedState: Codable, Equatable, Sendable {
    public var wallpapers: [WallpaperItem]
    public var globalWallpaperID: UUID?
    public var perDisplayAssignments: [String: UUID]
    public var settings: PowerOptimizationSettings

    public init(
        wallpapers: [WallpaperItem] = [],
        globalWallpaperID: UUID? = nil,
        perDisplayAssignments: [String: UUID] = [:],
        settings: PowerOptimizationSettings = PowerOptimizationSettings()
    ) {
        self.wallpapers = wallpapers
        self.globalWallpaperID = globalWallpaperID
        self.perDisplayAssignments = perDisplayAssignments
        self.settings = settings
    }
}
