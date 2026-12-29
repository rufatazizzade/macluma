import SwiftUI
import AppKit
import MacLumaCore

@MainActor
@Observable
final class DiscoverInteractionState {
    var serverURLInput: String = ""
    var searchText: String = ""
    var selectedCategory: String = "All"
    var activeCampaignWallpaperIDs: Set<String>? = nil
    var activeCampaignTitle: String? = nil
    var hoveredWallpaperID: String? = nil
    var hasInitializedServerInput: Bool = false
}

struct DiscoverView: View {
    @Bindable var controller: MacLumaController
    @Bindable var interaction: DiscoverInteractionState

    init(
        controller: MacLumaController,
        interaction: DiscoverInteractionState = DiscoverInteractionState()
    ) {
        self.controller = controller
        self.interaction = interaction
    }

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 16)
    ]

    private var configuredBaseURL: URL? {
        CatalogURLResolver.normalizedBaseURL(from: controller.settings.catalogServerURL)
    }

    private var availableCategories: [String] {
        var list = ["All"]
        if let categories = controller.catalog?.categories {
            for category in categories where !category.isEmpty && !list.contains(category) {
                list.append(category)
            }
        }
        return list
    }

    private var activeCampaign: CatalogCampaign? {
        guard let campaigns = controller.catalog?.campaigns, !campaigns.isEmpty else { return nil }
        return campaigns.first(where: { $0.isActive() }) ?? campaigns.first
    }

    private var filteredWallpapers: [CatalogWallpaper] {
        guard let wallpapers = controller.catalog?.wallpapers else { return [] }
        let query = interaction.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return wallpapers.filter { item in
            if let campaignIDs = interaction.activeCampaignWallpaperIDs, !campaignIDs.contains(item.id) {
                return false
            }
            if interaction.selectedCategory != "All",
               item.category.caseInsensitiveCompare(interaction.selectedCategory) != .orderedSame {
                return false
            }
            if !query.isEmpty {
                let matchesTitle = item.title.lowercased().contains(query)
                let matchesAuthor = item.author.lowercased().contains(query)
                let matchesCategory = item.category.lowercased().contains(query)
                let matchesTags = item.tags.contains { $0.lowercased().contains(query) }
                if !(matchesTitle || matchesAuthor || matchesCategory || matchesTags) {
                    return false
                }
            }
            return true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = controller.catalogErrorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                    Spacer()
                    Button("Dismiss") {
                        controller.catalogErrorMessage = nil
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
            }

            if configuredBaseURL == nil {
                setupServerView
            } else {
                catalogContentView
            }
        }
        .navigationTitle("Discover")
        .toolbar {
            if configuredBaseURL != nil {
                ToolbarItemGroup(placement: .primaryAction) {
                    Picker("Quality", selection: $controller.settings.preferredCatalogQuality) {
                        ForEach(CatalogQualityPreference.allCases) { quality in
                            Text(quality.shortLabel).tag(quality)
                        }
                    }
                    .pickerStyle(.segmented)
                    .help("Preferred download quality")

                    Button {
                        Task {
                            await controller.refreshCatalog()
                        }
                    } label: {
                        if controller.isLoadingCatalog {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Refresh", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(controller.isLoadingCatalog)
                }
            }
        }
        .onAppear {
            if !interaction.hasInitializedServerInput {
                interaction.serverURLInput = controller.settings.catalogServerURL
                interaction.hasInitializedServerInput = true
            }
        }
        .task(id: controller.settings.catalogServerURL) {
            guard configuredBaseURL != nil, controller.catalog == nil else { return }
            await controller.refreshCatalog()
        }
    }

    private var setupServerView: some View {
        VStack(spacing: 18) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("Connect to MacLuma Catalog")
                .font(.title2.weight(.semibold))

            Text("Enter your MacLuma catalog server URL to browse curated HEVC live wallpapers, featured collections, and one-click downloads.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            HStack(spacing: 10) {
                TextField("https://macluma.westeurope.cloudapp.azure.com", text: $interaction.serverURLInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 360)
                    .onSubmit {
                        connectToServer()
                    }

                Button("Connect") {
                    connectToServer()
                }
                .buttonStyle(.borderedProminent)
                .disabled(CatalogURLResolver.normalizedBaseURL(from: interaction.serverURLInput) == nil)
            }

            Text("You can also change the catalog URL or default download quality anytime in General Settings.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var catalogContentView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let campaign = activeCampaign {
                    CampaignHeroBannerView(
                        campaign: campaign,
                        onAction: { applyCampaignFilter(campaign) }
                    )
                }

                filterBar

                if let campaignTitle = interaction.activeCampaignTitle {
                    HStack(spacing: 8) {
                        Label("Collection: \(campaignTitle)", systemImage: "sparkles")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                        Button("Clear") {
                            interaction.activeCampaignWallpaperIDs = nil
                            interaction.activeCampaignTitle = nil
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }

                if controller.isLoadingCatalog && controller.catalog == nil {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Loading curated catalog…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 64)
                } else if filteredWallpapers.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text(controller.catalog == nil ? "Catalog Unavailable" : "No Matching Wallpapers")
                            .font(.headline)
                        Text(controller.catalog == nil
                             ? "Check your catalog server URL or click Refresh to try again."
                             : "Try a different search query or category filter.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else if let baseURL = configuredBaseURL {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(filteredWallpapers) { item in
                            let installedItem = controller.installedWallpaper(forCatalogID: item.id)
                            let isActive = installedItem != nil && controller.globalWallpaperID == installedItem?.id
                            let downloadProgress = controller.downloadingCatalogIDs[item.id]
                            let selectedVariant = item.preferredVariant(for: controller.settings.preferredCatalogQuality)

                            CatalogWallpaperCardView(
                                item: item,
                                thumbnailURL: CatalogURLResolver.resolve(item.thumbnailURL, baseURL: baseURL),
                                variant: selectedVariant.variant,
                                variantLabel: selectedVariant.key == "uhd4k" ? "4K" : "1080p",
                                isInstalled: installedItem != nil,
                                isActive: isActive,
                                isHovering: interaction.hoveredWallpaperID == item.id,
                                downloadProgress: downloadProgress,
                                onHoverChanged: { hovering in
                                    interaction.hoveredWallpaperID = hovering
                                        ? item.id
                                        : (interaction.hoveredWallpaperID == item.id ? nil : interaction.hoveredWallpaperID)
                                },
                                onDownload: {
                                    controller.installCatalogWallpaper(
                                        item,
                                        quality: controller.settings.preferredCatalogQuality
                                    )
                                },
                                onCancelDownload: {
                                    controller.cancelCatalogDownload(id: item.id)
                                },
                                onApply: {
                                    controller.selectInstalledCatalogWallpaper(id: item.id)
                                }
                            )
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search wallpapers, authors, or tags…", text: $interaction.searchText)
                    .textFieldStyle(.plain)
                if !interaction.searchText.isEmpty {
                    Button {
                        interaction.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(availableCategories, id: \.self) { category in
                        let isSelected = interaction.selectedCategory == category
                            && interaction.activeCampaignWallpaperIDs == nil
                        Button {
                            interaction.selectedCategory = category
                            interaction.activeCampaignWallpaperIDs = nil
                            interaction.activeCampaignTitle = nil
                        } label: {
                            Text(category)
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected ? Color.accentColor : Color.primary.opacity(0.06),
                                    in: Capsule()
                                )
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func connectToServer() {
        let trimmed = interaction.serverURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let normalized = CatalogURLResolver.normalizedBaseURL(from: trimmed) else {
            controller.catalogErrorMessage = "Enter a valid catalog URL such as https://macluma.westeurope.cloudapp.azure.com"
            return
        }
        let cleaned = normalized.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        controller.settings.catalogServerURL = cleaned
        interaction.serverURLInput = cleaned
        Task {
            await controller.refreshCatalog()
        }
    }

    private func applyCampaignFilter(_ campaign: CatalogCampaign) {
        if let category = campaign.targetCategory, !category.isEmpty {
            interaction.selectedCategory = category
            interaction.activeCampaignWallpaperIDs = nil
            interaction.activeCampaignTitle = nil
        } else if !campaign.wallpaperIDs.isEmpty {
            interaction.selectedCategory = "All"
            interaction.activeCampaignWallpaperIDs = Set(campaign.wallpaperIDs)
            interaction.activeCampaignTitle = campaign.title
        }
    }
}

private struct CampaignHeroBannerView: View {
    let campaign: CatalogCampaign
    let onAction: () -> Void

    private var accentColor: Color {
        Color(catalogHex: campaign.accentHex) ?? .teal
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(campaign.badge.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accentColor.opacity(0.22), in: Capsule())
                    .foregroundStyle(accentColor)

                Text(campaign.title)
                    .font(.title2.weight(.bold))

                if !campaign.subtitle.isEmpty {
                    Text(campaign.subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 12)

            Button(campaign.ctaLabel, action: onAction)
                .buttonStyle(.borderedProminent)
                .tint(accentColor)
                .controlSize(.large)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    accentColor.opacity(0.22),
                    accentColor.opacity(0.06),
                    Color.primary.opacity(0.03)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(accentColor.opacity(0.32), lineWidth: 1)
        )
    }
}

private struct CatalogWallpaperCardView: View {
    let item: CatalogWallpaper
    let thumbnailURL: URL?
    let variant: CatalogVideoVariant
    let variantLabel: String
    let isInstalled: Bool
    let isActive: Bool
    let isHovering: Bool
    let downloadProgress: Double?
    let onHoverChanged: (Bool) -> Void
    let onDownload: () -> Void
    let onCancelDownload: () -> Void
    let onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let thumbnailURL {
                        AsyncImage(url: thumbnailURL) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            case .failure:
                                thumbnailPlaceholder
                            case .empty:
                                thumbnailPlaceholder
                                    .overlay {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                            @unknown default:
                                thumbnailPlaceholder
                            }
                        }
                    } else {
                        thumbnailPlaceholder
                    }
                }
                .frame(height: 132)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 6) {
                    if item.isFeatured {
                        Label("Featured", systemImage: "star.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.ultraThickMaterial, in: Capsule())
                            .foregroundStyle(.yellow)
                    }

                    if isActive {
                        Label("Active", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.ultraThickMaterial, in: Capsule())
                            .foregroundStyle(.green)
                    } else if isInstalled {
                        Label("Installed", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.ultraThickMaterial, in: Capsule())
                            .foregroundStyle(.mint)
                    }
                }
                .padding(8)

                if let progress = downloadProgress {
                    VStack(spacing: 8) {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(.accentColor)
                            .frame(maxWidth: 160)

                        Text("Downloading \(Int((progress * 100).rounded()))%")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)

                        Button("Cancel", action: onCancelDownload)
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 5) {
                    Text(variantLabel)
                    Text("·")
                    Text(item.formattedDuration)
                }
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.95))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.55), in: Capsule())
                .padding(8)
                .allowsHitTesting(false)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isActive ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: isActive ? 2.5 : 1)
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(item.author)
                        .lineLimit(1)
                    Text("·")
                    Text(variant.formattedFileSize)
                    Spacer()
                    Label("\(item.downloadCount)", systemImage: "arrow.down.circle")
                        .monospacedDigit()
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            HStack {
                if downloadProgress != nil {
                    Text("Downloading…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel", action: onCancelDownload)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                } else if isInstalled {
                    Label("Installed", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.mint)
                    Spacer()
                    Button(isActive ? "Active" : "Apply", action: onApply)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(isActive)
                } else {
                    Text(item.category)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                    Spacer()
                    Button {
                        onDownload()
                    } label: {
                        Label("Download", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isHovering ? Color.primary.opacity(0.05) : Color.primary.opacity(0.02))
        )
        .onHover { hovering in
            onHoverChanged(hovering)
        }
    }

    private var thumbnailPlaceholder: some View {
        LinearGradient(
            colors: [
                Color.secondary.opacity(0.2),
                Color.secondary.opacity(0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay {
            Image(systemName: "film")
                .font(.title2)
                .foregroundStyle(.secondary.opacity(0.6))
        }
    }
}

private extension Color {
    init?(catalogHex: String) {
        let cleaned = catalogHex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
