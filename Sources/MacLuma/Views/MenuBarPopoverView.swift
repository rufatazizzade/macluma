import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MacLumaCore

struct MenuBarPopoverView: View {
    @Bindable var controller: MacLumaController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            Divider()
            telemetrySection
            Divider()
            quickSwitchSection
            Divider()
            quickTogglesSection
            Divider()
            footerSection
        }
        .padding(14)
        .frame(width: 330)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            Image(systemName: controller.overallPlaybackState.isPlaying ? "play.circle.fill" : "pause.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(controller.overallPlaybackState.isPlaying ? .green : .orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("MacLuma")
                    .font(.headline)
                Text(controller.overallPlaybackState.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if controller.wallpapers.count > 1 && !controller.settings.appearanceSyncEnabled {
                Button {
                    controller.advancePlaylistNow()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Next Wallpaper")
            }

            Button {
                controller.toggleManualPause()
            } label: {
                Image(systemName: controller.isManuallyPaused ? "play.fill" : "pause.fill")
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .help(controller.isManuallyPaused ? "Resume Wallpaper" : "Pause Wallpaper")
        }
    }

    private var telemetrySection: some View {
        HStack(spacing: 8) {
            telemetryChip(
                icon: controller.powerSnapshot.isOnBattery ? "battery.75percent" : "bolt.fill",
                text: powerSourceLabel,
                tint: controller.powerSnapshot.isOnBattery ? .orange : .green
            )

            if controller.powerSnapshot.isLowPowerMode {
                telemetryChip(icon: "leaf.fill", text: "Low Power", tint: .yellow)
            } else {
                telemetryChip(
                    icon: "thermometer.medium",
                    text: controller.powerSnapshot.thermalLabel,
                    tint: controller.powerSnapshot.thermalState == .nominal ? .secondary : .orange
                )
            }

            Spacer()
        }
    }

    private var powerSourceLabel: String {
        if let pct = controller.powerSnapshot.batteryPercent {
            return controller.powerSnapshot.isOnBattery ? "Battery \(pct)%" : "AC · \(pct)%"
        }
        return controller.powerSnapshot.isOnBattery ? "Battery" : "AC Power"
    }

    private func telemetryChip(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(tint)
            Text(text)
                .font(.caption2.weight(.medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.quaternary.opacity(0.6), in: Capsule())
    }

    private var quickSwitchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Wallpapers")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Add Video…") {
                    presentVideoPicker()
                }
                .buttonStyle(.link)
                .font(.caption)
            }

            if controller.wallpapers.isEmpty {
                Button {
                    presentVideoPicker()
                } label: {
                    HStack {
                        Image(systemName: "plus.rectangle.on.folder")
                        Text("Import your first video wallpaper")
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(controller.wallpapers.prefix(8)) { item in
                            let isSelected = controller.globalWallpaperID == item.id
                            Button {
                                controller.selectGlobalWallpaper(item)
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    ThumbnailImageView(path: item.thumbnailPath)
                                        .frame(width: 96, height: 58)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))

                                    LinearGradient(
                                        colors: [.clear, .black.opacity(0.7)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 6))

                                    Text(item.name)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .padding(.horizontal, 5)
                                        .padding(.bottom, 4)
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var quickTogglesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Pause on Battery", isOn: $controller.settings.pauseOnBattery)
                .toggleStyle(.switch)
                .controlSize(.small)
            Toggle("Pause When Covered", isOn: $controller.settings.pauseWhenOccluded)
                .toggleStyle(.switch)
                .controlSize(.small)
            Toggle("Pause in Low Power Mode", isOn: $controller.settings.pauseOnLowPowerMode)
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .font(.callout)
    }

    private var footerSection: some View {
        HStack {
            Button("Library & Settings…") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .font(.callout)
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
            ZStack {
                Color.secondary.opacity(0.2)
                Image(systemName: "film")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
