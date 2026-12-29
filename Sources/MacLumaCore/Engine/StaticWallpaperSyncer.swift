import Foundation
import AVFoundation
import AppKit
import CoreGraphics

public final class StaticWallpaperSyncer: @unchecked Sendable {
    public let staticFramesDirectory: URL
    private let fileManager: FileManager

    public static let maxFrameSize = CGSize(width: 3840, height: 2160)

    public init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let resolvedBase: URL
        if let baseDirectory {
            resolvedBase = baseDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            resolvedBase = appSupport.appendingPathComponent("MacLuma", isDirectory: true)
        }
        self.staticFramesDirectory = resolvedBase.appendingPathComponent("StaticFrames", isDirectory: true)
    }

    public static func desktopImageOptions(for scalingMode: VideoScalingMode) -> [NSWorkspace.DesktopImageOptionKey: Any] {
        switch scalingMode {
        case .fill:
            return [
                .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                .allowClipping: true
            ]
        case .fit:
            return [
                .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                .allowClipping: false
            ]
        case .stretch:
            return [
                .imageScaling: NSImageScaling.scaleAxesIndependently.rawValue,
                .allowClipping: false
            ]
        }
    }

    public func cachedFrameURL(for wallpaperID: UUID) -> URL {
        staticFramesDirectory.appendingPathComponent("\(wallpaperID.uuidString).jpg")
    }

    public func removeCachedFrame(for wallpaperID: UUID) {
        let url = cachedFrameURL(for: wallpaperID)
        try? fileManager.removeItem(at: url)
    }

    public func extractOrCachedFrame(for wallpaper: WallpaperItem) async -> URL? {
        guard !wallpaper.isBuiltInShader else { return nil }
        let destinationURL = cachedFrameURL(for: wallpaper.id)
        if fileManager.fileExists(atPath: destinationURL.path) {
            return destinationURL
        }
        guard wallpaper.fileExists else { return nil }

        let asset = AVURLAsset(url: wallpaper.fileURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = Self.maxFrameSize

        let captureTime = CMTime(seconds: 1.0, preferredTimescale: 600)
        let cgImage: CGImage
        do {
            cgImage = try await generator.image(at: captureTime).image
        } catch {
            do {
                cgImage = try await generator.image(at: .zero).image
            } catch {
                return nil
            }
        }

        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.90]) else {
            return nil
        }

        do {
            try fileManager.createDirectory(at: staticFramesDirectory, withIntermediateDirectories: true)
            try jpegData.write(to: destinationURL, options: .atomic)
            return destinationURL
        } catch {
            return nil
        }
    }

    @MainActor
    public func applyFrame(_ frameURL: URL, to screen: NSScreen, scalingMode: VideoScalingMode) throws {
        let options = Self.desktopImageOptions(for: scalingMode)
        try NSWorkspace.shared.setDesktopImageURL(frameURL, for: screen, options: options)
    }

    @MainActor
    public func applyFrame(_ frameURL: URL, toDisplayID displayID: CGDirectDisplayID, scalingMode: VideoScalingMode) throws {
        guard let screen = NSScreen.screens.first(where: { DisplayManager.displayID(for: $0) == displayID }) else {
            return
        }
        try applyFrame(frameURL, to: screen, scalingMode: scalingMode)
    }

    public func sync(wallpaper: WallpaperItem, toDisplayID displayID: CGDirectDisplayID, scalingMode: VideoScalingMode) async -> Bool {
        guard let frameURL = await extractOrCachedFrame(for: wallpaper) else {
            return false
        }
        do {
            try await applyFrame(frameURL, toDisplayID: displayID, scalingMode: scalingMode)
            return true
        } catch {
            return false
        }
    }
}
