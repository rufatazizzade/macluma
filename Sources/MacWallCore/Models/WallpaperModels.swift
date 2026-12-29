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
    public var bookmarkData: Data?
    public var isManagedCopy: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case filePath
        case thumbnailPath
        case durationSeconds
        case width
        case height
        case fileSizeBytes
        case dateAdded
        case bookmarkData
        case isManagedCopy
    }

    public init(
        id: UUID = UUID(),
        name: String,
        filePath: String,
        thumbnailPath: String? = nil,
        durationSeconds: Double = 0,
        width: Int = 0,
        height: Int = 0,
        fileSizeBytes: Int64 = 0,
        dateAdded: Date = Date(),
        bookmarkData: Data? = nil,
        isManagedCopy: Bool = false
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
        self.bookmarkData = bookmarkData
        self.isManagedCopy = isManagedCopy
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.filePath = try container.decode(String.self, forKey: .filePath)
        self.thumbnailPath = try container.decodeIfPresent(String.self, forKey: .thumbnailPath)
        self.durationSeconds = try container.decodeIfPresent(Double.self, forKey: .durationSeconds) ?? 0
        self.width = try container.decodeIfPresent(Int.self, forKey: .width) ?? 0
        self.height = try container.decodeIfPresent(Int.self, forKey: .height) ?? 0
        self.fileSizeBytes = try container.decodeIfPresent(Int64.self, forKey: .fileSizeBytes) ?? 0
        self.dateAdded = try container.decodeIfPresent(Date.self, forKey: .dateAdded) ?? Date()
        self.bookmarkData = try container.decodeIfPresent(Data.self, forKey: .bookmarkData)
        self.isManagedCopy = try container.decodeIfPresent(Bool.self, forKey: .isManagedCopy) ?? false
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
    public var copyImportedVideosToLibrary: Bool

    enum CodingKeys: String, CodingKey {
        case pauseOnBattery
        case pauseBelowBatteryPercent
        case pauseOnLowPowerMode
        case pauseOnThermalThrottling
        case pauseWhenOccluded
        case occlusionThreshold
        case pauseOnScreenLock
        case pauseOnDisplaySleep
        case playbackRate
        case muteAudio
        case volume
        case scalingMode
        case syncAcrossDisplays
        case syncStaticWallpaper
        case launchAtLogin
        case copyImportedVideosToLibrary
    }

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
        copyImportedVideosToLibrary: Bool = true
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
        self.copyImportedVideosToLibrary = copyImportedVideosToLibrary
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
        self.copyImportedVideosToLibrary = try container.decodeIfPresent(Bool.self, forKey: .copyImportedVideosToLibrary) ?? defaults.copyImportedVideosToLibrary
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
