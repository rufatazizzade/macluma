import Foundation

public enum CatalogQualityPreference: String, Codable, CaseIterable, Identifiable, Sendable {
    case hd1080
    case uhd4k

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .hd1080: return "1080p Battery Saver"
        case .uhd4k: return "4K Crisp"
        }
    }

    public var shortLabel: String {
        switch self {
        case .hd1080: return "1080p Battery"
        case .uhd4k: return "4K"
        }
    }
}

public struct CatalogVideoVariant: Codable, Equatable, Hashable, Sendable {
    public let url: String
    public let sizeBytes: Int64
    public let sha256: String?
    public let width: Int
    public let height: Int

    public init(
        url: String,
        sizeBytes: Int64,
        sha256: String? = nil,
        width: Int,
        height: Int
    ) {
        self.url = url
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.width = width
        self.height = height
    }

    public var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

public struct CatalogVariants: Codable, Equatable, Hashable, Sendable {
    public let hd1080: CatalogVideoVariant
    public let uhd4k: CatalogVideoVariant?

    public init(hd1080: CatalogVideoVariant, uhd4k: CatalogVideoVariant? = nil) {
        self.hd1080 = hd1080
        self.uhd4k = uhd4k
    }
}

public struct CatalogWallpaper: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let author: String
    public let category: String
    public let tags: [String]
    public let durationSeconds: Double
    public let width: Int
    public let height: Int
    public let isFeatured: Bool
    public let downloadCount: Int
    public let thumbnailURL: String
    public let previewURL: String?
    public let variants: CatalogVariants
    public let createdAt: Date?

    public init(
        id: String,
        title: String,
        author: String,
        category: String,
        tags: [String] = [],
        durationSeconds: Double,
        width: Int,
        height: Int,
        isFeatured: Bool = false,
        downloadCount: Int = 0,
        thumbnailURL: String,
        previewURL: String? = nil,
        variants: CatalogVariants,
        createdAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.category = category
        self.tags = tags
        self.durationSeconds = durationSeconds
        self.width = width
        self.height = height
        self.isFeatured = isFeatured
        self.downloadCount = downloadCount
        self.thumbnailURL = thumbnailURL
        self.previewURL = previewURL
        self.variants = variants
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case author
        case category
        case tags
        case durationSeconds
        case width
        case height
        case isFeatured
        case downloadCount
        case thumbnailURL
        case previewURL
        case variants
        case createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.author = try container.decodeIfPresent(String.self, forKey: .author) ?? "MacLuma"
        self.category = try container.decodeIfPresent(String.self, forKey: .category) ?? "Featured"
        self.tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        self.durationSeconds = try container.decodeIfPresent(Double.self, forKey: .durationSeconds) ?? 0
        self.width = try container.decodeIfPresent(Int.self, forKey: .width) ?? 0
        self.height = try container.decodeIfPresent(Int.self, forKey: .height) ?? 0
        self.isFeatured = try container.decodeIfPresent(Bool.self, forKey: .isFeatured) ?? false
        self.downloadCount = try container.decodeIfPresent(Int.self, forKey: .downloadCount) ?? 0
        self.thumbnailURL = try container.decode(String.self, forKey: .thumbnailURL)
        self.previewURL = try container.decodeIfPresent(String.self, forKey: .previewURL)
        self.variants = try container.decode(CatalogVariants.self, forKey: .variants)
        self.createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
    }

    public func preferredVariant(for quality: CatalogQualityPreference) -> (key: String, variant: CatalogVideoVariant) {
        switch quality {
        case .uhd4k:
            if let uhd4k = variants.uhd4k {
                return ("uhd4k", uhd4k)
            }
            return ("hd1080", variants.hd1080)
        case .hd1080:
            return ("hd1080", variants.hd1080)
        }
    }

    public var resolutionString: String {
        guard width > 0, height > 0 else { return "HD" }
        if width >= 3840 || height >= 2160 {
            return "4K"
        }
        return "\(width)×\(height)"
    }

    public var formattedDuration: String {
        let total = Int(durationSeconds.rounded())
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

public struct CatalogCampaign: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let badge: String
    public let accentHex: String
    public let ctaLabel: String
    public let targetCategory: String?
    public let wallpaperIDs: [String]
    public let startsAt: Date?
    public let endsAt: Date?

    public init(
        id: String,
        title: String,
        subtitle: String,
        badge: String,
        accentHex: String = "#2DD4BF",
        ctaLabel: String = "Explore",
        targetCategory: String? = nil,
        wallpaperIDs: [String] = [],
        startsAt: Date? = nil,
        endsAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
        self.accentHex = accentHex
        self.ctaLabel = ctaLabel
        self.targetCategory = targetCategory
        self.wallpaperIDs = wallpaperIDs
        self.startsAt = startsAt
        self.endsAt = endsAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case subtitle
        case badge
        case accentHex
        case ctaLabel
        case targetCategory
        case wallpaperIDs
        case startsAt
        case endsAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        self.badge = try container.decodeIfPresent(String.self, forKey: .badge) ?? "Featured"
        self.accentHex = try container.decodeIfPresent(String.self, forKey: .accentHex) ?? "#2DD4BF"
        self.ctaLabel = try container.decodeIfPresent(String.self, forKey: .ctaLabel) ?? "Explore"
        self.targetCategory = try container.decodeIfPresent(String.self, forKey: .targetCategory)
        self.wallpaperIDs = try container.decodeIfPresent([String].self, forKey: .wallpaperIDs) ?? []
        self.startsAt = try container.decodeIfPresent(Date.self, forKey: .startsAt)
        self.endsAt = try container.decodeIfPresent(Date.self, forKey: .endsAt)
    }

    public func isActive(at date: Date = Date()) -> Bool {
        if let startsAt, date < startsAt {
            return false
        }
        if let endsAt, date > endsAt {
            return false
        }
        return true
    }
}

public struct CatalogResponse: Codable, Equatable, Sendable {
    public let version: Int
    public let updatedAt: Date?
    public let categories: [String]
    public let campaigns: [CatalogCampaign]
    public let wallpapers: [CatalogWallpaper]

    public init(
        version: Int = 1,
        updatedAt: Date? = nil,
        categories: [String] = [],
        campaigns: [CatalogCampaign] = [],
        wallpapers: [CatalogWallpaper] = []
    ) {
        self.version = version
        self.updatedAt = updatedAt
        self.categories = categories
        self.campaigns = campaigns
        self.wallpapers = wallpapers
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case updatedAt
        case categories
        case campaigns
        case wallpapers
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
        self.categories = try container.decodeIfPresent([String].self, forKey: .categories) ?? []
        self.campaigns = try container.decodeIfPresent([CatalogCampaign].self, forKey: .campaigns) ?? []
        self.wallpapers = try container.decodeIfPresent([CatalogWallpaper].self, forKey: .wallpapers) ?? []
    }
}

public enum CatalogURLResolver {
    public static func resolve(_ path: String, baseURL: URL) -> URL? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lowered = trimmed.lowercased()
        if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") {
            return URL(string: trimmed)
        }

        if trimmed.hasPrefix("/") {
            return URL(string: trimmed, relativeTo: baseURL)?.absoluteURL
        }

        let baseString = baseURL.absoluteString
        let normalizedBase: URL
        if baseString.hasSuffix("/") {
            normalizedBase = baseURL
        } else if let withSlash = URL(string: baseString + "/") {
            normalizedBase = withSlash
        } else {
            normalizedBase = baseURL
        }
        return URL(string: trimmed, relativeTo: normalizedBase)?.absoluteURL
    }

    public static func normalizedBaseURL(from rawString: String) -> URL? {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let candidate: String
        let lowered = trimmed.lowercased()
        if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") {
            candidate = trimmed
        } else {
            candidate = "https://\(trimmed)"
        }

        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }
}
