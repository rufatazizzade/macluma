import Foundation
import Observation
import AppKit

@MainActor
@Observable
public final class MacLumaController {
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
            let shouldSyncStatic = settings.syncStaticWallpaper && (
                !oldValue.syncStaticWallpaper
                    || settings.scalingMode != oldValue.scalingMode
                    || settings.syncAcrossDisplays != oldValue.syncAcrossDisplays
                    || settings.appearanceSyncEnabled != oldValue.appearanceSyncEnabled
                    || (settings.appearanceSyncEnabled && (
                        settings.lightModeWallpaperID != oldValue.lightModeWallpaperID
                            || settings.darkModeWallpaperID != oldValue.darkModeWallpaperID
                    ))
            )
            if shouldSyncStatic {
                scheduleStaticWallpaperSync()
            }
        }
    }

    public private(set) var powerSnapshot: PowerSnapshot
    public private(set) var isDarkMode: Bool
    public private(set) var occlusionByDisplay: [String: Double] = [:]
    public private(set) var playbackStateByDisplay: [String: PlaybackState] = [:]
    public private(set) var memoryUnloadedByDisplay: [String: Bool] = [:]
    public private(set) var isManuallyPaused: Bool = false
    public private(set) var isImporting: Bool = false
    public private(set) var isSyncingStaticWallpaper: Bool = false
    public var importErrorMessage: String?
    public private(set) var optimizingWallpaperID: UUID?
    public private(set) var optimizationProgress: Double = 0
    public private(set) var catalog: CatalogResponse?
    public private(set) var isLoadingCatalog: Bool = false
    public var catalogErrorMessage: String?
    public private(set) var downloadingCatalogIDs: [String: Double] = [:]

    public let store: WallpaperStore
    private let videoOptimizer: VideoOptimizer
    private let catalogClient: CatalogClient
    private var optimizationTask: Task<Void, Never>?
    private var catalogDownloadTasks: [String: Task<Void, Never>] = [:]
    private let displayManager: DisplayManager
    private let powerMonitor: PowerMonitor
    private let appActivityMonitor: AppActivityMonitor
    private let appearanceMonitor: AppearanceMonitor
    private let playlistScheduler: PlaylistScheduler
    private var occlusionMonitor: OcclusionMonitor?
    private let staticWallpaperSyncer: StaticWallpaperSyncer
    private var staticSyncTask: Task<Void, Never>?

    public init(
        store: WallpaperStore = WallpaperStore(),
        videoOptimizer: VideoOptimizer = VideoOptimizer(),
        catalogClient: CatalogClient? = nil
    ) {
        self.store = store
        self.videoOptimizer = videoOptimizer
        self.catalogClient = catalogClient ?? CatalogClient(cacheDirectory: store.baseDirectory)
        self.staticWallpaperSyncer = StaticWallpaperSyncer(baseDirectory: store.baseDirectory)
        self.catalog = self.catalogClient.readCachedCatalog()
        let persisted = store.loadState()
        self.wallpapers = persisted.wallpapers
        self.globalWallpaperID = persisted.globalWallpaperID
        self.perDisplayAssignments = persisted.perDisplayAssignments
        self.settings = persisted.settings

        self.displayManager = DisplayManager()
        self.displays = displayManager.displays

        self.powerMonitor = PowerMonitor()
        self.powerSnapshot = powerMonitor.snapshot
        self.appActivityMonitor = AppActivityMonitor()

        self.appearanceMonitor = AppearanceMonitor()
        self.isDarkMode = appearanceMonitor.isDarkMode
        self.playlistScheduler = PlaylistScheduler()

        self.occlusionMonitor = OcclusionMonitor(
            displaysProvider: { [weak self] in self?.displays ?? [] },
            ownWindowsProvider: { [weak self] in self?.displayManager.ownWindowNumbers() ?? [] }
        )

        wireCallbacks()
        if resolveBookmarksOnLoad() {
            persistState()
        }
        updatePlaylistScheduler()
        applyWallpapersToAllDisplays()
        reevaluatePlayback()
    }

    private func wireCallbacks() {
        displayManager.onDisplaysChanged = { [weak self] updatedDisplays in
            guard let self else { return }
            self.displays = updatedDisplays
            let activeIDs = Set(updatedDisplays.map(\.id))
            self.memoryUnloadedByDisplay = self.memoryUnloadedByDisplay.filter { activeIDs.contains($0.key) }
            self.applyWallpapersToAllDisplays()
            self.occlusionMonitor?.evaluateNow()
            self.reevaluatePlayback()
        }

        displayManager.onMemoryUnloadStateChanged = { [weak self] displayID, unloaded in
            guard let self else { return }
            self.memoryUnloadedByDisplay[displayID] = unloaded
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
                if self.settings.syncStaticWallpaper {
                    self.scheduleStaticWallpaperSync()
                }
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

        appActivityMonitor.onActivityChanged = { [weak self] in
            guard let self else { return }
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

    public static let builtInShaderWallpapers: [WallpaperItem] = ShaderPreset.allCases.map {
        WallpaperItem.shader($0)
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
            ?? Self.builtInShaderWallpapers.first(where: { $0.id == targetID })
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
        if settings.syncStaticWallpaper {
            scheduleStaticWallpaperSync()
        }
    }

    public func selectGlobalWallpaper(_ item: WallpaperItem?) {
        globalWallpaperID = item?.id
        applyWallpapersToAllDisplays()
        reevaluatePlayback()
        persistState()
        if settings.syncStaticWallpaper {
            scheduleStaticWallpaperSync()
        }
    }

    public func selectShaderPreset(_ preset: ShaderPreset) {
        selectGlobalWallpaper(.shader(preset))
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
        let assigned = assignedWallpaper(forDisplayID: displayID)
        displayManager.setWallpaper(assigned, forDisplayID: displayID, settings: settings)
        reevaluatePlayback()
        persistState()
        if settings.syncStaticWallpaper,
           let assigned,
           !assigned.isBuiltInShader,
           let display = displays.first(where: { $0.id == displayID }) {
            scheduleStaticWallpaperSync(targets: [(display.displayID, assigned)])
        }
    }

    public func syncStaticWallpaperNow() {
        scheduleStaticWallpaperSync()
    }

    public func updateDimmingOpacity(_ opacity: Double, for wallpaperID: UUID) {
        let clamped = WallpaperItem.clampDimmingOpacity(opacity)
        guard let index = wallpapers.firstIndex(where: { $0.id == wallpaperID }) else { return }
        if wallpapers[index].dimmingOpacity != clamped {
            wallpapers[index].dimmingOpacity = clamped
        }

        for display in displays where assignedWallpaper(forDisplayID: display.id)?.id == wallpaperID {
            displayManager.setDimmingOpacity(clamped, forDisplayID: display.id)
        }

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

    public func addAppPauseRule(_ rule: AppPauseRule) {
        guard !settings.appPauseRules.contains(where: { $0.bundleIdentifier == rule.bundleIdentifier }) else {
            return
        }
        settings.appPauseRules.append(rule)
    }

    public func removeAppPauseRule(bundleIdentifier: String) {
        settings.appPauseRules.removeAll { $0.bundleIdentifier == bundleIdentifier }
    }

    public func updateAppPauseRuleTrigger(bundleIdentifier: String, trigger: AppPauseTrigger) {
        guard let index = settings.appPauseRules.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return
        }
        settings.appPauseRules[index].trigger = trigger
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
                let item = try await store.importVideo(from: url, copyToLibrary: settings.copyImportedVideosToLibrary)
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
            if settings.syncStaticWallpaper {
                scheduleStaticWallpaperSync()
            }
        }
    }

    public func optimizeWallpaper(_ item: WallpaperItem) {
        guard optimizingWallpaperID == nil else { return }
        guard item.fileExists else {
            importErrorMessage = "Cannot optimize \"\(item.name)\" because the source file is missing."
            return
        }

        importErrorMessage = nil
        optimizingWallpaperID = item.id
        optimizationProgress = 0

        let sourceURL = item.fileURL
        let targetID = item.id
        let optimizer = videoOptimizer

        let progressHandler: @Sendable (Double) -> Void = { [weak self] progress in
            Task { @MainActor [weak self] in
                guard let self, self.optimizingWallpaperID == targetID else { return }
                self.optimizationProgress = progress
            }
        }

        optimizationTask = Task { [weak self] in
            do {
                let result = try await optimizer.optimize(
                    sourceURL: sourceURL,
                    wallpaperID: targetID,
                    maxFPS: 30,
                    onProgress: progressHandler
                )

                guard let self else { return }
                if let index = self.wallpapers.firstIndex(where: { $0.id == targetID }) {
                    self.wallpapers[index].filePath = result.outputURL.path
                    self.wallpapers[index].width = result.width
                    self.wallpapers[index].height = result.height
                    self.wallpapers[index].fileSizeBytes = result.fileSizeBytes
                    self.wallpapers[index].durationSeconds = result.durationSeconds
                    self.wallpapers[index].isOptimizedForBattery = true

                    self.applyWallpapersToAllDisplays()
                    self.reevaluatePlayback()
                    self.persistState()
                } else {
                    try? FileManager.default.removeItem(at: result.outputURL)
                }

                self.optimizingWallpaperID = nil
                self.optimizationProgress = 0
                self.optimizationTask = nil
            } catch is CancellationError {
                guard let self else { return }
                self.optimizingWallpaperID = nil
                self.optimizationProgress = 0
                self.optimizationTask = nil
            } catch let error as VideoOptimizerError where error == .cancelled {
                guard let self else { return }
                self.optimizingWallpaperID = nil
                self.optimizationProgress = 0
                self.optimizationTask = nil
            } catch {
                guard let self else { return }
                self.importErrorMessage = error.localizedDescription
                self.optimizingWallpaperID = nil
                self.optimizationProgress = 0
                self.optimizationTask = nil
            }
        }
    }

    public func cancelOptimization() {
        optimizationTask?.cancel()
        optimizationTask = nil
        optimizingWallpaperID = nil
        optimizationProgress = 0
    }

    public func removeWallpaper(_ item: WallpaperItem) {
        if optimizingWallpaperID == item.id {
            cancelOptimization()
        }
        wallpapers.removeAll { $0.id == item.id }
        store.removeThumbnail(for: item)
        if item.isOptimizedForBattery && item.filePath.hasPrefix(videoOptimizer.outputDirectory.path) {
            try? FileManager.default.removeItem(atPath: item.filePath)
        }
        store.removeManagedVideo(for: item)
        staticWallpaperSyncer.removeCachedFrame(for: item.id)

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
        if settings.syncStaticWallpaper {
            scheduleStaticWallpaperSync()
        }
    }

    public func isInstalled(catalogWallpaperID: String) -> Bool {
        wallpapers.contains { $0.remoteCatalogID == catalogWallpaperID && $0.fileExists }
    }

    public func installedWallpaper(forCatalogID catalogID: String) -> WallpaperItem? {
        wallpapers.first { $0.remoteCatalogID == catalogID && $0.fileExists }
    }

    public func refreshCatalog() async {
        guard let baseURL = CatalogURLResolver.normalizedBaseURL(from: settings.catalogServerURL) else {
            catalogErrorMessage = "Enter a valid catalog server URL (for example, https://macluma.westeurope.cloudapp.azure.com)."
            return
        }

        isLoadingCatalog = true
        catalogErrorMessage = nil
        defer { isLoadingCatalog = false }

        do {
            let response = try await catalogClient.fetchCatalog(baseURL: baseURL)
            catalog = response
        } catch is CancellationError {
            // Ignore cancellation
        } catch {
            catalogErrorMessage = error.localizedDescription
        }
    }

    public func installCatalogWallpaper(_ item: CatalogWallpaper, quality: CatalogQualityPreference) {
        guard downloadingCatalogIDs[item.id] == nil else { return }
        guard let baseURL = CatalogURLResolver.normalizedBaseURL(from: settings.catalogServerURL) else {
            catalogErrorMessage = "Catalog server URL is not configured."
            return
        }

        let selected = item.preferredVariant(for: quality)
        guard let downloadURL = CatalogURLResolver.resolve(selected.variant.url, baseURL: baseURL) else {
            catalogErrorMessage = "Invalid download URL for \"\(item.title)\"."
            return
        }

        catalogErrorMessage = nil
        downloadingCatalogIDs[item.id] = 0.0

        let client = catalogClient
        let store = self.store
        let catalogID = item.id
        let title = item.title
        let variantKey = selected.key
        let expectedSHA256 = selected.variant.sha256

        let progressHandler: @Sendable (Double) -> Void = { [weak self] progress in
            Task { @MainActor [weak self] in
                guard let self, self.downloadingCatalogIDs[catalogID] != nil else { return }
                self.downloadingCatalogIDs[catalogID] = progress
            }
        }

        let task = Task { [weak self] in
            do {
                let tempURL = try await client.downloadWallpaper(
                    from: downloadURL,
                    expectedSHA256: expectedSHA256,
                    onProgress: progressHandler
                )
                defer { try? FileManager.default.removeItem(at: tempURL) }

                let imported = try await store.importVideo(
                    from: tempURL,
                    copyToLibrary: true,
                    preferredName: title,
                    isOptimizedForBattery: true,
                    remoteCatalogID: catalogID
                )

                guard let self else { return }
                // Replace any previously installed copy of the same catalog wallpaper
                let staleItems = self.wallpapers.filter { $0.remoteCatalogID == catalogID }
                for stale in staleItems {
                    self.store.removeThumbnail(for: stale)
                    self.store.removeManagedVideo(for: stale)
                }
                self.wallpapers.removeAll { $0.remoteCatalogID == catalogID }
                self.wallpapers.insert(imported, at: 0)

                if self.globalWallpaperID == nil {
                    self.globalWallpaperID = imported.id
                    self.applyWallpapersToAllDisplays()
                    self.reevaluatePlayback()
                    if self.settings.syncStaticWallpaper {
                        self.scheduleStaticWallpaperSync()
                    }
                }
                self.persistState()
                self.downloadingCatalogIDs.removeValue(forKey: catalogID)
                self.catalogDownloadTasks.removeValue(forKey: catalogID)

                let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
                Task {
                    await client.reportDownload(
                        wallpaperID: catalogID,
                        variant: variantKey,
                        baseURL: baseURL,
                        appVersion: appVersion
                    )
                }
            } catch is CancellationError {
                guard let self else { return }
                self.downloadingCatalogIDs.removeValue(forKey: catalogID)
                self.catalogDownloadTasks.removeValue(forKey: catalogID)
            } catch {
                guard let self else { return }
                self.catalogErrorMessage = "Failed to download \"\(title)\": \(error.localizedDescription)"
                self.downloadingCatalogIDs.removeValue(forKey: catalogID)
                self.catalogDownloadTasks.removeValue(forKey: catalogID)
            }
        }

        catalogDownloadTasks[item.id] = task
    }

    public func cancelCatalogDownload(id: String) {
        catalogDownloadTasks[id]?.cancel()
        catalogDownloadTasks.removeValue(forKey: id)
        downloadingCatalogIDs.removeValue(forKey: id)
    }

    public func selectInstalledCatalogWallpaper(id: String) {
        guard let item = installedWallpaper(forCatalogID: id) else { return }
        selectGlobalWallpaper(item)
    }

    public func shutdown() {
        cancelOptimization()
        for task in catalogDownloadTasks.values {
            task.cancel()
        }
        catalogDownloadTasks.removeAll()
        downloadingCatalogIDs.removeAll()
        playlistScheduler.stop()
        staticSyncTask?.cancel()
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

    private func resolveBookmarksOnLoad() -> Bool {
        var didUpdate = false
        for index in wallpapers.indices {
            if let resolved = store.resolveBookmark(for: wallpapers[index]) {
                wallpapers[index].filePath = resolved.url.path
                if let refreshed = resolved.refreshedBookmark {
                    wallpapers[index].bookmarkData = refreshed
                }
                didUpdate = true
            }
        }
        return didUpdate
    }

    private func scheduleStaticWallpaperSync(targets: [(CGDirectDisplayID, WallpaperItem)]? = nil) {
        let resolvedTargets: [(CGDirectDisplayID, WallpaperItem)]
        if let targets {
            resolvedTargets = targets.filter { !$0.1.isBuiltInShader && $0.1.fileExists }
        } else {
            resolvedTargets = displays.compactMap { display in
                guard let wallpaper = assignedWallpaper(forDisplayID: display.id),
                      !wallpaper.isBuiltInShader,
                      wallpaper.fileExists else {
                    return nil
                }
                return (display.displayID, wallpaper)
            }
        }
        guard !resolvedTargets.isEmpty else { return }

        let scalingMode = settings.scalingMode
        let syncer = staticWallpaperSyncer
        staticSyncTask?.cancel()
        isSyncingStaticWallpaper = true
        staticSyncTask = Task { [weak self] in
            for (displayID, wallpaper) in resolvedTargets {
                guard !Task.isCancelled else { break }
                _ = await syncer.sync(wallpaper: wallpaper, toDisplayID: displayID, scalingMode: scalingMode)
            }
            if let self, !Task.isCancelled {
                self.isSyncingStaticWallpaper = false
            }
        }
    }

    private func applyWallpapersToAllDisplays() {
        for display in displays {
            let wallpaper = assignedWallpaper(forDisplayID: display.id)
            displayManager.setWallpaper(wallpaper, forDisplayID: display.id, settings: settings)
        }
    }

    private func reevaluatePlayback() {
        let matchedRule = AppPauseMatcher.matchingRule(
            rules: settings.appPauseRules,
            frontmostBundleID: appActivityMonitor.frontmostBundleID,
            runningBundleIDs: appActivityMonitor.runningBundleIDs
        )

        for display in displays {
            let wallpaper = assignedWallpaper(forDisplayID: display.id)
            let hasValidWallpaper = wallpaper?.fileExists == true
            let coverage = occlusionByDisplay[display.id] ?? 0.0

            let state = PlaybackPolicy.evaluate(
                hasWallpaper: hasValidWallpaper,
                isManuallyPaused: isManuallyPaused,
                power: powerSnapshot,
                occlusionRatio: coverage,
                settings: settings,
                matchedPauseAppName: matchedRule?.appName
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
