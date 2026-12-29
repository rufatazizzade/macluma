import Foundation
import Observation
import AppKit

@MainActor
@Observable
public final class MacWallController {
    public private(set) var wallpapers: [WallpaperItem] = []
    public private(set) var displays: [DisplayInfo] = []
    public private(set) var globalWallpaperID: UUID?
    public private(set) var perDisplayAssignments: [String: UUID] = [:]
    public var settings: PowerOptimizationSettings {
        didSet {
            guard settings != oldValue else { return }
            displayManager.updateSettings(settings)
            updatePlaylistScheduler()
            applyWallpapersToAllDisplays()
            reevaluatePlayback()
            persistState()
        }
    }

    public private(set) var powerSnapshot: PowerSnapshot
    public private(set) var isDarkMode: Bool
    public private(set) var occlusionByDisplay: [String: Double] = [:]
    public private(set) var playbackStateByDisplay: [String: PlaybackState] = [:]
    public private(set) var isManuallyPaused: Bool = false
    public private(set) var isImporting: Bool = false
    public var importErrorMessage: String?

    public let store: WallpaperStore
    private let displayManager: DisplayManager
    private let powerMonitor: PowerMonitor
    private let appearanceMonitor: AppearanceMonitor
    private let playlistScheduler: PlaylistScheduler
    private var occlusionMonitor: OcclusionMonitor?

    public init(store: WallpaperStore = WallpaperStore()) {
        self.store = store
        let persisted = store.loadState()
        self.wallpapers = persisted.wallpapers
        self.globalWallpaperID = persisted.globalWallpaperID
        self.perDisplayAssignments = persisted.perDisplayAssignments
        self.settings = persisted.settings

        self.displayManager = DisplayManager()
        self.displays = displayManager.displays

        self.powerMonitor = PowerMonitor()
        self.powerSnapshot = powerMonitor.snapshot

        self.appearanceMonitor = AppearanceMonitor()
        self.isDarkMode = appearanceMonitor.isDarkMode
        self.playlistScheduler = PlaylistScheduler()

        self.occlusionMonitor = OcclusionMonitor(
            displaysProvider: { [weak self] in self?.displays ?? [] },
            ownWindowsProvider: { [weak self] in self?.displayManager.ownWindowNumbers() ?? [] }
        )

        wireCallbacks()
        updatePlaylistScheduler()
        applyWallpapersToAllDisplays()
        reevaluatePlayback()
    }

    private func wireCallbacks() {
        displayManager.onDisplaysChanged = { [weak self] updatedDisplays in
            guard let self else { return }
            self.displays = updatedDisplays
            self.applyWallpapersToAllDisplays()
            self.occlusionMonitor?.evaluateNow()
            self.reevaluatePlayback()
        }

        powerMonitor.onSnapshotChanged = { [weak self] snapshot in
            guard let self else { return }
            self.powerSnapshot = snapshot
            let asleepOrLocked = snapshot.isDisplayAsleep || snapshot.isScreenLocked
            self.occlusionMonitor?.setSuspended(asleepOrLocked)
            self.updatePlaylistScheduler()
            self.reevaluatePlayback()
        }

        appearanceMonitor.onAppearanceChanged = { [weak self] isDark in
            guard let self else { return }
            self.isDarkMode = isDark
            if self.settings.appearanceSyncEnabled {
                self.applyWallpapersToAllDisplays()
                self.reevaluatePlayback()
            }
        }

        playlistScheduler.onAdvance = { [weak self] in
            self?.advancePlaylistNow()
        }

        occlusionMonitor?.onCoverageChanged = { [weak self] coverage in
            guard let self else { return }
            self.occlusionByDisplay = coverage
            self.reevaluatePlayback()
        }
    }

    public var overallPlaybackState: PlaybackState {
        if displays.isEmpty {
            return .paused(.noWallpaper)
        }
        for display in displays {
            if let state = playbackStateByDisplay[display.id], state.isPlaying {
                return .playing
            }
        }
        if let main = displays.first(where: { $0.isMain }) ?? displays.first,
           let state = playbackStateByDisplay[main.id] {
            return state
        }
        return .paused(.noWallpaper)
    }

    public func assignedWallpaper(forDisplayID displayID: String) -> WallpaperItem? {
        if settings.appearanceSyncEnabled {
            let appearanceID = isDarkMode ? settings.darkModeWallpaperID : settings.lightModeWallpaperID
            if let appearanceID, let match = wallpapers.first(where: { $0.id == appearanceID }) {
                return match
            }
        }

        let targetID: UUID?
        if settings.syncAcrossDisplays {
            targetID = globalWallpaperID
        } else {
            targetID = perDisplayAssignments[displayID] ?? globalWallpaperID
        }
        guard let targetID else { return nil }
        return wallpapers.first(where: { $0.id == targetID })
    }

    public func advancePlaylistNow() {
        guard !wallpapers.isEmpty else { return }
        let validIDs = Set(wallpapers.map(\.id))
        let configuredIDs = settings.playlistWallpaperIDs.filter { validIDs.contains($0) }
        let effectivePlaylist = configuredIDs.isEmpty ? wallpapers.map(\.id) : configuredIDs

        guard let nextID = PlaylistSelector.nextWallpaperID(
            current: globalWallpaperID,
            playlist: effectivePlaylist,
            shuffle: settings.playlistShuffle
        ) else {
            return
        }

        globalWallpaperID = nextID
        playlistScheduler.resetTimer()
        applyWallpapersToAllDisplays()
        reevaluatePlayback()
        persistState()
    }

    public func selectGlobalWallpaper(_ item: WallpaperItem?) {
        globalWallpaperID = item?.id
        applyWallpapersToAllDisplays()
        reevaluatePlayback()
        persistState()
    }

    public func assignWallpaper(_ item: WallpaperItem?, toDisplay displayID: String) {
        if settings.syncAcrossDisplays {
            selectGlobalWallpaper(item)
            return
        }
        if let item {
            perDisplayAssignments[displayID] = item.id
        } else {
            perDisplayAssignments.removeValue(forKey: displayID)
        }
        displayManager.setWallpaper(assignedWallpaper(forDisplayID: displayID), forDisplayID: displayID, settings: settings)
        reevaluatePlayback()
        persistState()
    }

    public func toggleManualPause() {
        isManuallyPaused.toggle()
        reevaluatePlayback()
    }

    public func setManualPaused(_ paused: Bool) {
        isManuallyPaused = paused
        reevaluatePlayback()
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        if LaunchAtLoginManager.setEnabled(enabled) {
            settings.launchAtLogin = enabled
        } else {
            settings.launchAtLogin = LaunchAtLoginManager.isEnabled
        }
    }

    public func importVideos(urls: [URL]) async {
        guard !urls.isEmpty else { return }
        isImporting = true
        importErrorMessage = nil
        defer { isImporting = false }

        var importedCount = 0
        for url in urls {
            // Avoid duplicates by file path
            if let existing = wallpapers.first(where: { $0.filePath == url.path }) {
                if globalWallpaperID == nil {
                    selectGlobalWallpaper(existing)
                }
                continue
            }

            do {
                let item = try await store.importVideo(from: url)
                wallpapers.insert(item, at: 0)
                importedCount += 1
                if globalWallpaperID == nil {
                    globalWallpaperID = item.id
                }
            } catch {
                importErrorMessage = error.localizedDescription
            }
        }

        if importedCount > 0 {
            applyWallpapersToAllDisplays()
            reevaluatePlayback()
            persistState()
        }
    }

    public func removeWallpaper(_ item: WallpaperItem) {
        wallpapers.removeAll { $0.id == item.id }
        store.removeThumbnail(for: item)

        if globalWallpaperID == item.id {
            globalWallpaperID = wallpapers.first?.id
        }
        for (displayID, assignedID) in perDisplayAssignments where assignedID == item.id {
            perDisplayAssignments.removeValue(forKey: displayID)
        }
        if settings.lightModeWallpaperID == item.id {
            settings.lightModeWallpaperID = nil
        }
        if settings.darkModeWallpaperID == item.id {
            settings.darkModeWallpaperID = nil
        }
        if settings.playlistWallpaperIDs.contains(item.id) {
            settings.playlistWallpaperIDs.removeAll { $0 == item.id }
        }

        applyWallpapersToAllDisplays()
        reevaluatePlayback()
        persistState()
    }

    public func shutdown() {
        playlistScheduler.stop()
        occlusionMonitor?.stop()
        displayManager.teardown()
        persistState()
    }

    private func updatePlaylistScheduler() {
        let asleepOrLocked = powerSnapshot.isDisplayAsleep || powerSnapshot.isScreenLocked
        let shouldRun = settings.playlistEnabled && !settings.appearanceSyncEnabled
        playlistScheduler.configure(
            enabled: shouldRun,
            intervalMinutes: settings.playlistIntervalMinutes,
            suspended: asleepOrLocked
        )
    }

    private func applyWallpapersToAllDisplays() {
        for display in displays {
            let wallpaper = assignedWallpaper(forDisplayID: display.id)
            displayManager.setWallpaper(wallpaper, forDisplayID: display.id, settings: settings)
        }
    }

    private func reevaluatePlayback() {
        for display in displays {
            let wallpaper = assignedWallpaper(forDisplayID: display.id)
            let hasValidWallpaper = wallpaper?.fileExists == true
            let coverage = occlusionByDisplay[display.id] ?? 0.0

            let state = PlaybackPolicy.evaluate(
                hasWallpaper: hasValidWallpaper,
                isManuallyPaused: isManuallyPaused,
                power: powerSnapshot,
                occlusionRatio: coverage,
                settings: settings
            )

            playbackStateByDisplay[display.id] = state
            displayManager.setPlaying(state.isPlaying, forDisplayID: display.id)
        }
    }

    private func persistState() {
        let state = AppPersistedState(
            wallpapers: wallpapers,
            globalWallpaperID: globalWallpaperID,
            perDisplayAssignments: perDisplayAssignments,
            settings: settings
        )
        store.saveState(state)
    }
}
