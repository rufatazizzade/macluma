import SwiftUI
import AppKit
import MacLumaCore

struct GeneralSettingsView: View {
    @Bindable var controller: MacLumaController

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch MacLuma at login", isOn: Binding(
                    get: { controller.settings.launchAtLogin },
                    set: { controller.setLaunchAtLogin($0) }
                ))
            }

            Section("Discover Catalog") {
                VStack(alignment: .leading, spacing: 4) {
                    TextField(
                        "Catalog Server URL",
                        text: $controller.settings.catalogServerURL,
                        prompt: Text("https://macluma.westeurope.cloudapp.azure.com")
                    )
                    Text("URL of your MacLuma catalog server used by the Discover tab.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Picker("Default Download Quality", selection: $controller.settings.preferredCatalogQuality) {
                    ForEach(CatalogQualityPreference.allCases) { quality in
                        Text(quality.displayName).tag(quality)
                    }
                }
            }

            Section("Library & Storage") {
                Toggle(isOn: $controller.settings.copyImportedVideosToLibrary) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Copy imported videos into MacLuma Library")
                        Text("Keeps wallpapers working even if you move or delete the original file. When off, MacLuma stores a file bookmark to the original location.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Application Support Folder")
                        Text(controller.store.baseDirectory.path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.open(controller.store.baseDirectory)
                    }
                }
            }

            Section("Energy Efficiency Tips") {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Use HEVC (H.265) or H.264 MP4/MOV files so macOS uses Apple Silicon's hardware media decoder.", systemImage: "cpu")
                    Label("Keep Audio Muted so MacLuma disables audio tracks and avoids waking CoreAudio.", systemImage: "speaker.slash")
                    Label("Display sleep is never blocked by MacLuma playback.", systemImage: "moon.zzz")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
    }
}
