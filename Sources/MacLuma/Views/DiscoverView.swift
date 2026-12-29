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
        GridItem(.adaptive(minimum: 200, maximum: 300), spacing: 18)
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
                MLNotice(message: error) {
                    controller.catalogErrorMessage = nil
                }
            }

            if configuredBaseURL == nil {
                setupServerView
            } else {
                catalogContentView
            }
        }
        .mlCanvas()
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
        VStack {
            Spacer()
            VStack(spacing: 16) {
                Image(systemName: "sparkles")
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(ML.accent)
                    .frame(width: 56, height: 56)
                    .background(ML.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                Text("Connect to Catalog")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(ML.ink)

                Text("Enter your MacLuma catalog server URL to browse curated live wallpapers and featured collections.")
                    .font(.system(size: 13))
                    .foregroundStyle(ML.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)

                HStack(spacing: 10) {
                    TextField("https://macluma.swedencentral.cloudapp.azure.com", text: $interaction.serverURLInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(ML.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(ML.hairline, lineWidth: 1)
                        )
                        .frame(maxWidth: 340)
                        .onSubmit {
                            connectToServer()
                        }

                    Button("Connect") {
                        connectToServer()
                    }
                    .buttonStyle(.mlPrimary)
                    .disabled(CatalogURLResolver.normalizedBaseURL(from: interaction.serverURLInput) == nil)
                }

                Text("You can update this URL or default download quality anytime in Settings.")
                    .font(.system(size: 11))
                    .foregroundStyle(ML.inkMuted)
            }
            .mlCard(padding: 32)
            .frame(maxWidth: 520)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var catalogContentView: some View {
        MLPage {
            MLPageHeader(
                title: "Discover",
                subtitle: "Curated live wallpapers ready to download"
            ) {
                HStack(spacing: 8) {
                    MLSearchField(prompt: "Search wallpapers…", text: $interaction.searchText)
                        .frame(width: 210)

                    Picker("Quality", selection: $controller.settings.preferredCatalogQuality) {
                        ForEach(CatalogQualityPreference.allCases) { quality in
                            Text(quality.shortLabel).tag(quality)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .frame(width: 116)
                    .help("Preferred download quality")

                    Button {
                        Task {
                            await controller.refreshCatalog()
                        }
                    } label: {
                        Group {
                            if controller.isLoadingCatalog {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .medium))
                            }
                        }
                        .frame(width: 14, height: 14)
                    }
                    .buttonStyle(.mlSecondaryCompact)
                    .disabled(controller.isLoadingCatalog)
                    .help("Refresh catalog")
                }
            }

            if let campaign = activeCampaign {
                CampaignHeroBannerView(
                    campaign: campaign,
                    onAction: { applyCampaignFilter(campaign) }
                )
            }

            categoryPills

            if let campaignTitle = interaction.activeCampaignTitle {
                HStack(spacing: 8) {
                    Text("Collection: \(campaignTitle)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ML.ink)
                    Button("Clear") {
                        interaction.activeCampaignWallpaperIDs = nil
                        interaction.activeCampaignTitle = nil
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ML.accent)
                }
            }

            if controller.isLoadingCatalog && controller.catalog == nil {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading catalog…")
                        .font(.system(size: 13))
                        .foregroundStyle(ML.inkSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 72)
            } else if filteredWallpapers.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 28))
                        .foregroundStyle(ML.inkMuted)
                    Text(controller.catalog == nil ? "Catalog Unavailable" : "No Matching Wallpapers")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ML.ink)
                    Text(controller.catalog == nil
                         ? "Check your catalog server URL or click Refresh to try again."
                         : "Try a different search query or category.")
                        .font(.system(size: 12))
                        .foregroundStyle(ML.inkSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 56)
                .mlCard(padding: 24)
            } else if let baseURL = configuredBaseURL {
                LazyVGrid(columns: columns, spacing: 20) {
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
    }

    private var categoryPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(availableCategories, id: \.self) { category in
                    let isSelected = interaction.selectedCategory == category
                        && interaction.activeCampaignWallpaperIDs == nil
                    MLChip(title: category, isSelected: isSelected) {
                        interaction.selectedCategory = category
                        interaction.activeCampaignWallpaperIDs = nil
                        interaction.activeCampaignTitle = nil
                    }
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func connectToServer() {
        let trimmed = interaction.serverURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let normalized = CatalogURLResolver.normalizedBaseURL(from: trimmed) else {
            controller.catalogErrorMessage = "Enter a valid catalog URL such as https://macluma.swedencentral.cloudapp.azure.com"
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

    private var startColor: Color {
        Color(catalogHex: campaign.accentHex) ?? Color(red: 0.14, green: 0.21, blue: 0.30)
    }

    private var endColor: Color {
        Color(red: 0.09, green: 0.13, blue: 0.19)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(campaign.badge.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(Color.white.opacity(0.75))

                Text(campaign.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)

                if !campaign.subtitle.isEmpty {
                    Text(campaign.subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.8))
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 16)

            Button(campaign.ctaLabel, action: onAction)
                .buttonStyle(.mlLightPill)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 24)
        .background(
            LinearGradient(
                colors: [startColor.opacity(0.88), endColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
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
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topTrailing) {
                Color.clear
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        if let thumbnailURL {
                            AsyncImage(url: thumbnailURL) { phase in
                                switch phase {
                                case .success(let image):
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                case .failure:
                                    MLArtPlaceholder()
                                case .empty:
                                    MLArtPlaceholder()
                                        .overlay {
                                            ProgressView().controlSize(.small)
                                        }
                                @unknown default:
                                    MLArtPlaceholder()
                                }
                            }
                        } else {
                            MLArtPlaceholder()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: ML.artRadius, style: .continuous))

                if isActive {
                    MLArtBadge(text: "Playing", systemImage: "checkmark")
                        .padding(8)
                } else if isInstalled {
                    MLArtBadge(text: "Installed")
                        .padding(8)
                } else if item.isFeatured {
                    MLArtBadge(text: "Featured")
                        .padding(8)
                }

                if let progress = downloadProgress {
                    VStack(spacing: 8) {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(.white)
                            .frame(maxWidth: 140)

                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        Color.black.opacity(0.55),
                        in: RoundedRectangle(cornerRadius: ML.artRadius, style: .continuous)
                    )
                }
            }
            .overlay(alignment: .bottomLeading) {
                if downloadProgress == nil && (isHovering || isActive) {
                    MLArtBadge(text: "\(variantLabel) · \(item.formattedDuration)")
                        .padding(8)
                        .allowsHitTesting(false)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: ML.artRadius, style: .continuous)
                    .strokeBorder(
                        isActive ? ML.ink.opacity(0.65) : (isHovering ? ML.ink.opacity(0.18) : ML.hairline),
                        lineWidth: isActive ? 2 : 1
                    )
            )
            .onTapGesture {
                if isInstalled {
                    onApply()
                }
            }

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ML.ink)
                        .lineLimit(1)

                    Text("\(item.category) · \(variant.formattedFileSize)")
                        .font(.system(size: 11))
                        .foregroundStyle(ML.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if downloadProgress != nil {
                    Button("Cancel", action: onCancelDownload)
                        .buttonStyle(.mlSecondaryCompact)
                } else if isInstalled {
                    if isActive {
                        MLStatusDot(text: "Active", color: ML.active)
                    } else {
                        Button("Apply", action: onApply)
                            .buttonStyle(.mlPrimaryCompact)
                    }
                } else {
                    Button("Get", action: onDownload)
                        .buttonStyle(.mlSecondaryCompact)
                }
            }
            .padding(.horizontal, 2)
        }
        .onHover(perform: onHoverChanged)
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
