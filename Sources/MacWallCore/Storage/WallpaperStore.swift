import Foundation
import AVFoundation
import AppKit

public final class WallpaperStore: @unchecked Sendable {
    public let baseDirectory: URL
    public let thumbnailsDirectory: URL
    public let stateFileURL: URL

    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.baseDirectory = appSupport.appendingPathComponent("MacWall", isDirectory: true)
        }
        self.thumbnailsDirectory = self.baseDirectory.appendingPathComponent("Thumbnails", isDirectory: true)
        self.stateFileURL = self.baseDirectory.appendingPathComponent("state.json")

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        ensureDirectoriesExist()
    }

    private func ensureDirectoriesExist() {
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: thumbnailsDirectory, withIntermediateDirectories: true)
    }

    public func loadState() -> AppPersistedState {
        guard fileManager.fileExists(atPath: stateFileURL.path),
              let data = try? Data(contentsOf: stateFileURL),
              let state = try? decoder.decode(AppPersistedState.self, from: data) else {
            return AppPersistedState()
        }
        return state
    }

    public func saveState(_ state: AppPersistedState) {
        ensureDirectoriesExist()
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: stateFileURL, options: .atomic)
    }

    public func importVideo(from sourceURL: URL) async throws -> WallpaperItem {
        let asset = AVURLAsset(url: sourceURL)
        let duration = try await asset.load(.duration)
        let durationSeconds = CMTimeGetSeconds(duration).isFinite ? CMTimeGetSeconds(duration) : 0

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let firstTrack = videoTracks.first else {
            throw NSError(
                domain: "MacWall.Import",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Selected file does not contain a readable video track."]
            )
        }

        let naturalSize = try await firstTrack.load(.naturalSize)
        let preferredTransform = try await firstTrack.load(.preferredTransform)
        let transformedSize = naturalSize.applying(preferredTransform)
        let width = Int(abs(transformedSize.width).rounded())
        let height = Int(abs(transformedSize.height).rounded())

        let attributes = try? fileManager.attributesOfItem(atPath: sourceURL.path)
        let fileSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0

        let id = UUID()
        let name = sourceURL.deletingPathExtension().lastPathComponent
        let thumbnailPath = await generateThumbnail(for: asset, id: id)

        return WallpaperItem(
            id: id,
            name: name,
            filePath: sourceURL.path,
            thumbnailPath: thumbnailPath,
            durationSeconds: durationSeconds,
            width: width,
            height: height,
            fileSizeBytes: fileSize,
            dateAdded: Date()
        )
    }

    public func removeThumbnail(for item: WallpaperItem) {
        guard let path = item.thumbnailPath else { return }
        try? fileManager.removeItem(atPath: path)
    }

    private func generateThumbnail(for asset: AVAsset, id: UUID) async -> String? {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 360)

        let captureTime = CMTime(seconds: 1.0, preferredTimescale: 600)
        do {
            let result = try await generator.image(at: captureTime)
            let cgImage = result.image
            let rep = NSBitmapImageRep(cgImage: cgImage)
            guard let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82]) else {
                return nil
            }
            ensureDirectoriesExist()
            let outputURL = thumbnailsDirectory.appendingPathComponent("\(id.uuidString).jpg")
            try jpegData.write(to: outputURL, options: .atomic)
            return outputURL.path
        } catch {
            // Fallback to timestamp 0 if video is shorter than 1s
            do {
                let result = try await generator.image(at: .zero)
                let rep = NSBitmapImageRep(cgImage: result.image)
                guard let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82]) else {
                    return nil
                }
                ensureDirectoriesExist()
                let outputURL = thumbnailsDirectory.appendingPathComponent("\(id.uuidString).jpg")
                try jpegData.write(to: outputURL, options: .atomic)
                return outputURL.path
            } catch {
                return nil
            }
        }
    }
}
