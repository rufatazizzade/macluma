import AppKit
import AVFoundation
import QuartzCore

@MainActor
public final class VideoWallpaperView: NSView {
    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private let dimmingLayer = CALayer()
    private let snapshotLayer: CALayer = {
        let layer = CALayer()
        layer.contentsGravity = .resizeAspectFill
        layer.masksToBounds = true
        layer.isHidden = true
        layer.opacity = 0.0
        return layer
    }()
    private var currentURL: URL?
    private var lastPlaybackTime: CMTime = .zero
    nonisolated(unsafe) private var unloadTask: Task<Void, Never>?

    private var desiredRate: Float = 1.0
    private var isMuted: Bool = true
    private var volume: Float = 0.0
    private var scalingMode: VideoScalingMode = .fill
    private var shouldBePlaying: Bool = false

    public private(set) var unloadDelaySeconds: Int = 120
    public private(set) var isMemoryUnloaded: Bool = false
    public var onMemoryUnloadStateChanged: ((Bool) -> Void)?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        snapshotLayer.frame = bounds
        snapshotLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer?.addSublayer(snapshotLayer)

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

    deinit {
        unloadTask?.cancel()
    }

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        snapshotLayer.frame = bounds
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
        dimmingOpacity: Double = 0.0,
        unloadDelaySeconds: Int = 120
    ) {
        self.scalingMode = scaling
        self.desiredRate = rate
        self.isMuted = muted
        self.volume = volume
        self.unloadDelaySeconds = max(0, unloadDelaySeconds)

        if currentURL == url {
            if queuePlayer != nil {
                applyPlayerSettings()
                setDimmingOpacity(dimmingOpacity)
                rescheduleUnloadIfPaused()
                return
            }
            if isMemoryUnloaded {
                applyPlayerSettings()
                setDimmingOpacity(dimmingOpacity)
                if shouldBePlaying {
                    reloadFromSnapshot()
                }
                return
            }
        }

        cancelUnloadTask()
        currentURL = url
        lastPlaybackTime = .zero
        setMemoryUnloaded(false)

        let (player, looper, newLayer) = makePlayerStack(for: url)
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
            scheduleUnloadIfNeeded()
        }

        // Smooth crossfade to the new wallpaper
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        CATransaction.setCompletionBlock { [weak self] in
            oldPlayer?.pause()
            oldLooper?.disableLooping()
            oldPlayer?.removeAllItems()
            oldLayer?.removeFromSuperlayer()
            if let self, !self.isMemoryUnloaded {
                self.clearSnapshotLayer()
            }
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
        cancelUnloadTask()
        currentURL = nil
        lastPlaybackTime = .zero
        queuePlayer?.pause()
        playerLooper?.disableLooping()
        queuePlayer?.removeAllItems()
        playerLayer?.removeFromSuperlayer()
        queuePlayer = nil
        playerLooper = nil
        playerLayer = nil
        setDimmingOpacity(0.0)
        clearSnapshotLayer()
        setMemoryUnloaded(false)
    }

    public func setPlaying(_ playing: Bool) {
        shouldBePlaying = playing

        if playing {
            cancelUnloadTask()
            if isMemoryUnloaded {
                reloadFromSnapshot()
                return
            }
            guard let player = queuePlayer else { return }
            if player.rate != desiredRate {
                player.playImmediately(atRate: desiredRate)
            }
        } else {
            if let player = queuePlayer, player.rate != 0 {
                player.pause()
            }
            scheduleUnloadIfNeeded()
        }
    }

    public func updateSettings(
        scaling: VideoScalingMode,
        rate: Float,
        muted: Bool,
        volume: Float,
        unloadDelaySeconds: Int = 120
    ) {
        let normalizedDelay = max(0, unloadDelaySeconds)
        let delayChanged = self.unloadDelaySeconds != normalizedDelay
        self.scalingMode = scaling
        self.desiredRate = rate
        self.isMuted = muted
        self.volume = volume
        self.unloadDelaySeconds = normalizedDelay
        applyPlayerSettings()

        if delayChanged {
            rescheduleUnloadIfPaused()
        }
    }

    private func makePlayerStack(for url: URL) -> (AVQueuePlayer, AVPlayerLooper, AVPlayerLayer) {
        let asset = AVURLAsset(url: url)
        let templateItem = AVPlayerItem(asset: asset)
        templateItem.preferredForwardBufferDuration = 2.0

        let player = AVQueuePlayer()
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.automaticallyWaitsToMinimizeStalling = false
        player.actionAtItemEnd = .none
        player.isMuted = isMuted
        player.volume = isMuted ? 0.0 : volume

        let looper = AVPlayerLooper(player: player, templateItem: templateItem)

        let newLayer = AVPlayerLayer(player: player)
        newLayer.frame = bounds
        newLayer.videoGravity = scalingMode.videoGravity
        newLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        newLayer.opacity = 0.0

        return (player, looper, newLayer)
    }

    private func applyPlayerSettings() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        snapshotLayer.contentsGravity = scalingMode.contentsGravity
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

    private func cancelUnloadTask() {
        unloadTask?.cancel()
        unloadTask = nil
    }

    private func rescheduleUnloadIfPaused() {
        if unloadDelaySeconds <= 0 {
            cancelUnloadTask()
            return
        }
        if !shouldBePlaying && !isMemoryUnloaded && queuePlayer != nil {
            scheduleUnloadIfNeeded()
        }
    }

    private func scheduleUnloadIfNeeded() {
        cancelUnloadTask()

        guard !shouldBePlaying,
              !isMemoryUnloaded,
              unloadDelaySeconds > 0,
              queuePlayer != nil,
              currentURL != nil else {
            return
        }

        let delaySeconds = unloadDelaySeconds
        unloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delaySeconds))
            guard !Task.isCancelled, let self else { return }
            await self.performMemoryUnload()
        }
    }

    private func performMemoryUnload() async {
        guard !shouldBePlaying,
              !isMemoryUnloaded,
              let player = queuePlayer,
              let url = currentURL else {
            return
        }

        let currentTime = player.currentTime()
        let captureTime = (currentTime.isValid && !currentTime.isIndefinite) ? currentTime : .zero

        let cgImage = await Self.captureFrame(from: url, at: captureTime)

        guard !Task.isCancelled,
              !shouldBePlaying,
              !isMemoryUnloaded,
              currentURL == url,
              queuePlayer === player else {
            return
        }

        lastPlaybackTime = captureTime

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let cgImage {
            snapshotLayer.contents = cgImage
            snapshotLayer.contentsGravity = scalingMode.contentsGravity
            snapshotLayer.frame = bounds
            snapshotLayer.opacity = 1.0
            snapshotLayer.isHidden = false
        }
        CATransaction.commit()

        player.pause()
        playerLooper?.disableLooping()
        player.removeAllItems()
        playerLayer?.removeFromSuperlayer()

        queuePlayer = nil
        playerLooper = nil
        playerLayer = nil
        unloadTask = nil
        setMemoryUnloaded(true)
    }

    private func reloadFromSnapshot() {
        guard isMemoryUnloaded, let url = currentURL else { return }

        let resumeTime = lastPlaybackTime
        let (player, looper, newLayer) = makePlayerStack(for: url)
        layer?.addSublayer(newLayer)

        self.queuePlayer = player
        self.playerLooper = looper
        self.playerLayer = newLayer
        setMemoryUnloaded(false)

        configureAudioTracks(muted: isMuted)

        let finishTransition: @MainActor () -> Void = { [weak self, weak player, weak newLayer] in
            guard let self, let player, let newLayer, self.queuePlayer === player else { return }
            if self.shouldBePlaying {
                player.playImmediately(atRate: self.desiredRate)
            } else {
                player.pause()
                self.scheduleUnloadIfNeeded()
            }

            CATransaction.begin()
            CATransaction.setAnimationDuration(0.35)
            CATransaction.setCompletionBlock { [weak self] in
                if let self, !self.isMemoryUnloaded {
                    self.clearSnapshotLayer()
                }
            }
            newLayer.opacity = 1.0
            CATransaction.commit()
        }

        if resumeTime.isValid && !resumeTime.isIndefinite && resumeTime > .zero {
            Task { @MainActor [weak self, weak player] in
                guard let player else { return }
                _ = await player.seek(to: resumeTime, toleranceBefore: .zero, toleranceAfter: .zero)
                guard self != nil else { return }
                finishTransition()
            }
        } else {
            finishTransition()
        }
    }

    private func clearSnapshotLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        snapshotLayer.contents = nil
        snapshotLayer.opacity = 0.0
        snapshotLayer.isHidden = true
        CATransaction.commit()
    }

    private func setMemoryUnloaded(_ unloaded: Bool) {
        guard isMemoryUnloaded != unloaded else { return }
        isMemoryUnloaded = unloaded
        onMemoryUnloadStateChanged?(unloaded)
    }

    nonisolated private static func captureFrame(from url: URL, at time: CMTime) async -> CGImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)

        if let result = try? await generator.image(at: time) {
            return result.image
        }

        // Fallback with relaxed tolerance if exact frame seek fails
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        return try? await generator.image(at: time).image
    }
}
