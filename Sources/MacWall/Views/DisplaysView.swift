import SwiftUI
import MacWallCore

struct DisplaysView: View {
    @Bindable var controller: MacWallController

    var body: some View {
        Form {
            Section("Playback & Scaling") {
                Toggle("Use same wallpaper on all displays", isOn: $controller.settings.syncAcrossDisplays)

                Picker("Video Scaling", selection: $controller.settings.scalingMode) {
                    ForEach(VideoScalingMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                HStack {
                    Text("Playback Speed")
                    Spacer()
                    Slider(value: $controller.settings.playbackRate, in: 0.25...2.0, step: 0.25)
                        .frame(width: 180)
                    Text(String(format: "%.2f×", controller.settings.playbackRate))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                Toggle("Mute Audio (Recommended for Battery)", isOn: $controller.settings.muteAudio)

                if !controller.settings.muteAudio {
                    HStack {
                        Text("Volume")
                        Spacer()
                        Slider(value: $controller.settings.volume, in: 0...1)
                            .frame(width: 180)
                        Text("\(Int((controller.settings.volume * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }

            Section("Day / Night (Appearance Sync)") {
                HStack {
                    Toggle("Switch wallpaper with Light & Dark Mode", isOn: $controller.settings.appearanceSyncEnabled)
                    Spacer()
                    Label(
                        controller.isDarkMode ? "Dark Mode" : "Light Mode",
                        systemImage: controller.isDarkMode ? "moon.stars.fill" : "sun.max.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if controller.settings.appearanceSyncEnabled {
                    Picker("Light Mode Wallpaper", selection: $controller.settings.lightModeWallpaperID) {
                        Text("None").tag(UUID?.none)
                        ForEach(controller.wallpapers) { item in
                            Text(item.name).tag(UUID?.some(item.id))
                        }
                    }

                    Picker("Dark Mode Wallpaper", selection: $controller.settings.darkModeWallpaperID) {
                        Text("None").tag(UUID?.none)
                        ForEach(controller.wallpapers) { item in
                            Text(item.name).tag(UUID?.some(item.id))
                        }
                    }
                }
            }

            Section("Playlist Rotation") {
                Toggle("Rotate wallpapers automatically", isOn: $controller.settings.playlistEnabled)
                    .disabled(controller.settings.appearanceSyncEnabled)

                if controller.settings.appearanceSyncEnabled {
                    Text("Playlist rotation is paused while Day / Night Appearance Sync is enabled.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if controller.settings.playlistEnabled {
                    Picker("Rotation Interval", selection: $controller.settings.playlistIntervalMinutes) {
                        Text("Every 5 minutes").tag(5)
                        Text("Every 15 minutes").tag(15)
                        Text("Every 30 minutes").tag(30)
                        Text("Every 60 minutes").tag(60)
                    }

                    Toggle("Shuffle order", isOn: $controller.settings.playlistShuffle)

                    HStack {
                        Text(playlistScopeDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            controller.advancePlaylistNow()
                        } label: {
                            Label("Next Wallpaper", systemImage: "forward.end.fill")
                        }
                        .disabled(controller.wallpapers.count < 2)
                    }
                }
            }

            Section("Static Wallpaper & Lock Screen") {
                Toggle("Sync static macOS wallpaper & Lock Screen frame", isOn: $controller.settings.syncStaticWallpaper)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update macOS Wallpaper Frame")
                        Text("Extracts a high-resolution still frame so Mission Control, Lock Screen, and sleep transitions match your video.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(controller.isSyncingStaticWallpaper ? "Syncing…" : "Sync Now") {
                        controller.syncStaticWallpaperNow()
                    }
                    .disabled(controller.isSyncingStaticWallpaper || !hasAnyAssignedWallpaper)
                }
            }

            Section("Connected Displays (\(controller.displays.count))") {
                ForEach(controller.displays) { display in
                    displayRow(for: display)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Displays")
    }

    private var playlistScopeDescription: String {
        let configuredCount = controller.settings.playlistWallpaperIDs.count
        if configuredCount == 0 {
            return "Rotates through all \(controller.wallpapers.count) library wallpapers"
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

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "display")
                    .font(.title2)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(display.name)
                            .font(.headline)
                        if display.isMain {
                            Text("Main")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.15), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                        if isMemoryUnloaded {
                            Text("RAM Freed")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.15), in: Capsule())
                                .foregroundStyle(Color.green)
                        }
                    }
                    Text("\(display.resolutionText) · Coverage \(Int((coverage * 100).rounded()))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(state.isPlaying ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(state.statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !controller.settings.syncAcrossDisplays {
                Picker("Wallpaper", selection: Binding<UUID?>(
                    get: { assigned?.id },
                    set: { newID in
                        let item = controller.wallpapers.first(where: { $0.id == newID })
                            ?? MacWallController.builtInShaderWallpapers.first(where: { $0.id == newID })
                        controller.assignWallpaper(item, toDisplay: display.id)
                    }
                )) {
                    Text("None").tag(UUID?.none)
                    Section("Built-In Metal Shaders") {
                        ForEach(MacWallController.builtInShaderWallpapers) { item in
                            Text(item.name).tag(UUID?.some(item.id))
                        }
                    }
                    if !controller.wallpapers.isEmpty {
                        Section("Video Library") {
                            ForEach(controller.wallpapers) { item in
                                Text(item.name).tag(UUID?.some(item.id))
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
