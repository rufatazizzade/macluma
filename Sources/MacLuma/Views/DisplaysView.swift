import SwiftUI
import MacLumaCore

struct DisplaysView: View {
    @Bindable var controller: MacLumaController

    var body: some View {
        MLPage {
            MLPageHeader(
                title: "Displays",
                subtitle: "Choose how wallpapers play across your screens"
            )

            MLSectionCard(title: "Playback & Scaling") {
                MLToggleRow(
                    title: "Use same wallpaper on all displays",
                    isOn: $controller.settings.syncAcrossDisplays
                )

                MLRow(title: "Video scaling") {
                    Picker("", selection: $controller.settings.scalingMode) {
                        ForEach(VideoScalingMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 140)
                }

                MLRow(title: "Playback speed") {
                    HStack(spacing: 8) {
                        Slider(value: $controller.settings.playbackRate, in: 0.25...2.0, step: 0.25)
                            .controlSize(.small)
                            .frame(width: 140)
                        Text(String(format: "%.2f×", controller.settings.playbackRate))
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundStyle(ML.inkSecondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }

                MLToggleRow(
                    title: "Mute audio",
                    detail: "Recommended for lower energy use",
                    isOn: $controller.settings.muteAudio
                )

                if !controller.settings.muteAudio {
                    MLRow(title: "Volume") {
                        HStack(spacing: 8) {
                            Slider(value: $controller.settings.volume, in: 0...1)
                                .controlSize(.small)
                                .frame(width: 140)
                            Text("\(Int((controller.settings.volume * 100).rounded()))%")
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(ML.inkSecondary)
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                }
            }

            MLSectionCard(title: "Day & Night") {
                MLToggleRow(
                    title: "Switch wallpaper with Light & Dark Mode",
                    detail: "Currently in \(controller.isDarkMode ? "Dark Mode" : "Light Mode")",
                    isOn: $controller.settings.appearanceSyncEnabled
                )

                if controller.settings.appearanceSyncEnabled {
                    MLRow(title: "Light Mode wallpaper") {
                        Picker("", selection: $controller.settings.lightModeWallpaperID) {
                            Text("None").tag(UUID?.none)
                            ForEach(controller.wallpapers) { item in
                                Text(item.name).tag(UUID?.some(item.id))
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 180)
                    }

                    MLRow(title: "Dark Mode wallpaper") {
                        Picker("", selection: $controller.settings.darkModeWallpaperID) {
                            Text("None").tag(UUID?.none)
                            ForEach(controller.wallpapers) { item in
                                Text(item.name).tag(UUID?.some(item.id))
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 180)
                    }
                }
            }

            MLSectionCard(title: "Rotation") {
                MLRow(
                    title: "Rotate wallpapers automatically",
                    detail: controller.settings.appearanceSyncEnabled
                        ? "Paused while Light & Dark Mode switching is on"
                        : nil
                ) {
                    Toggle("", isOn: $controller.settings.playlistEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(ML.accent)
                        .disabled(controller.settings.appearanceSyncEnabled)
                }

                if controller.settings.playlistEnabled && !controller.settings.appearanceSyncEnabled {
                    MLRow(title: "Interval") {
                        Picker("", selection: $controller.settings.playlistIntervalMinutes) {
                            Text("Every 5 minutes").tag(5)
                            Text("Every 15 minutes").tag(15)
                            Text("Every 30 minutes").tag(30)
                            Text("Every 60 minutes").tag(60)
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 160)
                    }

                    MLToggleRow(
                        title: "Shuffle order",
                        isOn: $controller.settings.playlistShuffle
                    )

                    MLRow(title: "Up next", detail: playlistScopeDescription) {
                        Button("Next") {
                            controller.advancePlaylistNow()
                        }
                        .buttonStyle(.mlSecondaryCompact)
                        .disabled(controller.wallpapers.count < 2)
                    }
                }
            }

            MLSectionCard(title: "Lock Screen & Static Frame") {
                MLToggleRow(
                    title: "Sync macOS wallpaper & Lock Screen",
                    detail: "Keep Mission Control and sleep transitions matching your video",
                    isOn: $controller.settings.syncStaticWallpaper
                )

                MLRow(title: "Update still frame") {
                    Button(controller.isSyncingStaticWallpaper ? "Syncing…" : "Sync Now") {
                        controller.syncStaticWallpaperNow()
                    }
                    .buttonStyle(.mlSecondaryCompact)
                    .disabled(controller.isSyncingStaticWallpaper || !hasAnyAssignedWallpaper)
                }
            }

            MLSectionCard(title: "Connected Displays (\(controller.displays.count))") {
                ForEach(controller.displays) { display in
                    displayRow(for: display)
                }
            }
        }
    }

    private var playlistScopeDescription: String {
        let configuredCount = controller.settings.playlistWallpaperIDs.count
        if configuredCount == 0 {
            return "Rotating all \(controller.wallpapers.count) library wallpapers"
        }
        return "Rotating \(configuredCount) selected wallpaper\(configuredCount == 1 ? "" : "s")"
    }

    private var hasAnyAssignedWallpaper: Bool {
        controller.displays.contains {
            guard let wallpaper = controller.assignedWallpaper(forDisplayID: $0.id) else {
                return false
            }
            return !wallpaper.isBuiltInShader && wallpaper.fileExists
        }
    }

    private func displayRow(for display: DisplayInfo) -> some View {
        let state = controller.playbackStateByDisplay[display.id] ?? .paused(.noWallpaper)
        let isMemoryUnloaded = controller.memoryUnloadedByDisplay[display.id] ?? false
        let coverage = controller.occlusionByDisplay[display.id] ?? 0.0
        let assigned = controller.assignedWallpaper(forDisplayID: display.id)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "display")
                    .font(.system(size: 18))
                    .foregroundStyle(ML.inkSecondary)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(display.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ML.ink)
                        if display.isMain {
                            Text("Main")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(ML.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(ML.elevated, in: Capsule())
                        }
                        if isMemoryUnloaded {
                            Text("Memory freed")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(ML.active)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(ML.active.opacity(0.14), in: Capsule())
                        }
                    }
                    Text("\(display.resolutionText) · \(Int((coverage * 100).rounded()))% covered")
                        .font(.system(size: 11))
                        .foregroundStyle(ML.inkSecondary)
                }

                Spacer()

                MLStatusDot(
                    text: state.isPlaying ? "Playing" : state.statusText,
                    color: state.isPlaying ? ML.active : ML.paused
                )
            }

            if !controller.settings.syncAcrossDisplays {
                HStack {
                    Text("Wallpaper")
                        .font(.system(size: 12))
                        .foregroundStyle(ML.inkSecondary)
                        .padding(.leading, 40)
                    Spacer()
                    Picker("", selection: Binding<UUID?>(
                        get: { assigned?.id },
                        set: { newID in
                            let item = controller.wallpapers.first(where: { $0.id == newID })
                                ?? MacLumaController.builtInShaderWallpapers.first(where: { $0.id == newID })
                            controller.assignWallpaper(item, toDisplay: display.id)
                        }
                    )) {
                        Text("None").tag(UUID?.none)
                        Section("Built-In Motion") {
                            ForEach(MacLumaController.builtInShaderWallpapers) { item in
                                Text(item.name).tag(UUID?.some(item.id))
                            }
                        }
                        if !controller.wallpapers.isEmpty {
                            Section("Your Videos") {
                                ForEach(controller.wallpapers) { item in
                                    Text(item.name).tag(UUID?.some(item.id))
                                }
                            }
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 200)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }
}
