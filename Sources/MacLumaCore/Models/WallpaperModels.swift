import Foundation
import AVFoundation
import QuartzCore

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

    public var contentsGravity: CALayerContentsGravity {
        switch self {
        case .fill: return .resizeAspectFill
        case .fit: return .resizeAspect
        case .stretch: return .resize
        }
    }
}

public enum ShaderPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case auroraWave
    case midnightGradient
    case solarDrift
    case oceanPulse

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auroraWave: return "Aurora Wave"
        case .midnightGradient: return "Midnight Gradient"
        case .solarDrift: return "Solar Drift"
        case .oceanPulse: return "Ocean Pulse"
        }
    }

    public var subtitle: String {
        switch self {
        case .auroraWave: return "Flowing northern lights"
        case .midnightGradient: return "Deep indigo ambient mesh"
        case .solarDrift: return "Warm golden plasma drift"
        case .oceanPulse: return "Bioluminescent sea ripples"
        }
    }

    public var presetIndex: UInt32 {
        switch self {
        case .auroraWave: return 0
        case .midnightGradient: return 1
        case .solarDrift: return 2
        case .oceanPulse: return 3
        }
    }

    public var stableWallpaperID: UUID {
        switch self {
        case .auroraWave:
            return UUID(uuidString: "A1000001-0000-4000-8000-000000000001")!
        case .midnightGradient:
            return UUID(uuidString: "A1000001-0000-4000-8000-000000000002")!
        case .solarDrift:
            return UUID(uuidString: "A1000001-0000-4000-8000-000000000003")!
        case .oceanPulse:
            return UUID(uuidString: "A1000001-0000-4000-8000-000000000004")!
        }
    }

    public var previewColors: [(Double, Double, Double)] {
        switch self {
        case .auroraWave:
            return [(0.04, 0.12, 0.22), (0.08, 0.72, 0.58), (0.36, 0.24, 0.78)]
        case .midnightGradient:
            return [(0.05, 0.06, 0.16), (0.18, 0.12, 0.38), (0.09, 0.26, 0.48)]
        case .solarDrift:
            return [(0.16, 0.05, 0.10), (0.86, 0.34, 0.14), (0.98, 0.74, 0.26)]
        case .oceanPulse:
            return [(0.02, 0.08, 0.18), (0.04, 0.42, 0.62), (0.12, 0.82, 0.78)]
        }
    }
}

public enum WallpaperKind: Codable, Equatable, Hashable, Sendable {
    case video
    case shader(ShaderPreset)
}

public struct WallpaperItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public static let maxDimmingOpacity: Double = 0.80
    public static let dimmingOpacityRange: ClosedRange<Double> = 0.0...maxDimmingOpacity

    public let id: UUID
    public var name: String
    public var filePath: String
    public var thumbnailPath: String?
    public var durationSeconds: Double
    public var width: Int
    public var height: Int
    public var fileSizeBytes: Int64
    public var dateAdded: Date
    public var dimmingOpacity: Double {
        didSet {
            let clamped = Self.clampDimmingOpacity(dimmingOpacity)
            if dimmingOpacity != clamped {
                dimmingOpacity = clamped
            }
        }
    }
    public var isOptimizedForBattery: Bool
    public var bookmarkData: Data?
    public var isManagedCopy: Bool
    public var kind: WallpaperKind
    public var remoteCatalogID: String?

    public static func clampDimmingOpacity(_ value: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        return min(max(value, dimmingOpacityRange.lowerBound), dimmingOpacityRange.upperBound)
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
        dimmingOpacity: Double = 0.0,
        isOptimizedForBattery: Bool = false,
        bookmarkData: Data? = nil,
        isManagedCopy: Bool = false,
        kind: WallpaperKind = .video,
        remoteCatalogID: String? = nil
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
        self.dimmingOpacity = Self.clampDimmingOpacity(dimmingOpacity)
        self.isOptimizedForBattery = isOptimizedForBattery
        self.bookmarkData = bookmarkData
        self.isManagedCopy = isManagedCopy
        self.kind = kind
        self.remoteCatalogID = remoteCatalogID
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case filePath
        case thumbnailPath
        case durationSeconds
        case width
        case height
        case fileSizeBytes
        case dateAdded
        case dimmingOpacity
        case isOptimizedForBattery
        case bookmarkData
        case isManagedCopy
        case kind
        case remoteCatalogID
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
        let decodedDimming = try container.decodeIfPresent(Double.self, forKey: .dimmingOpacity) ?? 0.0
        self.dimmingOpacity = Self.clampDimmingOpacity(decodedDimming)
        self.isOptimizedForBattery = try container.decodeIfPresent(Bool.self, forKey: .isOptimizedForBattery) ?? false
        self.bookmarkData = try container.decodeIfPresent(Data.self, forKey: .bookmarkData)
        self.isManagedCopy = try container.decodeIfPresent(Bool.self, forKey: .isManagedCopy) ?? false
        self.kind = try container.decodeIfPresent(WallpaperKind.self, forKey: .kind) ?? .video
        self.remoteCatalogID = try container.decodeIfPresent(String.self, forKey: .remoteCatalogID)
    }

    public static func shader(_ preset: ShaderPreset) -> WallpaperItem {
        WallpaperItem(
            id: preset.stableWallpaperID,
            name: preset.displayName,
            filePath: "shader://\(preset.rawValue)",
            dateAdded: Date(timeIntervalSince1970: 0),
            kind: .shader(preset)
        )
    }

    public var isBuiltInShader: Bool {
        if case .shader = kind {
            return true
        }
        return false
    }

    public var shaderPreset: ShaderPreset? {
        if case .shader(let preset) = kind {
            return preset
        }
        return nil
    }

    public var fileURL: URL {
        URL(fileURLWithPath: filePath)
    }

    public var thumbnailURL: URL? {
        thumbnailPath.map { URL(fileURLWithPath: $0) }
    }

    public var fileExists: Bool {
        if isBuiltInShader {
            return true
        }
        return FileManager.default.fileExists(atPath: filePath)
    }

    public var resolutionString: String {
        if isBuiltInShader {
            return "Metal · 30fps"
        }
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

public enum AppPauseTrigger: String, Codable, CaseIterable, Identifiable, Sendable {
    case frontmost
    case running

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .frontmost: return "Frontmost"
        case .running: return "Running"
        }
    }
}

public struct AppPauseRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { bundleIdentifier }
    public let bundleIdentifier: String
    public var appName: String
    public var trigger: AppPauseTrigger

    public init(
        bundleIdentifier: String,
        appName: String,
        trigger: AppPauseTrigger = .frontmost
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.trigger = trigger
    }
}

public struct PowerOptimizationSettings: Codable, Equatable, Sendable {
    public static let defaultCatalogServerURL = "https://macluma.swedencentral.cloudapp.azure.com"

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
    public var unloadPlayerAfterPauseSeconds: Int
    public var appPauseRules: [AppPauseRule]
    public var appearanceSyncEnabled: Bool
    public var lightModeWallpaperID: UUID?
    public var darkModeWallpaperID: UUID?
    public var playlistEnabled: Bool
    public var playlistIntervalMinutes: Int
    public var playlistShuffle: Bool
    public var playlistWallpaperIDs: [UUID]
    public var copyImportedVideosToLibrary: Bool
    public var catalogServerURL: String
    public var preferredCatalogQuality: CatalogQualityPreference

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
        unloadPlayerAfterPauseSeconds: Int = 120,
        appPauseRules: [AppPauseRule] = [],
        appearanceSyncEnabled: Bool = false,
        lightModeWallpaperID: UUID? = nil,
        darkModeWallpaperID: UUID? = nil,
        playlistEnabled: Bool = false,
        playlistIntervalMinutes: Int = 15,
        playlistShuffle: Bool = false,
        playlistWallpaperIDs: [UUID] = [],
        copyImportedVideosToLibrary: Bool = true,
        catalogServerURL: String = PowerOptimizationSettings.defaultCatalogServerURL,
        preferredCatalogQuality: CatalogQualityPreference = .hd1080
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
        self.unloadPlayerAfterPauseSeconds = unloadPlayerAfterPauseSeconds
        self.appPauseRules = appPauseRules
        self.appearanceSyncEnabled = appearanceSyncEnabled
        self.lightModeWallpaperID = lightModeWallpaperID
        self.darkModeWallpaperID = darkModeWallpaperID
        self.playlistEnabled = playlistEnabled
        self.playlistIntervalMinutes = playlistIntervalMinutes
        self.playlistShuffle = playlistShuffle
        self.playlistWallpaperIDs = playlistWallpaperIDs
        self.copyImportedVideosToLibrary = copyImportedVideosToLibrary
        self.catalogServerURL = catalogServerURL
        self.preferredCatalogQuality = preferredCatalogQuality
    }

    private enum CodingKeys: String, CodingKey {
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
        case unloadPlayerAfterPauseSeconds
        case appPauseRules
        case appearanceSyncEnabled
        case lightModeWallpaperID
        case darkModeWallpaperID
        case playlistEnabled
        case playlistIntervalMinutes
        case playlistShuffle
        case playlistWallpaperIDs
        case copyImportedVideosToLibrary
        case catalogServerURL
        case preferredCatalogQuality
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
        self.unloadPlayerAfterPauseSeconds = try container.decodeIfPresent(Int.self, forKey: .unloadPlayerAfterPauseSeconds) ?? defaults.unloadPlayerAfterPauseSeconds
        self.appPauseRules = try container.decodeIfPresent([AppPauseRule].self, forKey: .appPauseRules) ?? defaults.appPauseRules
        self.appearanceSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .appearanceSyncEnabled) ?? defaults.appearanceSyncEnabled
        self.lightModeWallpaperID = try container.decodeIfPresent(UUID.self, forKey: .lightModeWallpaperID)
        self.darkModeWallpaperID = try container.decodeIfPresent(UUID.self, forKey: .darkModeWallpaperID)
        self.playlistEnabled = try container.decodeIfPresent(Bool.self, forKey: .playlistEnabled) ?? defaults.playlistEnabled
        self.playlistIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .playlistIntervalMinutes) ?? defaults.playlistIntervalMinutes
        self.playlistShuffle = try container.decodeIfPresent(Bool.self, forKey: .playlistShuffle) ?? defaults.playlistShuffle
        self.playlistWallpaperIDs = try container.decodeIfPresent([UUID].self, forKey: .playlistWallpaperIDs) ?? defaults.playlistWallpaperIDs
        self.copyImportedVideosToLibrary = try container.decodeIfPresent(Bool.self, forKey: .copyImportedVideosToLibrary) ?? defaults.copyImportedVideosToLibrary
        self.catalogServerURL = try container.decodeIfPresent(String.self, forKey: .catalogServerURL) ?? defaults.catalogServerURL
        self.preferredCatalogQuality = try container.decodeIfPresent(CatalogQualityPreference.self, forKey: .preferredCatalogQuality) ?? defaults.preferredCatalogQuality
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
