import Foundation
import AVFoundation

public enum VideoOptimizerError: Error, LocalizedError, Sendable, Equatable {
    case missingVideoTrack
    case exportSessionUnavailable
    case exportFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .missingVideoTrack:
            return "Source file does not contain a readable video track."
        case .exportSessionUnavailable:
            return "Unable to create an HEVC export session for this video."
        case .exportFailed(let reason):
            return "Video optimization failed: \(reason)"
        case .cancelled:
            return "Video optimization was cancelled."
        }
    }
}

public struct VideoOptimizerResult: Sendable, Equatable {
    public let outputURL: URL
    public let width: Int
    public let height: Int
    public let fileSizeBytes: Int64
    public let durationSeconds: Double

    public init(
        outputURL: URL,
        width: Int,
        height: Int,
        fileSizeBytes: Int64,
        durationSeconds: Double
    ) {
        self.outputURL = outputURL
        self.width = width
        self.height = height
        self.fileSizeBytes = fileSizeBytes
        self.durationSeconds = durationSeconds
    }
}

private final class ExportSessionBox: @unchecked Sendable {
    let session: AVAssetExportSession

    init(_ session: AVAssetExportSession) {
        self.session = session
    }
}

public final class VideoOptimizer: @unchecked Sendable {
    public let outputDirectory: URL
    private let fileManager: FileManager

    public init(outputDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let outputDirectory {
            self.outputDirectory = outputDirectory
        } else {
            self.outputDirectory = Self.defaultOutputDirectory(fileManager: fileManager)
        }
    }

    public static func defaultOutputDirectory(fileManager: FileManager = .default) -> URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport
            .appendingPathComponent("MacWall", isDirectory: true)
            .appendingPathComponent("Optimized", isDirectory: true)
    }

    public static func outputURL(for id: UUID, in directory: URL) -> URL {
        directory.appendingPathComponent("\(id.uuidString)-hevc30.mp4")
    }

    /// Selects an HEVC export preset based on the source video resolution.
    /// Uses 4K HEVC for sources exceeding 1080p in either dimension, and 1080p HEVC otherwise.
    public static func recommendedPreset(width: Int, height: Int) -> String {
        let longEdge = max(width, height)
        let shortEdge = min(width, height)
        if longEdge > 1920 || shortEdge > 1080 {
            return AVAssetExportPresetHEVC3840x2160
        }
        return AVAssetExportPresetHEVC1920x1080
    }

    /// Returns the minimum frame duration corresponding to the maximum target FPS.
    public static func targetFrameDuration(maxFPS: Int = 30) -> CMTime {
        let clampedFPS = max(1, maxFPS)
        return CMTime(value: 1, timescale: CMTimeScale(clampedFPS))
    }

    public func optimize(
        sourceURL: URL,
        wallpaperID: UUID,
        maxFPS: Int = 30,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> VideoOptimizerResult {
        try Task.checkCancellation()

        let asset = AVURLAsset(url: sourceURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else {
            throw VideoOptimizerError.missingVideoTrack
        }

        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let transformedSize = naturalSize.applying(preferredTransform)
        let sourceWidth = Int(abs(transformedSize.width).rounded())
        let sourceHeight = Int(abs(transformedSize.height).rounded())

        let preset = Self.recommendedPreset(width: sourceWidth, height: sourceHeight)
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw VideoOptimizerError.exportSessionUnavailable
        }

        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let outputURL = Self.outputURL(for: wallpaperID, in: outputDirectory)
        if fileManager.fileExists(atPath: outputURL.path) {
            try? fileManager.removeItem(at: outputURL)
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true

        let videoComposition = try await AVMutableVideoComposition.videoComposition(withPropertiesOf: asset)
        videoComposition.frameDuration = Self.targetFrameDuration(maxFPS: maxFPS)
        exportSession.videoComposition = videoComposition

        let sessionBox = ExportSessionBox(exportSession)

        let progressTask = Task {
            while !Task.isCancelled {
                let currentProgress = Double(sessionBox.session.progress)
                onProgress?(min(max(currentProgress, 0.0), 1.0))
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        defer { progressTask.cancel() }

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                sessionBox.session.exportAsynchronously {
                    continuation.resume()
                }
            }
        } onCancel: {
            sessionBox.session.cancelExport()
        }

        progressTask.cancel()

        if Task.isCancelled || sessionBox.session.status == .cancelled {
            try? fileManager.removeItem(at: outputURL)
            throw VideoOptimizerError.cancelled
        }

        guard sessionBox.session.status == .completed else {
            try? fileManager.removeItem(at: outputURL)
            let message = sessionBox.session.error?.localizedDescription ?? "Unknown export error"
            throw VideoOptimizerError.exportFailed(message)
        }

        onProgress?(1.0)

        let outputAsset = AVURLAsset(url: outputURL)
        let duration = try await outputAsset.load(.duration)
        let durationSeconds = CMTimeGetSeconds(duration).isFinite ? CMTimeGetSeconds(duration) : 0

        var outWidth = sourceWidth
        var outHeight = sourceHeight
        if let outTrack = try await outputAsset.loadTracks(withMediaType: .video).first {
            let outNatural = try await outTrack.load(.naturalSize)
            let outTransform = try await outTrack.load(.preferredTransform)
            let outTransformed = outNatural.applying(outTransform)
            outWidth = Int(abs(outTransformed.width).rounded())
            outHeight = Int(abs(outTransformed.height).rounded())
        }

        let attributes = try? fileManager.attributesOfItem(atPath: outputURL.path)
        let fileSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0

        return VideoOptimizerResult(
            outputURL: outputURL,
            width: outWidth,
            height: outHeight,
            fileSizeBytes: fileSize,
            durationSeconds: durationSeconds
        )
    }
}
