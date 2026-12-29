import AppKit
import AVFoundation
import QuartzCore

@MainActor
public final class VideoWallpaperView: NSView {
    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private let dimmingLayer = CALayer()
    private var currentURL: URL?

    private var desiredRate: Float = 1.0
    private var isMuted: Bool = true
    private var volume: Float = 0.0
    private var scalingMode: VideoScalingMode = .fill
    private var shouldBePlaying: Bool = false

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        dimmingLayer.backgroundColor = NSColor.black.cgColor
        dimmingLayer.zPosition = 10
        dimmingLayer.opacity = 0.0
        dimmingLayer.frame = bounds
        dimmingLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer?.addSublayer(dimmingLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer?.frame = bounds
        dimmingLayer.frame = bounds
        CATransaction.commit()
    }

    public func loadVideo(
        url: URL,
        scaling: VideoScalingMode,
        rate: Float,
        muted: Bool,
        volume: Float,
        dimmingOpacity: Double = 0.0
    ) {
        self.scalingMode = scaling
        self.desiredRate = rate
        self.isMuted = muted
        self.volume = volume

        if currentURL == url, queuePlayer != nil {
            applyPlayerSettings()
            setDimmingOpacity(dimmingOpacity)
            return
        }

        currentURL = url

        let asset = AVURLAsset(url: url)
        let templateItem = AVPlayerItem(asset: asset)
        templateItem.preferredForwardBufferDuration = 2.0

        let player = AVQueuePlayer()
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.automaticallyWaitsToMinimizeStalling = false
        player.actionAtItemEnd = .none
        player.isMuted = muted
        player.volume = muted ? 0.0 : volume

        let looper = AVPlayerLooper(player: player, templateItem: templateItem)

        let newLayer = AVPlayerLayer(player: player)
        newLayer.frame = bounds
        newLayer.videoGravity = scaling.videoGravity
        newLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        newLayer.opacity = 0.0

        let oldLayer = self.playerLayer
        let oldPlayer = self.queuePlayer
        let oldLooper = self.playerLooper

        layer?.addSublayer(newLayer)

        self.queuePlayer = player
        self.playerLooper = looper
        self.playerLayer = newLayer

        configureAudioTracks(muted: muted)

        if shouldBePlaying {
            player.playImmediately(atRate: desiredRate)
        } else {
            player.pause()
        }

        // Smooth crossfade to the new wallpaper
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        CATransaction.setCompletionBlock {
            oldPlayer?.pause()
            oldLooper?.disableLooping()
            oldPlayer?.removeAllItems()
            oldLayer?.removeFromSuperlayer()
        }
        newLayer.opacity = 1.0
        CATransaction.commit()

        setDimmingOpacity(dimmingOpacity)
    }

    public func setDimmingOpacity(_ opacity: Double) {
        let clamped = WallpaperItem.clampDimmingOpacity(opacity)
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        dimmingLayer.opacity = Float(clamped)
        CATransaction.commit()
    }

    public func clearVideo() {
        currentURL = nil
        queuePlayer?.pause()
        playerLooper?.disableLooping()
        queuePlayer?.removeAllItems()
        playerLayer?.removeFromSuperlayer()
        queuePlayer = nil
        playerLooper = nil
        playerLayer = nil
        setDimmingOpacity(0.0)
    }

    public func setPlaying(_ playing: Bool) {
        shouldBePlaying = playing
        guard let player = queuePlayer else { return }
        if playing {
            if player.rate != desiredRate {
                player.playImmediately(atRate: desiredRate)
            }
        } else {
            if player.rate != 0 {
                player.pause()
            }
        }
    }

    public func updateSettings(scaling: VideoScalingMode, rate: Float, muted: Bool, volume: Float) {
        self.scalingMode = scaling
        self.desiredRate = rate
        self.isMuted = muted
        self.volume = volume
        applyPlayerSettings()
    }

    private func applyPlayerSettings() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer?.videoGravity = scalingMode.videoGravity
        CATransaction.commit()

        guard let player = queuePlayer else { return }
        player.isMuted = isMuted
        player.volume = isMuted ? 0.0 : volume
        configureAudioTracks(muted: isMuted)

        if shouldBePlaying {
            player.rate = desiredRate
        }
    }

    private func configureAudioTracks(muted: Bool) {
        guard let items = queuePlayer?.items() else { return }
        for item in items {
            for track in item.tracks where track.assetTrack?.mediaType == .audio {
                track.isEnabled = !muted
            }
        }
    }
}
