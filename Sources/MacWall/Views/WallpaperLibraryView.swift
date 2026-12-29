import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MacWallCore

@MainActor
@Observable
final class LibraryInteractionState {
    var isDropTargeted: Bool = false
    var hoveredWallpaperID: UUID? = nil
    var hoveredShaderPreset: ShaderPreset? = nil
}

struct WallpaperLibraryView: View {
    @Bindable var controller: MacWallController
    @Bindable var interaction: LibraryInteractionState

    init(controller: MacWallController, interaction: LibraryInteractionState = LibraryInteractionState()) {
        self.controller = controller
        self.interaction = interaction
    }

    private let columns = [
        GridItem(.adaptive(minimum: 210, maximum: 260), spacing: 16)
    ]

    var body: some View {
        VStack(spacing: 0) {
            if let error = controller.importErrorMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                    Spacer()
                    Button("Dismiss") {
                        controller.importErrorMessage = nil
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    builtInShadersSection

                    Divider()

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Video Wallpapers")
                                .font(.headline)
                            Spacer()
                            if !controller.wallpapers.isEmpty {
                                Text("\(controller.wallpapers.count) imported")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if controller.wallpapers.isEmpty {
                            emptyStateView
                        } else {
                            LazyVGrid(columns: columns, spacing: 16) {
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
                .padding(20)
            }
        }
        .overlay {
            if interaction.isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .background(Color.accentColor.opacity(0.08).clipShape(RoundedRectangle(cornerRadius: 12)))
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $interaction.isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .navigationTitle("Wallpapers")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if controller.isImporting {
                    ProgressView()
                        .controlSize(.small)
                }

                Button {
                    presentVideoPicker()
                } label: {
                    Label("Add Video", systemImage: "plus")
                }
            }
        }
    }

    private var builtInShadersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label("Built-In Metal Shaders (30fps)", systemImage: "sparkles")
                    .font(.headline)
                Spacer()
                Text("Procedural · Zero video files required")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        VStack(spacing: 14) {
            Image(systemName: "film.stack")
                .font(.system(size: 46))
                .foregroundStyle(.secondary)

            Text("No Video Wallpapers Yet")
                .font(.title2.weight(.semibold))

            Text("Drop .mp4 or .mov files here, or click Add Video to import.\nHEVC (H.265) and H.264 videos use Apple Silicon hardware decoding for minimal battery use.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            Button {
                presentVideoPicker()
            } label: {
                Label("Import Video Wallpapers", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                ThumbnailImageView(path: item.thumbnailPath)
                    .overlay(Color.black.opacity(item.dimmingOpacity))
                    .frame(height: 126)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 6) {
                    if item.isOptimizedForBattery {
                        Label("Optimized", systemImage: "leaf.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.ultraThickMaterial, in: Capsule())
                            .foregroundStyle(.mint)
                    }

                    if isActive {
                        Label("Active", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.ultraThickMaterial, in: Capsule())
                            .foregroundStyle(.green)
                    }

                    if !item.fileExists {
                        Label("Missing", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.red.opacity(0.85), in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                .padding(8)

                if isOptimizing {
                    VStack(spacing: 8) {
                        ProgressView(value: optimizationProgress)
                            .progressViewStyle(.linear)
                            .tint(.accentColor)
                            .frame(maxWidth: 160)

                        Text("Optimizing \(Int((optimizationProgress * 100).rounded()))%")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)

                        Button("Cancel", action: onCancelOptimize)
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .overlay(alignment: .bottomLeading) {
                if item.dimmingOpacity > 0 {
                    Label("\(dimmingPercent)%", systemImage: "sun.min.fill")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.ultraThickMaterial, in: Capsule())
                        .foregroundStyle(.primary)
                        .padding(8)
                        .allowsHitTesting(false)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isActive ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: isActive ? 2.5 : 1)
            )
            .onTapGesture(perform: onSelect)

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text("\(item.resolutionString) · \(item.formattedDuration) · \(item.formattedFileSize)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Button("Set as Wallpaper", action: onSelect)
                    if isOptimizing {
                        Button("Cancel Optimization", action: onCancelOptimize)
                    } else {
                        Button("Optimize for Battery (HEVC 30fps)", action: onOptimize)
                            .disabled(isAnyOptimizationRunning || item.isOptimizedForBattery || !item.fileExists)
                    }
                    Button("Reveal in Finder", action: onReveal)
                    Divider()
                    Button("Remove from Library", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 22)
            }

            HStack(spacing: 6) {
                Image(systemName: "sun.min")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("Dimming Overlay")

                Slider(
                    value: Binding(
                        get: { item.dimmingOpacity },
                        set: { onDimmingChanged($0) }
                    ),
                    in: WallpaperItem.dimmingOpacityRange
                )
                .controlSize(.mini)
                .accessibilityLabel("Dimming for \(item.name)")

                Text("\(dimmingPercent)%")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 30, alignment: .trailing)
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
                    .frame(width: 196, height: 108)
                    .overlay(alignment: .bottomLeading) {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.caption2)
                            Text("30fps")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.35), in: Capsule())
                        .padding(8)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    if isActive {
                        Label("Active", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.ultraThickMaterial, in: Capsule())
                            .foregroundStyle(.green)
                            .padding(8)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isActive ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: isActive ? 2.5 : 1)
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.displayName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text(preset.subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isHovering ? Color.primary.opacity(0.05) : Color.primary.opacity(0.02))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            onHoverChanged(hovering)
        }
    }
}
