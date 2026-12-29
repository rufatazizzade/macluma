import AppKit
import CoreGraphics

@MainActor
public final class DesktopWallpaperWindow: NSWindow {
    public enum ActiveRenderer: Equatable, Sendable {
        case none
        case video
        case shader
    }

    public let videoView: VideoWallpaperView
    public let shaderView: MetalShaderWallpaperView
    public private(set) var displayID: CGDirectDisplayID
    public private(set) var activeRenderer: ActiveRenderer = .none
    private var isPlayingState: Bool = false

    public init(screen: NSScreen, displayID: CGDirectDisplayID) {
        self.displayID = displayID
        let frame = screen.frame
        let contentBounds = NSRect(origin: .zero, size: frame.size)
        self.videoView = VideoWallpaperView(frame: contentBounds)
        self.shaderView = MetalShaderWallpaperView(frame: contentBounds)

        super.init(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        self.isOpaque = true
        self.backgroundColor = .black
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.animationBehavior = .none
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenNone
        ]

        let container = NSView(frame: contentBounds)
        container.autoresizingMask = [.width, .height]

        videoView.autoresizingMask = [.width, .height]
        shaderView.autoresizingMask = [.width, .height]
        videoView.isHidden = true
        shaderView.isHidden = true

        container.addSubview(videoView)
        container.addSubview(shaderView)

        self.contentView = container
        self.setFrame(frame, display: true)
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    public func updateScreenFrame(_ frame: NSRect) {
        if self.frame != frame {
            setFrame(frame, display: true)
        }
    }

    public func showVideo(
        url: URL,
        scaling: VideoScalingMode,
        rate: Float,
        muted: Bool,
        volume: Float,
        dimmingOpacity: Double = 0.0,
        unloadDelaySeconds: Int = 120
    ) {
        shaderView.clearShader()
        shaderView.isHidden = true

        videoView.isHidden = false
        videoView.loadVideo(
            url: url,
            scaling: scaling,
            rate: rate,
            muted: muted,
            volume: volume,
            dimmingOpacity: dimmingOpacity,
            unloadDelaySeconds: unloadDelaySeconds
        )
        activeRenderer = .video
        videoView.setPlaying(isPlayingState)
    }

    public func showShader(_ preset: ShaderPreset, speed: Float) {
        videoView.clearVideo()
        videoView.isHidden = true

        shaderView.isHidden = false
        shaderView.loadShader(preset, speed: speed)
        activeRenderer = .shader
        shaderView.setPlaying(isPlayingState)
    }

    public func clearWallpaper() {
        videoView.clearVideo()
        shaderView.clearShader()
        videoView.isHidden = true
        shaderView.isHidden = true
        activeRenderer = .none
    }

    public func setPlaying(_ playing: Bool) {
        isPlayingState = playing
        switch activeRenderer {
        case .video:
            shaderView.setPlaying(false)
            videoView.setPlaying(playing)
        case .shader:
            videoView.setPlaying(false)
            shaderView.setPlaying(playing)
        case .none:
            videoView.setPlaying(false)
            shaderView.setPlaying(false)
        }
    }

    public func updateSettings(_ settings: PowerOptimizationSettings) {
        videoView.updateSettings(
            scaling: settings.scalingMode,
            rate: settings.playbackRate,
            muted: settings.muteAudio,
            volume: settings.volume,
            unloadDelaySeconds: settings.unloadPlayerAfterPauseSeconds
        )
        shaderView.updateSpeed(settings.playbackRate)
    }
}
