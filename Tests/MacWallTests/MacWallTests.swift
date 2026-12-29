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

    @Test func copiesVideoToManagedLibraryAndDeletesOnlyManagedCopies() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacWallCopyTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storeDir = tempDir.appendingPathComponent("Store", isDirectory: true)
        let externalVideoURL = tempDir.appendingPathComponent("sample.mov")
        try createMinimalTestVideo(at: externalVideoURL)

        let store = WallpaperStore(baseDirectory: storeDir)

        // 1. Copy-to-library import
        let managedItem = try await store.importVideo(from: externalVideoURL, copyToLibrary: true)
        #expect(managedItem.isManagedCopy == true)
        #expect(managedItem.bookmarkData == nil)
        #expect(FileManager.default.fileExists(atPath: managedItem.filePath))
        #expect(managedItem.filePath.hasPrefix(store.videosDirectory.path))
        #expect(managedItem.filePath.hasSuffix(".mov"))

        // Deleting managed copy removes the copy in videosDirectory, NOT the source file
        store.removeManagedVideo(for: managedItem)
        #expect(!FileManager.default.fileExists(atPath: managedItem.filePath))
        #expect(FileManager.default.fileExists(atPath: externalVideoURL.path))

        // 2. External reference import (bookmark mode)
        let externalItem = try await store.importVideo(from: externalVideoURL, copyToLibrary: false)
        #expect(externalItem.isManagedCopy == false)
        #expect(externalItem.bookmarkData != nil)
        #expect(externalItem.filePath == externalVideoURL.path)

        // Removing external wallpaper MUST NOT delete the user's external file
        store.removeManagedVideo(for: externalItem)
        #expect(FileManager.default.fileExists(atPath: externalVideoURL.path))

        // Safety check: even if isManagedCopy is erroneously true for a path outside videosDirectory, never delete it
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
            .appendingPathComponent("MacWallBookmarkTests-\(UUID().uuidString)", isDirectory: true)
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

        // While file still exists at original path, no resolution is needed
        #expect(store.resolveBookmark(for: item) == nil)

        // Move file to a new subdirectory and rename it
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
        // Build a minimal, valid 4x4 1-frame uncompressed QuickTime .mov in pure Swift
        // so tests never depend on hardware VideoToolbox encoders.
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
        let pixelBytes = Data(repeating: 0xFF, count: 4 * 4 * 4) // 4x4 ARGB
        let mdat = atom("mdat", pixelBytes)
        let mdatDataOffset = UInt32(ftyp.count + 8)

        var mvhdBody = Data()
        mvhdBody.append(u32(0)); mvhdBody.append(u32(0)) // creation, modification
        mvhdBody.append(u32(600)); mvhdBody.append(u32(600)) // timescale, duration (1s)
        mvhdBody.append(u32(0x00010000)) // preferred rate 1.0
        mvhdBody.append(u16(0x0100)) // preferred volume 1.0
        mvhdBody.append(Data(count: 10)) // reserved
        mvhdBody.append(identityMatrix)
        mvhdBody.append(Data(count: 24)) // pre-defined
        mvhdBody.append(u32(2)) // nextTrackID
        let mvhd = fullAtom("mvhd", mvhdBody)

        var tkhdBody = Data()
        tkhdBody.append(u32(0)); tkhdBody.append(u32(0)) // creation, modification
        tkhdBody.append(u32(1)); tkhdBody.append(u32(0)) // trackID, reserved
        tkhdBody.append(u32(600)) // duration
        tkhdBody.append(Data(count: 8)) // reserved
        tkhdBody.append(u16(0)); tkhdBody.append(u16(0)) // layer, altGroup
        tkhdBody.append(u16(0)); tkhdBody.append(u16(0)) // volume, reserved
        tkhdBody.append(identityMatrix)
        tkhdBody.append(u32(4 << 16)); tkhdBody.append(u32(4 << 16)) // width 4, height 4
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
        rawEntryBody.append(Data(count: 6)) // reserved
        rawEntryBody.append(u16(1)) // data reference index
        rawEntryBody.append(u16(0)); rawEntryBody.append(u16(0)) // version, revision
        rawEntryBody.append(Data(count: 12)) // vendor, temporal/spatial quality
        rawEntryBody.append(u16(4)); rawEntryBody.append(u16(4)) // width, height
        rawEntryBody.append(u32(0x00480000)); rawEntryBody.append(u32(0x00480000)) // 72 dpi
        rawEntryBody.append(u32(0)) // dataSize
        rawEntryBody.append(u16(1)) // frameCount
        rawEntryBody.append(Data(count: 32)) // compressorName
        rawEntryBody.append(u16(32)) // depth (32-bit ARGB)
        rawEntryBody.append(u16(0xFFFF)) // colorTableID (-1)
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
