import Foundation
import CryptoKit

public enum CatalogClientError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case httpError(statusCode: Int)
    case checksumMismatch(expected: String, actual: String)
    case offlineWithoutCache
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid catalog server URL."
        case .httpError(let statusCode):
            return "Catalog server returned HTTP \(statusCode)."
        case .checksumMismatch:
            return "Downloaded wallpaper failed SHA-256 integrity verification."
        case .offlineWithoutCache:
            return "Unable to reach the catalog server and no cached catalog is available."
        case .cancelled:
            return "Download was cancelled."
        }
    }
}

public final class CatalogClient: @unchecked Sendable {
    public let cacheDirectory: URL
    public let cacheFileURL: URL
    public let etagFileURL: URL

    private let session: URLSession
    private let fileManager: FileManager

    public init(
        cacheDirectory: URL? = nil,
        session: URLSession = .shared,
        fileManager: FileManager = .default
    ) {
        self.session = session
        self.fileManager = fileManager
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.cacheDirectory = appSupport.appendingPathComponent("MacLuma", isDirectory: true)
        }
        self.cacheFileURL = self.cacheDirectory.appendingPathComponent("catalog-cache.json")
        self.etagFileURL = self.cacheDirectory.appendingPathComponent("catalog-etag.txt")
    }

    public static func makeJSONDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)

            let fractionalFormatter = ISO8601DateFormatter()
            fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractionalFormatter.date(from: string) {
                return date
            }

            let standardFormatter = ISO8601DateFormatter()
            standardFormatter.formatOptions = [.withInternetDateTime]
            if let date = standardFormatter.date(from: string) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Expected ISO-8601 date string, got \(string)"
            )
        }
        return decoder
    }

    public func fetchCatalog(baseURL: URL) async throws -> CatalogResponse {
        guard let endpointURL = CatalogURLResolver.resolve("api/v1/catalog", baseURL: baseURL) else {
            throw CatalogClientError.invalidURL
        }

        let cachedETag = readCachedETag()
        var request = URLRequest(url: endpointURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let cachedETag, !cachedETag.isEmpty {
            request.setValue(cachedETag, forHTTPHeaderField: "If-None-Match")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw CatalogClientError.offlineWithoutCache
            }

            if httpResponse.statusCode == 304 {
                if let cached = readCachedCatalog() {
                    return cached
                }
                // Cache file missing despite ETag: re-fetch unconditionally.
                var freshRequest = URLRequest(url: endpointURL)
                freshRequest.httpMethod = "GET"
                freshRequest.timeoutInterval = 20
                freshRequest.setValue("application/json", forHTTPHeaderField: "Accept")
                let (freshData, freshResponse) = try await session.data(for: freshRequest)
                guard let freshHTTP = freshResponse as? HTTPURLResponse else {
                    throw CatalogClientError.offlineWithoutCache
                }
                guard (200...299).contains(freshHTTP.statusCode) else {
                    throw CatalogClientError.httpError(statusCode: freshHTTP.statusCode)
                }
                let decoded = try Self.makeJSONDecoder().decode(CatalogResponse.self, from: freshData)
                writeCache(data: freshData, etag: freshHTTP.value(forHTTPHeaderField: "ETag"))
                return decoded
            }

            guard (200...299).contains(httpResponse.statusCode) else {
                throw CatalogClientError.httpError(statusCode: httpResponse.statusCode)
            }

            let decoded = try Self.makeJSONDecoder().decode(CatalogResponse.self, from: data)
            writeCache(data: data, etag: httpResponse.value(forHTTPHeaderField: "ETag"))
            return decoded
        } catch let error as CatalogClientError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if let cached = readCachedCatalog() {
                return cached
            }
            throw error
        }
    }

    public func downloadWallpaper(
        from url: URL,
        expectedSHA256: String?,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 300

        let (asyncBytes, response) = try await session.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CatalogClientError.offlineWithoutCache
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw CatalogClientError.httpError(statusCode: httpResponse.statusCode)
        }

        let expectedLength = httpResponse.expectedContentLength
        let ext = url.pathExtension.isEmpty ? "mp4" : url.pathExtension
        let tempURL = fileManager.temporaryDirectory
            .appendingPathComponent("macluma-catalog-\(UUID().uuidString).\(ext)")

        fileManager.createFile(atPath: tempURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: tempURL)

        var succeeded = false
        defer {
            try? handle.close()
            if !succeeded {
                try? fileManager.removeItem(at: tempURL)
            }
        }

        var buffer = Data()
        let chunkSize = 64 * 1024
        buffer.reserveCapacity(chunkSize)

        var receivedBytes: Int64 = 0
        var lastReportedProgress: Double = -1

        for try await byte in asyncBytes {
            try Task.checkCancellation()
            buffer.append(byte)
            receivedBytes += 1

            if buffer.count >= chunkSize {
                try handle.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)

                if expectedLength > 0 {
                    let progress = min(Double(receivedBytes) / Double(expectedLength), 0.99)
                    if progress - lastReportedProgress >= 0.01 {
                        lastReportedProgress = progress
                        onProgress(progress)
                    }
                }
            }
        }

        try Task.checkCancellation()
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            buffer.removeAll(keepingCapacity: false)
        }
        try handle.close()

        if let expected = expectedSHA256?.trimmingCharacters(in: .whitespacesAndNewlines), !expected.isEmpty {
            let actual = try Self.sha256Hex(of: tempURL)
            guard actual.caseInsensitiveCompare(expected) == .orderedSame else {
                throw CatalogClientError.checksumMismatch(expected: expected.lowercased(), actual: actual)
            }
        }

        onProgress(1.0)
        succeeded = true
        return tempURL
    }

    public func reportDownload(
        wallpaperID: String,
        variant: String,
        baseURL: URL,
        appVersion: String = "1.0.0"
    ) async {
        guard let escapedID = wallpaperID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let endpointURL = CatalogURLResolver.resolve("api/v1/wallpapers/\(escapedID)/download", baseURL: baseURL) else {
            return
        }

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: String] = [
            "variant": variant,
            "appVersion": appVersion
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else {
            return
        }
        request.httpBody = body

        _ = try? await session.data(for: request)
    }

    public static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 64 * 1024) ?? Data()
            if chunk.isEmpty {
                break
            }
            hasher.update(data: chunk)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func verifyChecksum(fileURL: URL, expectedHex: String?) -> Bool {
        guard let trimmed = expectedHex?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return true
        }
        guard let actual = try? sha256Hex(of: fileURL) else {
            return false
        }
        return actual.caseInsensitiveCompare(trimmed) == .orderedSame
    }

    public func readCachedCatalog() -> CatalogResponse? {
        guard fileManager.fileExists(atPath: cacheFileURL.path),
              let data = try? Data(contentsOf: cacheFileURL) else {
            return nil
        }
        return try? Self.makeJSONDecoder().decode(CatalogResponse.self, from: data)
    }

    private func readCachedETag() -> String? {
        guard fileManager.fileExists(atPath: etagFileURL.path),
              let raw = try? String(contentsOf: etagFileURL, encoding: .utf8) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func writeCache(data: Data, etag: String?) {
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try? data.write(to: cacheFileURL, options: .atomic)
        if let etag = etag?.trimmingCharacters(in: .whitespacesAndNewlines), !etag.isEmpty {
            try? Data(etag.utf8).write(to: etagFileURL, options: .atomic)
        }
    }
}
