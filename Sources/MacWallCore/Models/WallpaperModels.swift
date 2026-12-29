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
    public let id: UUID
    public var name: String
    public var filePath: String
    public var thumbnailPath: String?
    public var durationSeconds: Double
    public var width: Int
    public var height: Int
    public var fileSizeBytes: Int64
    public var dateAdded: Date
    public var kind: WallpaperKind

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
        kind: WallpaperKind = .video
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
        self.kind = kind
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
        case kind
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.filePath = try container.decode(String.self, forKey: .filePath)
        self.thumbnailPath = try container.decodeIfPresent(String.self, forKey: .thumbnailPath)
        self.durationSeconds = try container.decode(Double.self, forKey: .durationSeconds)
        self.width = try container.decode(Int.self, forKey: .width)
        self.height = try container.decode(Int.self, forKey: .height)
        self.fileSizeBytes = try container.decode(Int64.self, forKey: .fileSizeBytes)
        self.dateAdded = try container.decode(Date.self, forKey: .dateAdded)
        self.kind = try container.decodeIfPresent(WallpaperKind.self, forKey: .kind) ?? .video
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
        launchAtLogin: Bool = false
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
