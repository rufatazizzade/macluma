import Foundation
import AVFoundation
import AppKit

public final class WallpaperStore: @unchecked Sendable {
    public let baseDirectory: URL
    public let thumbnailsDirectory: URL
    public let videosDirectory: URL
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
            self.baseDirectory = appSupport.appendingPathComponent("MacLuma", isDirectory: true)
        }
        self.thumbnailsDirectory = self.baseDirectory.appendingPathComponent("Thumbnails", isDirectory: true)
        self.videosDirectory = self.baseDirectory.appendingPathComponent("Videos", isDirectory: true)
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
        try? fileManager.createDirectory(at: videosDirectory, withIntermediateDirectories: true)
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

    public func importVideo(
        from sourceURL: URL,
        copyToLibrary: Bool = true,
        preferredName: String? = nil,
        isOptimizedForBattery: Bool = false,
        remoteCatalogID: String? = nil
    ) async throws -> WallpaperItem {
        let asset = AVURLAsset(url: sourceURL)
        let duration = try await asset.load(.duration)
        let durationSeconds = CMTimeGetSeconds(duration).isFinite ? CMTimeGetSeconds(duration) : 0

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let firstTrack = videoTracks.first else {
            throw NSError(
                domain: "MacLuma.Import",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Selected file does not contain a readable video track."]
            )
        }

        let naturalSize = try await firstTrack.load(.naturalSize)
        let preferredTransform = try await firstTrack.load(.preferredTransform)
        let transformedSize = naturalSize.applying(preferredTransform)
        let width = Int(abs(transformedSize.width).rounded())
        let height = Int(abs(transformedSize.height).rounded())

        let id = UUID()
        let trimmedPreferred = preferredName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (trimmedPreferred?.isEmpty == false ? trimmedPreferred! : sourceURL.deletingPathExtension().lastPathComponent)

        let storedPath: String
        let bookmarkData: Data?
        let isManagedCopy: Bool

        if copyToLibrary {
            ensureDirectoriesExist()
            let ext = sourceURL.pathExtension
            let fileName = ext.isEmpty ? id.uuidString : "\(id.uuidString).\(ext)"
            let destinationURL = videosDirectory.appendingPathComponent(fileName)
            try fileManager.copyItem(at: sourceURL, to: destinationURL)
            storedPath = destinationURL.path
            bookmarkData = nil
            isManagedCopy = true
        } else {
            storedPath = sourceURL.path
            bookmarkData = try? sourceURL.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            isManagedCopy = false
        }

        let attributes = try? fileManager.attributesOfItem(atPath: storedPath)
        let fileSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        let thumbnailPath = await generateThumbnail(for: asset, id: id)

        return WallpaperItem(
            id: id,
            name: name,
            filePath: storedPath,
            thumbnailPath: thumbnailPath,
            durationSeconds: durationSeconds,
            width: width,
            height: height,
            fileSizeBytes: fileSize,
            dateAdded: Date(),
            isOptimizedForBattery: isOptimizedForBattery,
            bookmarkData: bookmarkData,
            isManagedCopy: isManagedCopy,
            remoteCatalogID: remoteCatalogID
        )
    }

    public func resolveBookmark(for item: WallpaperItem) -> (url: URL, refreshedBookmark: Data?)? {
        guard !fileManager.fileExists(atPath: item.filePath),
              let data = item.bookmarkData else {
            return nil
        }

        var isStale = false
        guard let resolvedURL = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return nil
        }

        guard fileManager.fileExists(atPath: resolvedURL.path) else {
            return nil
        }

        let refreshedBookmark: Data?
        if isStale {
            refreshedBookmark = try? resolvedURL.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } else {
            refreshedBookmark = nil
        }

        return (url: resolvedURL, refreshedBookmark: refreshedBookmark)
    }

    public func removeThumbnail(for item: WallpaperItem) {
        guard let path = item.thumbnailPath else { return }
        try? fileManager.removeItem(atPath: path)
    }

    public func removeManagedVideo(for item: WallpaperItem) {
        guard item.isManagedCopy else { return }
        let itemPath = URL(fileURLWithPath: item.filePath).resolvingSymlinksInPath().standardizedFileURL.path
        let videosDirPath = videosDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        let prefix = videosDirPath.hasSuffix("/") ? videosDirPath : videosDirPath + "/"
        guard itemPath.hasPrefix(prefix) else { return }
        try? fileManager.removeItem(atPath: itemPath)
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
