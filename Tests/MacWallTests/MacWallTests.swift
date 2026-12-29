import Foundation
import AppKit
import CoreGraphics
import Testing
@testable import MacWallCore

@Suite("Playback Policy Tests")
struct PlaybackPolicyTests {
    @Test func pausesWhenNoWallpaperAssigned() {
        let state = PlaybackPolicy.evaluate(
            hasWallpaper: false,
            isManuallyPaused: false,
            power: PowerSnapshot(),
            occlusionRatio: 0,
            settings: PowerOptimizationSettings()
        )
        #expect(state == .paused(.noWallpaper))
    }

    @Test func manualPauseOverridesEverything() {
        let state = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: true,
            power: PowerSnapshot(isOnBattery: true, isLowPowerMode: true),
            occlusionRatio: 0,
            settings: PowerOptimizationSettings()
        )
        #expect(state == .paused(.manual))
    }

    @Test func pausesOnDisplaySleepAndScreenLock() {
        let sleepState = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(isDisplayAsleep: true),
            occlusionRatio: 0,
            settings: PowerOptimizationSettings()
        )
        #expect(sleepState == .paused(.displayAsleep))

        let lockState = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(isScreenLocked: true),
            occlusionRatio: 0,
            settings: PowerOptimizationSettings()
        )
        #expect(lockState == .paused(.screenLocked))
    }

    @Test func pausesOnLowPowerModeAndThermalThrottling() {
        let lpmState = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(isLowPowerMode: true),
            occlusionRatio: 0,
            settings: PowerOptimizationSettings()
        )
        #expect(lpmState == .paused(.lowPowerMode))

        let thermalState = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(thermalState: .serious),
            occlusionRatio: 0,
            settings: PowerOptimizationSettings()
        )
        #expect(thermalState == .paused(.thermalThrottling))
    }

    @Test func pausesOnBatteryOrLowBatteryThreshold() {
        var settings = PowerOptimizationSettings()
        settings.pauseOnBattery = true

        let onBatteryState = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(isOnBattery: true, batteryPercent: 80),
            occlusionRatio: 0,
            settings: settings
        )
        #expect(onBatteryState == .paused(.onBattery))

        settings.pauseOnBattery = false
        settings.pauseBelowBatteryPercent = 25

        let lowBatteryState = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(isOnBattery: true, batteryPercent: 20),
            occlusionRatio: 0,
            settings: settings
        )
        #expect(lowBatteryState == .paused(.lowBattery(percent: 20)))

        let healthyBatteryState = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(isOnBattery: true, batteryPercent: 60),
            occlusionRatio: 0,
            settings: settings
        )
        #expect(healthyBatteryState == .playing)
    }

    @Test func pausesWhenDisplayOccludedAboveThreshold() {
        var settings = PowerOptimizationSettings()
        settings.pauseWhenOccluded = true
        settings.occlusionThreshold = 0.90

        let occluded = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(),
            occlusionRatio: 0.95,
            settings: settings
        )
        #expect(occluded == .paused(.displayOccluded(coverage: 0.95)))

        let visible = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(),
            occlusionRatio: 0.45,
            settings: settings
        )
        #expect(visible == .playing)
    }
}

@Suite("Occlusion Calculator Tests")
struct OcclusionCalculatorTests {
    let display = CGRect(x: 0, y: 0, width: 1000, height: 1000)

    @Test func emptyWindowsGiveZeroCoverage() {
        let ratio = OcclusionCalculator.coverageRatio(of: display, coveredBy: [])
        #expect(ratio == 0.0)
    }

    @Test func overlappingWindowsDoNotDoubleCount() {
        let w1 = CGRect(x: 0, y: 0, width: 600, height: 1000)
        let w2 = CGRect(x: 200, y: 0, width: 600, height: 1000)
        let ratio = OcclusionCalculator.coverageRatio(of: display, coveredBy: [w1, w2])
        #expect(abs(ratio - 0.8) < 0.001)
    }

    @Test func splitScreenWindowsCoverEntireDisplay() {
        let left = CGRect(x: 0, y: 0, width: 500, height: 1000)
        let right = CGRect(x: 500, y: 0, width: 500, height: 1000)
        let ratio = OcclusionCalculator.coverageRatio(of: display, coveredBy: [left, right])
        #expect(abs(ratio - 1.0) < 0.001)
    }

    @Test func windowsOutsideDisplayAreClipped() {
        let halfOutside = CGRect(x: -500, y: 0, width: 1000, height: 1000)
        let ratio = OcclusionCalculator.coverageRatio(of: display, coveredBy: [halfOutside])
        #expect(abs(ratio - 0.5) < 0.001)
    }
}

@Suite("Wallpaper Store Persistence Tests")
struct WallpaperStoreTests {
    @Test func savesAndLoadsPersistedState() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacWallTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = WallpaperStore(baseDirectory: tempDir)
        let item = WallpaperItem(
            name: "Aurora",
            filePath: "/tmp/aurora.mp4",
            durationSeconds: 32.5,
            width: 3840,
            height: 2160,
            fileSizeBytes: 12_400_000
        )

        var settings = PowerOptimizationSettings()
        settings.pauseOnBattery = true
        settings.occlusionThreshold = 0.85
        settings.scalingMode = .fit

        let state = AppPersistedState(
            wallpapers: [item],
            globalWallpaperID: item.id,
            perDisplayAssignments: ["main": item.id],
            settings: settings
        )

        store.saveState(state)
        let loaded = store.loadState()

        #expect(loaded.wallpapers.count == 1)
        #expect(loaded.wallpapers.first?.name == "Aurora")
        #expect(loaded.globalWallpaperID == item.id)
        #expect(loaded.perDisplayAssignments["main"] == item.id)
        #expect(loaded.settings == settings)
    }
}

@Suite("Metal Shader Wallpaper Tests")
struct MetalShaderWallpaperTests {
    @Test func shaderPresetCasesAreCompleteAndUnique() {
        let presets = ShaderPreset.allCases
        #expect(presets.count == 4)
        #expect(Set(presets.map(\.id)).count == presets.count)
        #expect(Set(presets.map(\.presetIndex)).count == presets.count)
        #expect(Set(presets.map(\.stableWallpaperID)).count == presets.count)
        for preset in presets {
            #expect(!preset.displayName.isEmpty)
            #expect(!preset.subtitle.isEmpty)
            #expect(preset.previewColors.count >= 2)
        }
    }

    @Test func shaderWallpaperItemReportsFileExistsWithoutDiskFile() {
        for preset in ShaderPreset.allCases {
            let item = WallpaperItem.shader(preset)
            #expect(item.isBuiltInShader == true)
            #expect(item.shaderPreset == preset)
            #expect(item.kind == .shader(preset))
            #expect(item.fileExists == true)
            #expect(item.id == preset.stableWallpaperID)
        }

        let missingVideo = WallpaperItem(
            name: "Missing Video",
            filePath: "/nonexistent/path/video-\(UUID().uuidString).mp4"
        )
        #expect(missingVideo.kind == .video)
        #expect(missingVideo.isBuiltInShader == false)
        #expect(missingVideo.shaderPreset == nil)
        #expect(missingVideo.fileExists == false)
    }

    @Test func backwardCompatibleDecodingDefaultsKindToVideoAndPreservesShaders() throws {
        let legacyJSON = """
        {
          "id": "11111111-2222-3333-4444-555555555555",
          "name": "Legacy Video",
          "filePath": "/tmp/legacy.mp4",
          "durationSeconds": 15.0,
          "width": 1920,
          "height": 1080,
          "fileSizeBytes": 4096,
          "dateAdded": "2026-01-01T00:00:00Z"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedLegacy = try decoder.decode(WallpaperItem.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.kind == .video)
        #expect(decodedLegacy.isBuiltInShader == false)
        #expect(decodedLegacy.name == "Legacy Video")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let shaderItem = WallpaperItem.shader(.auroraWave)
        let encoded = try encoder.encode(shaderItem)
        let decodedShader = try decoder.decode(WallpaperItem.self, from: encoded)
        #expect(decodedShader == shaderItem)
        #expect(decodedShader.kind == .shader(.auroraWave))
        #expect(decodedShader.isBuiltInShader == true)
        #expect(decodedShader.fileExists == true)
    }

    @Test func playbackPolicyAppliesToShaderWallpapers() {
        let shaderItem = WallpaperItem.shader(.solarDrift)
        #expect(shaderItem.fileExists == true)

        var settings = PowerOptimizationSettings()
        settings.pauseOnBattery = true
        settings.pauseWhenOccluded = true
        settings.occlusionThreshold = 0.90

        let activeState = PlaybackPolicy.evaluate(
            hasWallpaper: shaderItem.fileExists,
            isManuallyPaused: false,
            power: PowerSnapshot(isOnBattery: false),
            occlusionRatio: 0.25,
            settings: settings
        )
        #expect(activeState == .playing)

        let batteryPaused = PlaybackPolicy.evaluate(
            hasWallpaper: shaderItem.fileExists,
            isManuallyPaused: false,
            power: PowerSnapshot(isOnBattery: true, batteryPercent: 80),
            occlusionRatio: 0.0,
            settings: settings
        )
        #expect(batteryPaused == .paused(.onBattery))

        let occludedPaused = PlaybackPolicy.evaluate(
            hasWallpaper: shaderItem.fileExists,
            isManuallyPaused: false,
            power: PowerSnapshot(isOnBattery: false),
            occlusionRatio: 0.95,
            settings: settings
        )
        #expect(occludedPaused == .paused(.displayOccluded(coverage: 0.95)))

        let lpmPaused = PlaybackPolicy.evaluate(
            hasWallpaper: shaderItem.fileExists,
            isManuallyPaused: false,
            power: PowerSnapshot(isLowPowerMode: true),
            occlusionRatio: 0.0,
            settings: settings
        )
        #expect(lpmPaused == .paused(.lowPowerMode))
    }

    @Test @MainActor func metalShaderViewHandlesLifecycleSafely() {
        let view = MetalShaderWallpaperView(frame: NSRect(x: 0, y: 0, width: 320, height: 180))
        view.loadShader(.oceanPulse, speed: 1.25)
        #expect(view.currentPreset == .oceanPulse)
        view.setPlaying(true)
        #expect(view.isPlaying == true)
        view.updateSpeed(0.75)
        view.setPlaying(false)
        #expect(view.isPlaying == false)
        view.clearShader()
        #expect(view.isPlaying == false)
    }
}

@Suite("Static Wallpaper Syncer & Settings Tests")
struct StaticWallpaperSyncerTests {
    @Test func desktopImageOptionsForFill() {
        let options = StaticWallpaperSyncer.desktopImageOptions(for: .fill)
        let scaling = (options[.imageScaling] as? NSNumber)?.uintValue
        let allowClipping = options[.allowClipping] as? Bool

        #expect(scaling == NSImageScaling.scaleProportionallyUpOrDown.rawValue)
        #expect(allowClipping == true)
    }

    @Test func desktopImageOptionsForFit() {
        let options = StaticWallpaperSyncer.desktopImageOptions(for: .fit)
        let scaling = (options[.imageScaling] as? NSNumber)?.uintValue
        let allowClipping = options[.allowClipping] as? Bool

        #expect(scaling == NSImageScaling.scaleProportionallyUpOrDown.rawValue)
        #expect(allowClipping == false)
    }

    @Test func desktopImageOptionsForStretch() {
        let options = StaticWallpaperSyncer.desktopImageOptions(for: .stretch)
        let scaling = (options[.imageScaling] as? NSNumber)?.uintValue
        let allowClipping = options[.allowClipping] as? Bool

        #expect(scaling == NSImageScaling.scaleAxesIndependently.rawValue)
        #expect(allowClipping == false)
    }

    @Test func cachedFrameURLUsesStaticFramesDirectory() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacWallSyncTests-\(UUID().uuidString)", isDirectory: true)
        let syncer = StaticWallpaperSyncer(baseDirectory: tempDir)
        let id = UUID()

        let url = syncer.cachedFrameURL(for: id)
        #expect(url.deletingLastPathComponent().lastPathComponent == "StaticFrames")
        #expect(url.lastPathComponent == "\(id.uuidString).jpg")
    }

    @Test func staticWallpaperSyncerSkipsBuiltInShaders() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacWallSyncShaderTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let syncer = StaticWallpaperSyncer(baseDirectory: tempDir)

        let frameURL = await syncer.extractOrCachedFrame(for: .shader(.auroraWave))
        #expect(frameURL == nil)
    }

    @Test func powerOptimizationSettingsBackwardCompatibleDecoding() throws {
        // Legacy JSON payload omitting syncStaticWallpaper
        let legacyJSON = """
        {
          "pauseOnBattery": true,
          "pauseBelowBatteryPercent": 15,
          "pauseOnLowPowerMode": true,
          "pauseOnThermalThrottling": true,
          "pauseWhenOccluded": true,
          "occlusionThreshold": 0.85,
          "pauseOnScreenLock": true,
          "pauseOnDisplaySleep": true,
          "playbackRate": 1.0,
          "muteAudio": true,
          "volume": 0.0,
          "scalingMode": "fit",
          "syncAcrossDisplays": false,
          "launchAtLogin": true
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(PowerOptimizationSettings.self, from: legacyJSON)
        #expect(decoded.syncStaticWallpaper == true)
        #expect(decoded.pauseOnBattery == true)
        #expect(decoded.pauseBelowBatteryPercent == 15)
        #expect(decoded.scalingMode == .fit)
        #expect(decoded.syncAcrossDisplays == false)
        #expect(decoded.launchAtLogin == true)
    }

    @Test func powerOptimizationSettingsPreservesExplicitSyncStaticWallpaperFalse() throws {
        var settings = PowerOptimizationSettings()
        settings.syncStaticWallpaper = false

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(PowerOptimizationSettings.self, from: data)
        #expect(decoded.syncStaticWallpaper == false)
    }
}
