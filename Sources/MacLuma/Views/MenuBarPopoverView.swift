import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MacLumaCore

struct MenuBarPopoverView: View {
    @Bindable var controller: MacLumaController
    @Environment(\.openWindow) private var openWindow

    private var activeItem: WallpaperItem? {
        guard let id = controller.globalWallpaperID else { return nil }
        return controller.wallpapers.first(where: { $0.id == id })
            ?? MacLumaController.builtInShaderWallpapers.first(where: { $0.id == id })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            nowPlayingCard
            quickSwitchSection
            quickTogglesCard
            footerSection
        }
        .padding(14)
        .frame(width: 320)
        .background(ML.canvas)
    }

    private var nowPlayingCard: some View {
        let playing = controller.overallPlaybackState.isPlaying
        return VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let item = activeItem, !item.isBuiltInShader {
                        ThumbnailImageView(path: item.thumbnailPath)
                    } else if let item = activeItem,
                              let preset = ShaderPreset.allCases.first(where: { $0.stableWallpaperID == item.id }) {
                        LinearGradient(
                            colors: preset.previewColors.map { Color(red: $0.0, green: $0.1, blue: $0.2) },
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        MLArtPlaceholder()
                    }
                }
                .frame(height: 118)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                LinearGradient(
                    colors: [.clear, .black.opacity(0.62)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(activeItem?.name ?? "No wallpaper selected")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        MLStatusDot(
                            text: playing ? "Playing" : controller.overallPlaybackState.statusText,
                            color: playing ? Color(red: 0.20, green: 0.83, blue: 0.60) : Color(red: 0.96, green: 0.62, blue: 0.04)
                        )
                    }
                    Spacer()

                    if controller.wallpapers.count > 1 && !controller.settings.appearanceSyncEnabled {
                        Button {
                            controller.advancePlaylistNow()
                        } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 26, height: 26)
                                .background(Color.black.opacity(0.45), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Next Wallpaper")
                    }

                    Button(controller.isManuallyPaused ? "Resume" : "Pause") {
                        controller.toggleManualPause()
                    }
                    .buttonStyle(.mlLightPill)
                    .controlSize(.mini)
                }
                .padding(10)
            }
        }
        .mlCard(padding: 8)
    }

    private var quickSwitchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Quick Switch")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ML.inkSecondary)
                Spacer()
                Button("Add Video") {
                    presentVideoPicker()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ML.accent)
            }
            .padding(.horizontal, 2)

            if controller.wallpapers.isEmpty {
                Button {
                    presentVideoPicker()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Import your first video wallpaper")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(ML.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(ML.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ML.hairline, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(controller.wallpapers.prefix(8)) { item in
                            let isSelected = controller.globalWallpaperID == item.id
                            Button {
                                controller.selectGlobalWallpaper(item)
                            } label: {
                                ThumbnailImageView(path: item.thumbnailPath)
                                    .frame(width: 84, height: 50)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(
                                                isSelected ? ML.ink : ML.hairline,
                                                lineWidth: isSelected ? 2 : 1
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(item.name)
                        }
                    }
                }
            }
        }
    }

    private var quickTogglesCard: some View {
        MLSectionCard {
            MLToggleRow(
                title: "Pause on battery",
                isOn: $controller.settings.pauseOnBattery
            )
            MLToggleRow(
                title: "Pause when covered",
                isOn: $controller.settings.pauseWhenOccluded
            )
            MLToggleRow(
                title: "Pause in Low Power Mode",
                isOn: $controller.settings.pauseOnLowPowerMode
            )
        }
    }

    private var footerSection: some View {
        HStack(spacing: 10) {
            Button("Open MacLuma") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(.mlPrimary)

            Spacer()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(ML.inkSecondary)
            .padding(.horizontal, 6)
        }
    }

    private func presentVideoPicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie, .video]
        panel.title = "Select Video Wallpapers"

        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            let urls = panel.urls
            Task {
                await controller.importVideos(urls: urls)
            }
        }
    }
}

struct ThumbnailImageView: View {
    let path: String?

    var body: some View {
        if let path, let nsImage = NSImage(contentsOfFile: path) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            MLArtPlaceholder()
        }
    }
}
