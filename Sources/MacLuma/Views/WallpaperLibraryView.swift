import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MacLumaCore

@MainActor
@Observable
final class LibraryInteractionState {
    var isDropTargeted: Bool = false
    var hoveredWallpaperID: UUID? = nil
    var hoveredShaderPreset: ShaderPreset? = nil
}

struct WallpaperLibraryView: View {
    @Bindable var controller: MacLumaController
    @Bindable var interaction: LibraryInteractionState

    init(controller: MacLumaController, interaction: LibraryInteractionState = LibraryInteractionState()) {
        self.controller = controller
        self.interaction = interaction
    }

    private let columns = [
        GridItem(.adaptive(minimum: 200, maximum: 300), spacing: 18)
    ]

    private var activeVideoWallpaper: WallpaperItem? {
        guard let id = controller.globalWallpaperID else { return nil }
        return controller.wallpapers.first(where: { $0.id == id })
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = controller.importErrorMessage {
                MLNotice(message: error) {
                    controller.importErrorMessage = nil
                }
            }

            MLPage {
                MLPageHeader(
                    title: "Library",
                    subtitle: librarySubtitle
                ) {
                    HStack(spacing: 10) {
                        if controller.isImporting {
                            ProgressView()
                                .controlSize(.small)
                        }

                        Button {
                            presentVideoPicker()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text("Add Video")
                            }
                        }
                        .buttonStyle(.mlPrimaryCompact)
                    }
                }

                builtInShadersSection

                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Your Videos")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(ML.ink)
                        Spacer()
                        if let active = activeVideoWallpaper {
                            HStack(spacing: 8) {
                                Image(systemName: "sun.min")
                                    .font(.system(size: 11))
                                    .foregroundStyle(ML.inkSecondary)
                                Text("Dimming")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(ML.inkSecondary)
                                Slider(
                                    value: Binding(
                                        get: { active.dimmingOpacity },
                                        set: { controller.updateDimmingOpacity($0, for: active.id) }
                                    ),
                                    in: WallpaperItem.dimmingOpacityRange
                                )
                                .controlSize(.mini)
                                .frame(width: 100)
                                .accessibilityLabel("Dimming for \(active.name)")
                                Text("\(Int((active.dimmingOpacity * 100).rounded()))%")
                                    .font(.system(size: 11).monospacedDigit())
                                    .foregroundStyle(ML.inkSecondary)
                                    .frame(width: 28, alignment: .trailing)
                            }
                        }
                    }

                    if controller.wallpapers.isEmpty {
                        emptyStateView
                    } else {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(controller.wallpapers) { item in
                                WallpaperCardView(
                                    item: item,
                                    isActive: controller.globalWallpaperID == item.id,
                                    isHovering: interaction.hoveredWallpaperID == item.id,
                                    isOptimizing: controller.optimizingWallpaperID == item.id,
                                    isAnyOptimizationRunning: controller.optimizingWallpaperID != nil,
                                    optimizationProgress: controller.optimizingWallpaperID == item.id ? controller.optimizationProgress : 0,
                                    onHoverChanged: { hovering in
                                        interaction.hoveredWallpaperID = hovering ? item.id : (interaction.hoveredWallpaperID == item.id ? nil : interaction.hoveredWallpaperID)
                                    },
                                    onSelect: { controller.selectGlobalWallpaper(item) },
                                    onDimmingChanged: { controller.updateDimmingOpacity($0, for: item.id) },
                                    onOptimize: { controller.optimizeWallpaper(item) },
                                    onCancelOptimize: { controller.cancelOptimization() },
                                    onReveal: { NSWorkspace.shared.activateFileViewerSelecting([item.fileURL]) },
                                    onDelete: { controller.removeWallpaper(item) }
                                )
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if interaction.isDropTargeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(ML.accent, style: StrokeStyle(lineWidth: 2.5, dash: [8]))
                    .background(ML.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(16)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $interaction.isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private var librarySubtitle: String {
        if controller.wallpapers.isEmpty {
            return "Import videos or pick a built-in gradient"
        }
        let count = controller.wallpapers.count
        return "\(count) video wallpaper\(count == 1 ? "" : "s") saved on this Mac"
    }

    private var builtInShadersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Built-In Motion")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ML.ink)
                Spacer()
                Text("Smooth gradients · No files needed")
                    .font(.system(size: 11))
                    .foregroundStyle(ML.inkSecondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(ShaderPreset.allCases) { preset in
                        ShaderPresetCardView(
                            preset: preset,
                            isActive: controller.globalWallpaperID == preset.stableWallpaperID,
                            isHovering: interaction.hoveredShaderPreset == preset,
                            onHoverChanged: { hovering in
                                interaction.hoveredShaderPreset = hovering ? preset : (interaction.hoveredShaderPreset == preset ? nil : interaction.hoveredShaderPreset)
                            },
                            onSelect: {
                                controller.selectShaderPreset(preset)
                            }
                        )
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "film.stack")
                .font(.system(size: 32))
                .foregroundStyle(ML.inkMuted)

            Text("No Videos Yet")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ML.ink)

            Text("Drop .mp4 or .mov files anywhere here, or click Add Video to import.")
                .font(.system(size: 13))
                .foregroundStyle(ML.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            Button("Import Videos…") {
                presentVideoPicker()
            }
            .buttonStyle(.mlPrimary)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .mlCard(padding: 36)
    }

    private func presentVideoPicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie, .video]
        panel.title = "Import Video Wallpapers"

        if panel.runModal() == .OK {
            let urls = panel.urls
            Task {
                await controller.importVideos(urls: urls)
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let urlProviders = providers.filter { $0.canLoadObject(ofClass: URL.self) }
        guard !urlProviders.isEmpty else { return false }

        Task {
            var droppedURLs: [URL] = []
            for provider in urlProviders {
                if let url = await loadURL(from: provider) {
                    droppedURLs.append(url)
                }
            }
            if !droppedURLs.isEmpty {
                await controller.importVideos(urls: droppedURLs)
            }
        }
        return true
    }

    private func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                continuation.resume(returning: url)
            }
        }
    }
}

private struct WallpaperCardView: View {
    let item: WallpaperItem
    let isActive: Bool
    let isHovering: Bool
    let isOptimizing: Bool
    let isAnyOptimizationRunning: Bool
    let optimizationProgress: Double
    let onHoverChanged: (Bool) -> Void
    let onSelect: () -> Void
    let onDimmingChanged: (Double) -> Void
    let onOptimize: () -> Void
    let onCancelOptimize: () -> Void
    let onReveal: () -> Void
    let onDelete: () -> Void

    private var dimmingPercent: Int {
        Int((item.dimmingOpacity * 100).rounded())
    }

    private static let dimmingPresets: [Double] = [0.0, 0.15, 0.30, 0.45, 0.60, 0.75]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topTrailing) {
                Color.clear
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        ThumbnailImageView(path: item.thumbnailPath)
                            .overlay(Color.black.opacity(item.dimmingOpacity))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: ML.artRadius, style: .continuous))

                HStack(spacing: 5) {
                    if !item.fileExists {
                        MLArtBadge(text: "Missing", systemImage: "exclamationmark.triangle.fill")
                    } else if isActive {
                        MLArtBadge(text: "Playing", systemImage: "checkmark")
                    } else if item.isOptimizedForBattery {
                        MLArtBadge(text: "Optimized")
                    }
                }
                .padding(8)

                if isOptimizing {
                    VStack(spacing: 8) {
                        ProgressView(value: optimizationProgress)
                            .progressViewStyle(.linear)
                            .tint(.white)
                            .frame(maxWidth: 140)

                        Text("Optimizing \(Int((optimizationProgress * 100).rounded()))%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)

                        Button("Cancel", action: onCancelOptimize)
                            .buttonStyle(.mlLightPill)
                            .controlSize(.mini)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        Color.black.opacity(0.58),
                        in: RoundedRectangle(cornerRadius: ML.artRadius, style: .continuous)
                    )
                }
            }
            .overlay(alignment: .bottomLeading) {
                if item.dimmingOpacity > 0 && !isOptimizing {
                    MLArtBadge(text: "Dim \(dimmingPercent)%")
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
            .onTapGesture(perform: onSelect)

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ML.ink)
                        .lineLimit(1)
                    Text("\(item.resolutionString) · \(item.formattedFileSize)")
                        .font(.system(size: 11))
                        .foregroundStyle(ML.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Menu {
                    cardMenuItems
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ML.inkSecondary)
                        .frame(width: 24, height: 24)
                        .background(isHovering ? ML.elevated : Color.clear, in: Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 2)
        }
        .contextMenu {
            cardMenuItems
        }
        .onHover(perform: onHoverChanged)
    }

    @ViewBuilder
    private var cardMenuItems: some View {
        Button("Set as Wallpaper", action: onSelect)

        Menu("Dimming (\(dimmingPercent)%)") {
            ForEach(Self.dimmingPresets, id: \.self) { level in
                let label = "\(Int((level * 100).rounded()))%"
                Button {
                    onDimmingChanged(level)
                } label: {
                    if abs(item.dimmingOpacity - level) < 0.03 {
                        Label(label, systemImage: "checkmark")
                    } else {
                        Text(label)
                    }
                }
            }
        }

        if isOptimizing {
            Button("Cancel Optimization", action: onCancelOptimize)
        } else {
            Button("Optimize for Battery (HEVC 30fps)", action: onOptimize)
                .disabled(isAnyOptimizationRunning || item.isOptimizedForBattery || !item.fileExists)
        }

        Button("Reveal in Finder", action: onReveal)
        Divider()
        Button("Remove from Library", role: .destructive, action: onDelete)
    }
}

private struct ShaderPresetCardView: View {
    let preset: ShaderPreset
    let isActive: Bool
    let isHovering: Bool
    let onHoverChanged: (Bool) -> Void
    let onSelect: () -> Void

    private var gradientColors: [Color] {
        preset.previewColors.map { Color(red: $0.0, green: $0.1, blue: $0.2) }
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: 192, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: ML.artRadius, style: .continuous))

                    if isActive {
                        MLArtBadge(text: "Playing", systemImage: "checkmark")
                            .padding(8)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: ML.artRadius, style: .continuous)
                        .strokeBorder(
                            isActive ? ML.ink.opacity(0.65) : (isHovering ? ML.ink.opacity(0.18) : ML.hairline),
                            lineWidth: isActive ? 2 : 1
                        )
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ML.ink)
                        .lineLimit(1)
                    Text(preset.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(ML.inkSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 2)
            }
        }
        .buttonStyle(.plain)
        .onHover(perform: onHoverChanged)
    }
}
