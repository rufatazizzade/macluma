import AppKit
import CoreGraphics

@MainActor
public final class DisplayManager {
    public private(set) var displays: [DisplayInfo] = []
    private var windows: [String: DesktopWallpaperWindow] = [:]
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?

    public var onDisplaysChanged: (([DisplayInfo]) -> Void)?
    public var onMemoryUnloadStateChanged: ((String, Bool) -> Void)?

    public init() {
        refreshDisplays()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshDisplays()
            }
        }
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    public static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (screen.deviceDescription[key] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }

    public static func displayIdentifier(for displayID: CGDirectDisplayID) -> String {
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
           let cfString = CFUUIDCreateString(nil, uuid) as String? {
            return cfString
        }
        return "display-\(displayID)"
    }

    public func refreshDisplays() {
        let screens = NSScreen.screens
        let mainID = CGMainDisplayID()
        var activeKeys = Set<String>()
        var updatedDisplays: [DisplayInfo] = []

        for (index, screen) in screens.enumerated() {
            let cgID = Self.displayID(for: screen)
            let key = Self.displayIdentifier(for: cgID)
            activeKeys.insert(key)

            let scale = screen.backingScaleFactor
            let pixelWidth = Int((screen.frame.width * scale).rounded())
            let pixelHeight = Int((screen.frame.height * scale).rounded())
            let name = screen.localizedName.isEmpty ? "Display \(index + 1)" : screen.localizedName

            let info = DisplayInfo(
                id: key,
                displayID: cgID,
                name: name,
                frame: screen.frame,
                pixelWidth: pixelWidth,
                pixelHeight: pixelHeight,
                isMain: cgID == mainID
            )
            updatedDisplays.append(info)

            if let existingWindow = windows[key] {
                existingWindow.updateScreenFrame(screen.frame)
                existingWindow.orderFrontRegardless()
            } else {
                let window = DesktopWallpaperWindow(screen: screen, displayID: cgID)
                window.videoView.onMemoryUnloadStateChanged = { [weak self] unloaded in
                    self?.onMemoryUnloadStateChanged?(key, unloaded)
                }
                window.orderFrontRegardless()
                windows[key] = window
            }
        }

        // Clean up windows for disconnected displays
        for (key, window) in windows where !activeKeys.contains(key) {
            window.videoView.clearVideo()
            window.orderOut(nil)
            window.close()
            windows.removeValue(forKey: key)
        }

        displays = updatedDisplays.sorted { lhs, rhs in
            if lhs.isMain != rhs.isMain { return lhs.isMain }
            return lhs.name < rhs.name
        }

        onDisplaysChanged?(displays)
    }

    public func setWallpaper(_ wallpaper: WallpaperItem?, forDisplayID id: String, settings: PowerOptimizationSettings) {
        guard let window = windows[id] else { return }
        if let wallpaper, wallpaper.fileExists {
            window.videoView.loadVideo(
                url: wallpaper.fileURL,
                scaling: settings.scalingMode,
                rate: settings.playbackRate,
                muted: settings.muteAudio,
                volume: settings.volume,
                dimmingOpacity: wallpaper.dimmingOpacity,
                unloadDelaySeconds: settings.unloadPlayerAfterPauseSeconds
            )
            window.orderFrontRegardless()
        } else {
            window.videoView.clearVideo()
        }
    }

    public func setDimmingOpacity(_ opacity: Double, forDisplayID id: String) {
        windows[id]?.videoView.setDimmingOpacity(opacity)
    }

    public func setPlaying(_ playing: Bool, forDisplayID id: String) {
        windows[id]?.videoView.setPlaying(playing)
    }

    public func isMemoryUnloaded(forDisplayID id: String) -> Bool {
        windows[id]?.videoView.isMemoryUnloaded ?? false
    }

    public func updateSettings(_ settings: PowerOptimizationSettings) {
        for window in windows.values {
            window.videoView.updateSettings(
                scaling: settings.scalingMode,
                rate: settings.playbackRate,
                muted: settings.muteAudio,
                volume: settings.volume,
                unloadDelaySeconds: settings.unloadPlayerAfterPauseSeconds
            )
        }
    }

    public func ownWindowNumbers() -> Set<Int> {
        Set(windows.values.map { $0.windowNumber })
    }

    public func teardown() {
        for window in windows.values {
            window.videoView.clearVideo()
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
    }
}
