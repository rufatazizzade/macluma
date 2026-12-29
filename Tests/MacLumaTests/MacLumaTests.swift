import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import Testing
@testable import MacLumaCore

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
            .appendingPathComponent("MacLumaTests-\(UUID().uuidString)", isDirectory: true)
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
            .appendingPathComponent("MacLumaTests-\(UUID().uuidString)", isDirectory: true)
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
        let dir = URL(fileURLWithPath: "/tmp/MacLuma/Optimized", isDirectory: true)
        let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let url = VideoOptimizer.outputURL(for: id, in: dir)

        #expect(url.path == "/tmp/MacLuma/Optimized/AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE-hevc30.mp4")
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

@Suite("Copy-to-Library & Bookmark Tests")
struct CopyToLibraryBookmarkTests {
    @Test func copiesVideoToManagedLibraryAndDeletesOnlyManagedCopies() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacLumaCopyTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storeDir = tempDir.appendingPathComponent("Store", isDirectory: true)
        let externalVideoURL = tempDir.appendingPathComponent("sample.mov")
        try createMinimalTestVideo(at: externalVideoURL)

        let store = WallpaperStore(baseDirectory: storeDir)

        let managedItem = try await store.importVideo(from: externalVideoURL, copyToLibrary: true)
        #expect(managedItem.isManagedCopy == true)
        #expect(managedItem.bookmarkData == nil)
        #expect(FileManager.default.fileExists(atPath: managedItem.filePath))
        #expect(managedItem.filePath.hasPrefix(store.videosDirectory.path))
        #expect(managedItem.filePath.hasSuffix(".mov"))

        store.removeManagedVideo(for: managedItem)
        #expect(!FileManager.default.fileExists(atPath: managedItem.filePath))
        #expect(FileManager.default.fileExists(atPath: externalVideoURL.path))

        let externalItem = try await store.importVideo(from: externalVideoURL, copyToLibrary: false)
        #expect(externalItem.isManagedCopy == false)
        #expect(externalItem.bookmarkData != nil)
        #expect(externalItem.filePath == externalVideoURL.path)

        store.removeManagedVideo(for: externalItem)
        #expect(FileManager.default.fileExists(atPath: externalVideoURL.path))

        let forgedItem = WallpaperItem(
            name: "Forged",
            filePath: externalVideoURL.path,
            isManagedCopy: true
        )
        store.removeManagedVideo(for: forgedItem)
        #expect(FileManager.default.fileExists(atPath: externalVideoURL.path))
    }

    @Test func resolvesBookmarkAfterFileMovedToNewPath() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacLumaBookmarkTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storeDir = tempDir.appendingPathComponent("Store", isDirectory: true)
        let store = WallpaperStore(baseDirectory: storeDir)

        let originalURL = tempDir.appendingPathComponent("original-video.mp4")
        try Data("fake video bytes".utf8).write(to: originalURL)

        let bookmark = try originalURL.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let item = WallpaperItem(
            name: "Moved Video",
            filePath: originalURL.path,
            bookmarkData: bookmark,
            isManagedCopy: false
        )

        #expect(store.resolveBookmark(for: item) == nil)

        let movedDir = tempDir.appendingPathComponent("Relocated", isDirectory: true)
        try FileManager.default.createDirectory(at: movedDir, withIntermediateDirectories: true)
        let movedURL = movedDir.appendingPathComponent("renamed-video.mp4")
        try FileManager.default.moveItem(at: originalURL, to: movedURL)

        #expect(!item.fileExists)

        let resolved = try #require(store.resolveBookmark(for: item))
        let resolvedCanonical = resolved.url.resolvingSymlinksInPath().standardizedFileURL.path
        let expectedCanonical = movedURL.resolvingSymlinksInPath().standardizedFileURL.path
        #expect(resolvedCanonical == expectedCanonical)
    }

    @Test func decodesLegacyWallpaperItemAndSettingsWithoutNewFields() throws {
        let legacyWallpaperJSON = """
        {
          "id": "11111111-2222-3333-4444-555555555555",
          "name": "Legacy Wallpaper",
          "filePath": "/Users/test/Videos/legacy.mp4",
          "thumbnailPath": "/Users/test/Thumbnails/legacy.jpg",
          "durationSeconds": 15.0,
          "width": 1920,
          "height": 1080,
          "fileSizeBytes": 4096000,
          "dateAdded": "2026-01-01T00:00:00Z"
        }
        """

        let legacySettingsJSON = """
        {
          "pauseOnBattery": true,
          "pauseBelowBatteryPercent": 15,
          "pauseOnLowPowerMode": false,
          "pauseOnThermalThrottling": true,
          "pauseWhenOccluded": true,
          "occlusionThreshold": 0.8,
          "pauseOnScreenLock": true,
          "pauseOnDisplaySleep": false,
          "playbackRate": 1.25,
          "muteAudio": false,
          "volume": 0.5,
          "scalingMode": "fit",
          "syncAcrossDisplays": false,
          "launchAtLogin": true
        }
        """

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let item = try decoder.decode(WallpaperItem.self, from: Data(legacyWallpaperJSON.utf8))
        #expect(item.name == "Legacy Wallpaper")
        #expect(item.bookmarkData == nil)
        #expect(item.isManagedCopy == false)

        let settings = try decoder.decode(PowerOptimizationSettings.self, from: Data(legacySettingsJSON.utf8))
        #expect(settings.pauseOnBattery == true)
        #expect(settings.pauseBelowBatteryPercent == 15)
        #expect(settings.scalingMode == .fit)
        #expect(settings.launchAtLogin == true)
        #expect(settings.copyImportedVideosToLibrary == true)
    }

    private func createMinimalTestVideo(at url: URL) throws {
        func u16(_ v: UInt16) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
        func u32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
        func atom(_ type: String, _ body: Data) -> Data {
            var d = u32(UInt32(8 + body.count))
            d.append(contentsOf: type.utf8)
            d.append(body)
            return d
        }
        func fullAtom(_ type: String, version: UInt8 = 0, flags: UInt32 = 0, _ body: Data) -> Data {
            var header = Data([version, UInt8((flags >> 16) & 0xFF), UInt8((flags >> 8) & 0xFF), UInt8(flags & 0xFF)])
            header.append(body)
            return atom(type, header)
        }
        let identityMatrix: Data = {
            var m = Data()
            m.append(u32(0x00010000)); m.append(u32(0)); m.append(u32(0))
            m.append(u32(0)); m.append(u32(0x00010000)); m.append(u32(0))
            m.append(u32(0)); m.append(u32(0)); m.append(u32(0x40000000))
            return m
        }()

        let ftyp = atom("ftyp", Data("qt  ".utf8) + u32(0) + Data("qt  ".utf8))
        let pixelBytes = Data(repeating: 0xFF, count: 4 * 4 * 4)
        let mdat = atom("mdat", pixelBytes)
        let mdatDataOffset = UInt32(ftyp.count + 8)

        var mvhdBody = Data()
        mvhdBody.append(u32(0)); mvhdBody.append(u32(0))
        mvhdBody.append(u32(600)); mvhdBody.append(u32(600))
        mvhdBody.append(u32(0x00010000))
        mvhdBody.append(u16(0x0100))
        mvhdBody.append(Data(count: 10))
        mvhdBody.append(identityMatrix)
        mvhdBody.append(Data(count: 24))
        mvhdBody.append(u32(2))
        let mvhd = fullAtom("mvhd", mvhdBody)

        var tkhdBody = Data()
        tkhdBody.append(u32(0)); tkhdBody.append(u32(0))
        tkhdBody.append(u32(1)); tkhdBody.append(u32(0))
        tkhdBody.append(u32(600))
        tkhdBody.append(Data(count: 8))
        tkhdBody.append(u16(0)); tkhdBody.append(u16(0))
        tkhdBody.append(u16(0)); tkhdBody.append(u16(0))
        tkhdBody.append(identityMatrix)
        tkhdBody.append(u32(4 << 16)); tkhdBody.append(u32(4 << 16))
        let tkhd = fullAtom("tkhd", flags: 0x03, tkhdBody)

        var mdhdBody = Data()
        mdhdBody.append(u32(0)); mdhdBody.append(u32(0))
        mdhdBody.append(u32(600)); mdhdBody.append(u32(600))
        mdhdBody.append(u16(0)); mdhdBody.append(u16(0))
        let mdhd = fullAtom("mdhd", mdhdBody)

        var hdlrBody = Data()
        hdlrBody.append(contentsOf: "mhlr".utf8)
        hdlrBody.append(contentsOf: "vide".utf8)
        hdlrBody.append(Data(count: 12))
        hdlrBody.append(0)
        let hdlr = fullAtom("hdlr", hdlrBody)

        let vmhd = fullAtom("vmhd", flags: 1, Data(count: 8))
        let dref = fullAtom("dref", u32(1) + fullAtom("alis", flags: 1, Data()))
        let dinf = atom("dinf", dref)

        var rawEntryBody = Data()
        rawEntryBody.append(Data(count: 6))
        rawEntryBody.append(u16(1))
        rawEntryBody.append(u16(0)); rawEntryBody.append(u16(0))
        rawEntryBody.append(Data(count: 12))
        rawEntryBody.append(u16(4)); rawEntryBody.append(u16(4))
        rawEntryBody.append(u32(0x00480000)); rawEntryBody.append(u32(0x00480000))
        rawEntryBody.append(u32(0))
        rawEntryBody.append(u16(1))
        rawEntryBody.append(Data(count: 32))
        rawEntryBody.append(u16(32))
        rawEntryBody.append(u16(0xFFFF))
        let stsd = fullAtom("stsd", u32(1) + atom("raw ", rawEntryBody))
        let stts = fullAtom("stts", u32(1) + u32(1) + u32(600))
        let stsc = fullAtom("stsc", u32(1) + u32(1) + u32(1) + u32(1))
        let stsz = fullAtom("stsz", u32(UInt32(pixelBytes.count)) + u32(1))
        let stco = fullAtom("stco", u32(1) + u32(mdatDataOffset))

        let stbl = atom("stbl", stsd + stts + stsc + stsz + stco)
        let minf = atom("minf", vmhd + dinf + stbl)
        let mdia = atom("mdia", mdhd + hdlr + minf)
        let trak = atom("trak", tkhd + mdia)
        let moov = atom("moov", mvhd + trak)

        try (ftyp + mdat + moov).write(to: url)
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
            .appendingPathComponent("MacLumaSyncTests-\(UUID().uuidString)", isDirectory: true)
        let syncer = StaticWallpaperSyncer(baseDirectory: tempDir)
        let id = UUID()

        let url = syncer.cachedFrameURL(for: id)
        #expect(url.deletingLastPathComponent().lastPathComponent == "StaticFrames")
        #expect(url.lastPathComponent == "\(id.uuidString).jpg")
    }

    @Test func staticWallpaperSyncerSkipsBuiltInShaders() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacLumaSyncShaderTests-\(UUID().uuidString)", isDirectory: true)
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

@Suite("Catalog & Discover Tests")
struct CatalogTests {
    @Test func decodesFullCatalogResponseWithCampaignsAndVariants() throws {
        let json = """
        {
          "version": 1,
          "updatedAt": "2026-12-29T06:00:00Z",
          "categories": ["Nature", "Space", "Abstract", "Minimal", "City", "Night"],
          "campaigns": [
            {
              "id": "winter-2026",
              "title": "Northern Lights Collection",
              "subtitle": "Hand-picked aurora loops encoded in HEVC 30fps.",
              "badge": "Featured",
              "accentHex": "#2DD4BF",
              "ctaLabel": "Explore Nature",
              "targetCategory": "Nature",
              "wallpaperIDs": ["aurora-borealis"],
              "startsAt": "2026-12-01T00:00:00Z",
              "endsAt": "2027-01-31T23:59:59Z"
            }
          ],
          "wallpapers": [
            {
              "id": "aurora-borealis",
              "title": "Aurora Borealis",
              "author": "MacLuma Studio",
              "category": "Nature",
              "tags": ["aurora", "night", "nordic"],
              "durationSeconds": 24.0,
              "width": 3840,
              "height": 2160,
              "isFeatured": true,
              "downloadCount": 128,
              "thumbnailURL": "/media/thumbs/aurora-borealis.jpg",
              "previewURL": "/media/previews/aurora-borealis.mp4",
              "variants": {
                "hd1080": {
                  "url": "/media/videos/aurora-borealis-1080p.mp4",
                  "sizeBytes": 12345678,
                  "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
                  "width": 1920,
                  "height": 1080
                },
                "uhd4k": {
                  "url": "/media/videos/aurora-borealis-4k.mp4",
                  "sizeBytes": 45678901,
                  "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
                  "width": 3840,
                  "height": 2160
                }
              },
              "createdAt": "2026-12-20T12:30:00Z"
            },
            {
              "id": "minimal-waves",
              "title": "Minimal Waves",
              "author": "Studio Two",
              "category": "Minimal",
              "tags": [],
              "durationSeconds": 15.0,
              "width": 1920,
              "height": 1080,
              "isFeatured": false,
              "downloadCount": 0,
              "thumbnailURL": "https://cdn.example.com/thumbs/minimal.jpg",
              "previewURL": null,
              "variants": {
                "hd1080": {
                  "url": "https://cdn.example.com/videos/minimal-1080p.mp4",
                  "sizeBytes": 5432100,
                  "sha256": null,
                  "width": 1920,
                  "height": 1080
                },
                "uhd4k": null
              },
              "createdAt": "2026-12-28T08:15:30.500Z"
            }
          ]
        }
        """

        let decoder = CatalogClient.makeJSONDecoder()
        let response = try decoder.decode(CatalogResponse.self, from: Data(json.utf8))

        #expect(response.version == 1)
        #expect(response.updatedAt != nil)
        #expect(response.categories == ["Nature", "Space", "Abstract", "Minimal", "City", "Night"])
        #expect(response.campaigns.count == 1)
        #expect(response.wallpapers.count == 2)

        let campaign = try #require(response.campaigns.first)
        #expect(campaign.id == "winter-2026")
        #expect(campaign.accentHex == "#2DD4BF")
        #expect(campaign.targetCategory == "Nature")
        #expect(campaign.wallpaperIDs == ["aurora-borealis"])
        #expect(campaign.startsAt != nil)
        #expect(campaign.endsAt != nil)

        let first = response.wallpapers[0]
        #expect(first.id == "aurora-borealis")
        #expect(first.isFeatured == true)
        #expect(first.downloadCount == 128)
        #expect(first.previewURL == "/media/previews/aurora-borealis.mp4")
        #expect(first.variants.uhd4k?.sizeBytes == 45678901)
        #expect(first.preferredVariant(for: .hd1080).key == "hd1080")
        #expect(first.preferredVariant(for: .uhd4k).key == "uhd4k")

        let second = response.wallpapers[1]
        #expect(second.previewURL == nil)
        #expect(second.variants.uhd4k == nil)
        // Falls back to hd1080 when 4K variant is absent
        #expect(second.preferredVariant(for: .uhd4k).key == "hd1080")
    }

    @Test func resolvesRelativeAndAbsoluteCatalogURLs() throws {
        let baseNoSlash = try #require(URL(string: "https://macluma.westeurope.cloudapp.azure.com"))
        let baseWithSlash = try #require(URL(string: "https://macluma.westeurope.cloudapp.azure.com/"))

        #expect(
            CatalogURLResolver.resolve("/media/thumbs/aurora.jpg", baseURL: baseNoSlash)?.absoluteString
                == "https://macluma.westeurope.cloudapp.azure.com/media/thumbs/aurora.jpg"
        )
        #expect(
            CatalogURLResolver.resolve("/media/thumbs/aurora.jpg", baseURL: baseWithSlash)?.absoluteString
                == "https://macluma.westeurope.cloudapp.azure.com/media/thumbs/aurora.jpg"
        )
        #expect(
            CatalogURLResolver.resolve("media/thumbs/aurora.jpg", baseURL: baseNoSlash)?.absoluteString
                == "https://macluma.westeurope.cloudapp.azure.com/media/thumbs/aurora.jpg"
        )
        #expect(
            CatalogURLResolver.resolve("media/thumbs/aurora.jpg", baseURL: baseWithSlash)?.absoluteString
                == "https://macluma.westeurope.cloudapp.azure.com/media/thumbs/aurora.jpg"
        )
        #expect(
            CatalogURLResolver.resolve("https://cdn.example.com/v1/video.mp4", baseURL: baseNoSlash)?.absoluteString
                == "https://cdn.example.com/v1/video.mp4"
        )
        #expect(
            CatalogURLResolver.resolve("http://localhost:8080/media/a.mp4", baseURL: baseWithSlash)?.absoluteString
                == "http://localhost:8080/media/a.mp4"
        )
        #expect(CatalogURLResolver.resolve("   ", baseURL: baseNoSlash) == nil)

        #expect(
            CatalogURLResolver.normalizedBaseURL(from: "macluma.westeurope.cloudapp.azure.com")?.absoluteString
                == "https://macluma.westeurope.cloudapp.azure.com"
        )
        #expect(CatalogURLResolver.normalizedBaseURL(from: "") == nil)
    }

    @Test func computesAndVerifiesSHA256Checksums() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacLumaChecksumTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("sample.bin")
        try Data("hello macluma".utf8).write(to: fileURL)

        let digest = try CatalogClient.sha256Hex(of: fileURL)
        // SHA-256 of "hello macluma"
        #expect(digest.count == 64)
        #expect(CatalogClient.verifyChecksum(fileURL: fileURL, expectedHex: digest) == true)
        #expect(CatalogClient.verifyChecksum(fileURL: fileURL, expectedHex: digest.uppercased()) == true)
        #expect(CatalogClient.verifyChecksum(fileURL: fileURL, expectedHex: "0000000000000000000000000000000000000000000000000000000000000000") == false)
        #expect(CatalogClient.verifyChecksum(fileURL: fileURL, expectedHex: nil) == true)
        #expect(CatalogClient.verifyChecksum(fileURL: fileURL, expectedHex: "   ") == true)
    }

    @Test func decodesLegacyWallpaperItemAndSettingsBackwardCompatibly() throws {
        let legacyWallpaperJSON = """
        {
          "id": "22222222-3333-4444-5555-666666666666",
          "name": "Local Video",
          "filePath": "/tmp/local.mp4",
          "durationSeconds": 12.0,
          "width": 1920,
          "height": 1080,
          "fileSizeBytes": 2048,
          "dateAdded": "2026-01-01T00:00:00Z"
        }
        """

        let legacySettingsJSON = """
        {
          "pauseOnBattery": false,
          "pauseBelowBatteryPercent": 20,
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

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decodedItem = try decoder.decode(WallpaperItem.self, from: Data(legacyWallpaperJSON.utf8))
        #expect(decodedItem.remoteCatalogID == nil)

        let decodedSettings = try decoder.decode(PowerOptimizationSettings.self, from: Data(legacySettingsJSON.utf8))
        #expect(decodedSettings.catalogServerURL == PowerOptimizationSettings.defaultCatalogServerURL)
        #expect(decodedSettings.preferredCatalogQuality == .hd1080)

        // Round-trip with populated catalog fields
        var customSettings = PowerOptimizationSettings()
        customSettings.catalogServerURL = "https://macluma.westeurope.cloudapp.azure.com"
        customSettings.preferredCatalogQuality = .uhd4k

        let encodedSettings = try JSONEncoder().encode(customSettings)
        let roundTrippedSettings = try JSONDecoder().decode(PowerOptimizationSettings.self, from: encodedSettings)
        #expect(roundTrippedSettings.catalogServerURL == "https://macluma.westeurope.cloudapp.azure.com")
        #expect(roundTrippedSettings.preferredCatalogQuality == .uhd4k)

        let catalogItem = WallpaperItem(
            name: "Aurora Borealis",
            filePath: "/tmp/aurora.mp4",
            isOptimizedForBattery: true,
            isManagedCopy: true,
            remoteCatalogID: "aurora-borealis"
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encodedItem = try encoder.encode(catalogItem)
        let roundTrippedItem = try decoder.decode(WallpaperItem.self, from: encodedItem)
        #expect(roundTrippedItem.remoteCatalogID == "aurora-borealis")
    }
}
