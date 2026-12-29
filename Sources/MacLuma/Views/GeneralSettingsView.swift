import SwiftUI
import AppKit
import MacLumaCore

struct GeneralSettingsView: View {
    @Bindable var controller: MacLumaController

    var body: some View {
        MLPage {
            MLPageHeader(
                title: "Settings",
                subtitle: "Startup, catalog source, and local storage"
            )

            MLSectionCard(title: "Startup") {
                MLToggleRow(
                    title: "Launch MacLuma at login",
                    isOn: Binding(
                        get: { controller.settings.launchAtLogin },
                        set: { controller.setLaunchAtLogin($0) }
                    )
                )
            }

            MLSectionCard(title: "Discover Catalog") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Server URL")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ML.ink)
                    TextField(
                        "https://macluma.swedencentral.cloudapp.azure.com",
                        text: $controller.settings.catalogServerURL
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(ML.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(ML.hairline, lineWidth: 1)
                    )
                    Text("Used by Discover to fetch wallpapers and featured collections.")
                        .font(.system(size: 11))
                        .foregroundStyle(ML.inkSecondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                MLRow(title: "Default download quality") {
                    Picker("", selection: $controller.settings.preferredCatalogQuality) {
                        ForEach(CatalogQualityPreference.allCases) { quality in
                            Text(quality.displayName).tag(quality)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 150)
                }
            }

            MLSectionCard(title: "Storage") {
                MLToggleRow(
                    title: "Copy imported videos to Library",
                    detail: "Keeps wallpapers working even if you move or delete the original file",
                    isOn: $controller.settings.copyImportedVideosToLibrary
                )

                MLRow(
                    title: "Library folder",
                    detail: controller.store.baseDirectory.path
                ) {
                    Button("Show in Finder") {
                        NSWorkspace.shared.open(controller.store.baseDirectory)
                    }
                    .buttonStyle(.mlSecondaryCompact)
                }
            }

            MLSectionCard(title: "Tips") {
                tipRow(icon: "cpu", text: "HEVC (H.265) and H.264 videos use Apple Silicon hardware decoding for very low battery use.")
                tipRow(icon: "speaker.slash", text: "Keep audio muted so MacLuma avoids waking the audio engine.")
                tipRow(icon: "moon.zzz", text: "Display sleep is never blocked by MacLuma.")
            }
        }
    }

    private func tipRow(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(ML.inkSecondary)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(ML.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}
