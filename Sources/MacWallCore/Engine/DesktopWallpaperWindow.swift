import AppKit
import CoreGraphics

@MainActor
public final class DesktopWallpaperWindow: NSWindow {
    public let videoView: VideoWallpaperView
    public private(set) var displayID: CGDirectDisplayID

    public init(screen: NSScreen, displayID: CGDirectDisplayID) {
        self.displayID = displayID
        let frame = screen.frame
        self.videoView = VideoWallpaperView(frame: NSRect(origin: .zero, size: frame.size))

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

        self.contentView = videoView
        self.setFrame(frame, display: true)
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    public func updateScreenFrame(_ frame: NSRect) {
        if self.frame != frame {
            setFrame(frame, display: true)
        }
    }
}
