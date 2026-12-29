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

    @Test func clampsDimmingOpacityToValidRange() {
        #expect(WallpaperItem.clampDimmingOpacity(-0.25) == 0.0)
        #expect(WallpaperItem.clampDimmingOpacity(0.0) == 0.0)
        #expect(WallpaperItem.clampDimmingOpacity(0.35) == 0.35)
        #expect(WallpaperItem.clampDimmingOpacity(0.80) == 0.80)
        #expect(WallpaperItem.clampDimmingOpacity(1.25) == 0.80)
        #expect(WallpaperItem.clampDimmingOpacity(.nan) == 0.0)
        #expect(WallpaperItem.clampDimmingOpacity(.infinity) == 0.0)

        var item = WallpaperItem(name: "Bright", filePath: "/tmp/bright.mp4", dimmingOpacity: 0.95)
        #expect(item.dimmingOpacity == 0.80)

        item.dimmingOpacity = -0.5
        #expect(item.dimmingOpacity == 0.0)

        item.dimmingOpacity = 0.45
        #expect(item.dimmingOpacity == 0.45)
    }

    @Test func decodesLegacyWallpaperItemWithoutDimmingOpacity() throws {
        let id = UUID()
        let legacyJSON = """
        {
          "id": "\(id.uuidString)",
          "name": "Legacy Wallpaper",
          "filePath": "/tmp/legacy.mp4",
          "thumbnailPath": null,
          "durationSeconds": 18.0,
          "width": 1920,
          "height": 1080,
          "fileSizeBytes": 4200000,
          "dateAdded": "2026-01-15T12:00:00Z"
        }
        """

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(WallpaperItem.self, from: Data(legacyJSON.utf8))

        #expect(decoded.id == id)
        #expect(decoded.name == "Legacy Wallpaper")
        #expect(decoded.dimmingOpacity == 0.0)
    }

    @Test func clampsOutOfRangeDimmingOpacityWhenDecoding() throws {
        let id = UUID()
        let outOfRangeJSON = """
        {
          "id": "\(id.uuidString)",
          "name": "Overdimmed",
          "filePath": "/tmp/overdimmed.mp4",
          "durationSeconds": 10.0,
          "width": 1920,
          "height": 1080,
          "fileSizeBytes": 1000,
          "dateAdded": "2026-01-15T12:00:00Z",
          "dimmingOpacity": 0.99
        }
        """

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(WallpaperItem.self, from: Data(outOfRangeJSON.utf8))
        #expect(decoded.dimmingOpacity == 0.80)
    }

    @Test func roundTripsDimmingOpacityInStore() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacWallTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = WallpaperStore(baseDirectory: tempDir)
        let item = WallpaperItem(
            name: "Night Sky",
            filePath: "/tmp/night.mp4",
            durationSeconds: 45.0,
            width: 3840,
            height: 2160,
            fileSizeBytes: 8_000_000,
            dimmingOpacity: 0.42
        )

        let state = AppPersistedState(
            wallpapers: [item],
            globalWallpaperID: item.id,
            perDisplayAssignments: [:],
            settings: PowerOptimizationSettings()
        )

        store.saveState(state)
        let loaded = store.loadState()

        #expect(loaded.wallpapers.count == 1)
        #expect(loaded.wallpapers.first?.dimmingOpacity == 0.42)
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
