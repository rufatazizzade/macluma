import Foundation

public enum PlaylistSelector {
    /// Selects the next wallpaper ID from `playlist`.
    /// - Parameters:
    ///   - current: The currently active wallpaper ID, if any.
    ///   - playlist: Ordered list of candidate wallpaper IDs.
    ///   - shuffle: When `true`, picks a random wallpaper while avoiding an immediate repeat when possible.
    ///   - randomIndex: Optional deterministic index generator taking an upper bound `count > 0` and returning an index.
    public static func nextWallpaperID(
        current: UUID?,
        playlist: [UUID],
        shuffle: Bool,
        randomIndex: ((Int) -> Int)? = nil
    ) -> UUID? {
        guard !playlist.isEmpty else { return nil }
        guard playlist.count > 1 else { return playlist[0] }

        if shuffle {
            let candidates: [UUID]
            if let current {
                let filtered = playlist.filter { $0 != current }
                candidates = filtered.isEmpty ? playlist : filtered
            } else {
                candidates = playlist
            }

            let count = candidates.count
            let rawIndex = randomIndex?(count) ?? Int.random(in: 0..<count)
            let safeIndex = ((rawIndex % count) + count) % count
            return candidates[safeIndex]
        } else {
            guard let current, let currentIndex = playlist.firstIndex(of: current) else {
                return playlist[0]
            }
            return playlist[(currentIndex + 1) % playlist.count]
        }
    }
}

@MainActor
public final class PlaylistScheduler {
    public var onAdvance: (() -> Void)?

    nonisolated(unsafe) private var timer: Timer?
    private var isEnabled: Bool = false
    private var isSuspended: Bool = false
    private var intervalMinutes: Int = 15

    public init() {}

    deinit {
        timer?.invalidate()
    }

    public func configure(enabled: Bool, intervalMinutes: Int, suspended: Bool) {
        let clampedInterval = max(1, intervalMinutes)
        if isEnabled == enabled && self.intervalMinutes == clampedInterval && isSuspended == suspended {
            return
        }
        self.isEnabled = enabled
        self.intervalMinutes = clampedInterval
        self.isSuspended = suspended
        reschedule()
    }

    public func resetTimer() {
        guard isEnabled && !isSuspended else { return }
        reschedule()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func reschedule() {
        timer?.invalidate()
        timer = nil

        guard isEnabled && !isSuspended else { return }

        let intervalSeconds = TimeInterval(intervalMinutes * 60)
        let scheduled = Timer.scheduledTimer(withTimeInterval: intervalSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onAdvance?()
            }
        }
        scheduled.tolerance = min(5.0, intervalSeconds * 0.05)
        timer = scheduled
    }
}
