import Foundation
import AVFoundation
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

    @Test func pausesWhenMatchedPauseAppIsActive() {
        let state = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: false,
            power: PowerSnapshot(),
            occlusionRatio: 0.95,
            settings: PowerOptimizationSettings(),
            matchedPauseAppName: "Xcode"
        )
        #expect(state == .paused(.pausedApp(name: "Xcode")))
        #expect(PauseReason.pausedApp(name: "Xcode").label == "Paused for Xcode")
        #expect(PauseReason.pausedApp(name: "Xcode").symbolName == "app.badge.checkmark")

        let manualOverride = PlaybackPolicy.evaluate(
            hasWallpaper: true,
            isManuallyPaused: true,
            power: PowerSnapshot(),
            occlusionRatio: 0,
            settings: PowerOptimizationSettings(),
            matchedPauseAppName: "Xcode"
        )
        #expect(manualOverride == .paused(.manual))
    }
}

@Suite("App Pause Matcher Tests")
struct AppPauseMatcherTests {
    @Test func emptyRulesReturnNil() {
        let matched = AppPauseMatcher.matchingRule(
            rules: [],
            frontmostBundleID: "com.apple.dt.Xcode",
            runningBundleIDs: ["com.apple.dt.Xcode"]
        )
        #expect(matched == nil)
    }

    @Test func frontmostRuleMatchesOnlyWhenFrontmost() {
        let rule = AppPauseRule(
            bundleIdentifier: "com.apple.dt.Xcode",
            appName: "Xcode",
            trigger: .frontmost
        )

        let whenFrontmost = AppPauseMatcher.matchingRule(
            rules: [rule],
            frontmostBundleID: "com.apple.dt.Xcode",
            runningBundleIDs: ["com.apple.dt.Xcode", "com.apple.Safari"]
        )
        #expect(whenFrontmost == rule)

        let whenInBackground = AppPauseMatcher.matchingRule(
            rules: [rule],
            frontmostBundleID: "com.apple.Safari",
            runningBundleIDs: ["com.apple.dt.Xcode", "com.apple.Safari"]
        )
        #expect(whenInBackground == nil)
    }

    @Test func runningRuleMatchesEvenWhenNotFrontmost() {
        let rule = AppPauseRule(
            bundleIdentifier: "us.zoom.xos",
            appName: "Zoom",
            trigger: .running
        )

        let whenRunningInBackground = AppPauseMatcher.matchingRule(
            rules: [rule],
            frontmostBundleID: "com.apple.Safari",
            runningBundleIDs: ["us.zoom.xos", "com.apple.Safari"]
        )
        #expect(whenRunningInBackground == rule)

        let whenNotRunning = AppPauseMatcher.matchingRule(
            rules: [rule],
            frontmostBundleID: "com.apple.Safari",
            runningBundleIDs: ["com.apple.Safari"]
        )
        #expect(whenNotRunning == nil)
    }

    @Test func returnsFirstMatchingRuleInOrder() {
        let frontmostRule = AppPauseRule(
            bundleIdentifier: "com.apple.dt.Xcode",
            appName: "Xcode",
            trigger: .frontmost
        )
        let runningRule = AppPauseRule(
            bundleIdentifier: "us.zoom.xos",
            appName: "Zoom",
            trigger: .running
        )

        let matched = AppPauseMatcher.matchingRule(
            rules: [frontmostRule, runningRule],
            frontmostBundleID: "com.apple.Safari",
            runningBundleIDs: ["com.apple.Safari", "us.zoom.xos", "com.apple.dt.Xcode"]
        )
        #expect(matched == runningRule)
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
        settings.appPauseRules = [
            AppPauseRule(bundleIdentifier: "us.zoom.xos", appName: "Zoom", trigger: .running)
        ]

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
        #expect(decoded.isOptimizedForBattery == false)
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

    @Test func roundTripsWallpaperItemOptimizationFlag() throws {
        let item = WallpaperItem(
            name: "Optimized Aurora",
            filePath: "/tmp/aurora-hevc30.mp4",
            durationSeconds: 20.0,
            width: 3840,
            height: 2160,
            fileSizeBytes: 8_000_000,
            dateAdded: Date(timeIntervalSince1970: 1_767_225_600),
            isOptimizedForBattery: true
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let data = try encoder.encode(item)
        let decoded = try decoder.decode(WallpaperItem.self, from: data)

        #expect(decoded.isOptimizedForBattery == true)
        #expect(decoded == item)
    }

    @Test func decodesLegacySettingsWithoutUnloadDelayUsingDefault() throws {
        let legacyJSON = """
        {
          "pauseOnBattery": true,
          "pauseBelowBatteryPercent": 30,
          "pauseOnLowPowerMode": false,
          "pauseOnThermalThrottling": true,
          "pauseWhenOccluded": true,
          "occlusionThreshold": 0.85,
          "pauseOnScreenLock": true,
          "pauseOnDisplaySleep": false,
          "playbackRate": 0.75,
          "muteAudio": true,
          "volume": 0.25,
          "scalingMode": "fit",
          "syncAcrossDisplays": false,
          "launchAtLogin": true
        }
        """

        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(PowerOptimizationSettings.self, from: data)

        #expect(decoded.unloadPlayerAfterPauseSeconds == 120)
        #expect(decoded.pauseOnBattery == true)
        #expect(decoded.pauseBelowBatteryPercent == 30)
        #expect(decoded.pauseOnLowPowerMode == false)
        #expect(decoded.occlusionThreshold == 0.85)
        #expect(decoded.pauseOnDisplaySleep == false)
        #expect(decoded.playbackRate == 0.75)
        #expect(decoded.scalingMode == .fit)
        #expect(decoded.syncAcrossDisplays == false)
        #expect(decoded.launchAtLogin == true)
    }

    @Test func persistsCustomUnloadDelayValues() throws {
        for delay in [0, 30, 60, 120, 300] {
            var settings = PowerOptimizationSettings()
            settings.unloadPlayerAfterPauseSeconds = delay

            let encoded = try JSONEncoder().encode(settings)
            let decoded = try JSONDecoder().decode(PowerOptimizationSettings.self, from: encoded)

            #expect(decoded.unloadPlayerAfterPauseSeconds == delay)
        }
    }

    @Test func scalingModeMapsToMatchingContentsGravity() {
        #expect(VideoScalingMode.fill.contentsGravity == .resizeAspectFill)
        #expect(VideoScalingMode.fit.contentsGravity == .resizeAspect)
        #expect(VideoScalingMode.stretch.contentsGravity == .resize)
    }

    @Test @MainActor func videoWallpaperViewConfiguresUnloadDelay() {
        let view = VideoWallpaperView(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
        #expect(view.unloadDelaySeconds == 120)
        #expect(view.isMemoryUnloaded == false)

        view.updateSettings(scaling: .fit, rate: 1.0, muted: true, volume: 0.0, unloadDelaySeconds: 30)
        #expect(view.unloadDelaySeconds == 30)

        view.updateSettings(scaling: .stretch, rate: 1.0, muted: true, volume: 0.0, unloadDelaySeconds: 0)
        #expect(view.unloadDelaySeconds == 0)

        view.updateSettings(scaling: .fill, rate: 1.0, muted: true, volume: 0.0, unloadDelaySeconds: -10)
        #expect(view.unloadDelaySeconds == 0)
    }
}

@Suite("Video Optimizer Tests")
struct VideoOptimizerTests {
    @Test func selects1080pPresetForStandardAndHDResolutions() {
        #expect(VideoOptimizer.recommendedPreset(width: 1920, height: 1080) == AVAssetExportPresetHEVC1920x1080)
        #expect(VideoOptimizer.recommendedPreset(width: 1280, height: 720) == AVAssetExportPresetHEVC1920x1080)
        #expect(VideoOptimizer.recommendedPreset(width: 1080, height: 1920) == AVAssetExportPresetHEVC1920x1080)
        #expect(VideoOptimizer.recommendedPreset(width: 0, height: 0) == AVAssetExportPresetHEVC1920x1080)
    }

    @Test func selects4KPresetForResolutionsAbove1080p() {
        #expect(VideoOptimizer.recommendedPreset(width: 3840, height: 2160) == AVAssetExportPresetHEVC3840x2160)
        #expect(VideoOptimizer.recommendedPreset(width: 2560, height: 1440) == AVAssetExportPresetHEVC3840x2160)
        #expect(VideoOptimizer.recommendedPreset(width: 2160, height: 3840) == AVAssetExportPresetHEVC3840x2160)
    }

    @Test func computesTargetFrameDurationForMaxFPS() {
        let defaultDuration = VideoOptimizer.targetFrameDuration()
        #expect(defaultDuration == CMTime(value: 1, timescale: 30))

        let fps24 = VideoOptimizer.targetFrameDuration(maxFPS: 24)
        #expect(fps24 == CMTime(value: 1, timescale: 24))

        let clamped = VideoOptimizer.targetFrameDuration(maxFPS: 0)
        #expect(clamped == CMTime(value: 1, timescale: 1))
    }

    @Test func constructsExpectedOptimizedOutputURL() {
        let dir = URL(fileURLWithPath: "/tmp/MacWall/Optimized", isDirectory: true)
        let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let url = VideoOptimizer.outputURL(for: id, in: dir)

        #expect(url.path == "/tmp/MacWall/Optimized/AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE-hevc30.mp4")
    }

    @Test func decodesLegacySettingsWithoutAppPauseRules() throws {
        let legacyJSON = """
        {
            "pauseOnBattery": true,
            "pauseBelowBatteryPercent": 15,
            "pauseOnLowPowerMode": true,
            "pauseOnThermalThrottling": true,
            "pauseWhenOccluded": true,
            "occlusionThreshold": 0.9,
            "pauseOnScreenLock": true,
            "pauseOnDisplaySleep": true,
            "playbackRate": 1.0,
            "muteAudio": true,
            "volume": 0.0,
            "scalingMode": "fill",
            "syncAcrossDisplays": true,
            "launchAtLogin": false
        }
        """
        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(PowerOptimizationSettings.self, from: data)
        #expect(decoded.pauseOnBattery == true)
        #expect(decoded.pauseBelowBatteryPercent == 15)
        #expect(decoded.appPauseRules.isEmpty)
    }

    @Test func decodesLegacyPowerOptimizationSettingsWithDefaults() throws {
        let legacyJSON = """
        {
            "pauseOnBattery": true,
            "pauseBelowBatteryPercent": 15,
            "pauseOnLowPowerMode": false,
            "pauseOnThermalThrottling": true,
            "pauseWhenOccluded": false,
            "occlusionThreshold": 0.75,
            "pauseOnScreenLock": true,
            "pauseOnDisplaySleep": false,
            "playbackRate": 0.5,
            "muteAudio": false,
            "volume": 0.4,
            "scalingMode": "fit",
            "syncAcrossDisplays": false,
            "launchAtLogin": true
        }
        """

        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(PowerOptimizationSettings.self, from: data)

        #expect(decoded.pauseOnBattery == true)
        #expect(decoded.pauseBelowBatteryPercent == 15)
        #expect(decoded.scalingMode == .fit)
        #expect(decoded.launchAtLogin == true)

        // Newly added fields fall back to defaults
        #expect(decoded.appearanceSyncEnabled == false)
        #expect(decoded.lightModeWallpaperID == nil)
        #expect(decoded.darkModeWallpaperID == nil)
        #expect(decoded.playlistEnabled == false)
        #expect(decoded.playlistIntervalMinutes == 15)
        #expect(decoded.playlistShuffle == false)
        #expect(decoded.playlistWallpaperIDs.isEmpty)
    }

    @Test func roundTripsAppearanceAndPlaylistSettings() throws {
        let lightID = UUID()
        let darkID = UUID()
        let playlistIDs = [UUID(), UUID(), UUID()]

        var settings = PowerOptimizationSettings()
        settings.appearanceSyncEnabled = true
        settings.lightModeWallpaperID = lightID
        settings.darkModeWallpaperID = darkID
        settings.playlistEnabled = true
        settings.playlistIntervalMinutes = 30
        settings.playlistShuffle = true
        settings.playlistWallpaperIDs = playlistIDs

        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(PowerOptimizationSettings.self, from: encoded)

        #expect(decoded == settings)
        #expect(decoded.lightModeWallpaperID == lightID)
        #expect(decoded.darkModeWallpaperID == darkID)
        #expect(decoded.playlistIntervalMinutes == 30)
        #expect(decoded.playlistShuffle == true)
        #expect(decoded.playlistWallpaperIDs == playlistIDs)
    }
}

@Suite("Playlist Selector Tests")
struct PlaylistSelectorTests {
    @Test func returnsNilForEmptyPlaylist() {
        let next = PlaylistSelector.nextWallpaperID(
            current: UUID(),
            playlist: [],
            shuffle: false
        )
        #expect(next == nil)

        let nextShuffled = PlaylistSelector.nextWallpaperID(
            current: nil,
            playlist: [],
            shuffle: true
        )
        #expect(nextShuffled == nil)
    }

    @Test func returnsSingleItemForSingleElementPlaylist() {
        let only = UUID()
        #expect(PlaylistSelector.nextWallpaperID(current: nil, playlist: [only], shuffle: false) == only)
        #expect(PlaylistSelector.nextWallpaperID(current: only, playlist: [only], shuffle: false) == only)
        #expect(PlaylistSelector.nextWallpaperID(current: only, playlist: [only], shuffle: true) == only)
    }

    @Test func advancesSequentiallyWithWrapAround() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let list = [a, b, c]

        #expect(PlaylistSelector.nextWallpaperID(current: nil, playlist: list, shuffle: false) == a)
        #expect(PlaylistSelector.nextWallpaperID(current: UUID(), playlist: list, shuffle: false) == a)
        #expect(PlaylistSelector.nextWallpaperID(current: a, playlist: list, shuffle: false) == b)
        #expect(PlaylistSelector.nextWallpaperID(current: b, playlist: list, shuffle: false) == c)
        #expect(PlaylistSelector.nextWallpaperID(current: c, playlist: list, shuffle: false) == a)
    }

    @Test func shuffleAvoidsImmediateRepeat() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let list = [a, b, c]

        for idx in 0..<10 {
            let next = PlaylistSelector.nextWallpaperID(
                current: a,
                playlist: list,
                shuffle: true,
                randomIndex: { count in idx % count }
            )
            #expect(next != nil)
            #expect(next != a)
            #expect(next == b || next == c)
        }

        // Deterministic selection from remaining candidates [b, c]
        #expect(PlaylistSelector.nextWallpaperID(current: a, playlist: list, shuffle: true, randomIndex: { _ in 0 }) == b)
        #expect(PlaylistSelector.nextWallpaperID(current: a, playlist: list, shuffle: true, randomIndex: { _ in 1 }) == c)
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
