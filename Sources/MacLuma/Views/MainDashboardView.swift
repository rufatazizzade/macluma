import SwiftUI
import MacLumaCore

enum DashboardTab: String, CaseIterable, Identifiable {
    case library = "Library"
    case discover = "Discover"
    case displays = "Displays"
    case battery = "Battery"
    case general = "Settings"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .library: return "photo.stack"
        case .discover: return "sparkles"
        case .displays: return "display.2"
        case .battery: return "battery.100percent.bolt"
        case .general: return "gearshape"
        }
    }
}

@MainActor
@Observable
final class DashboardNavigationState {
    var selectedTab: DashboardTab = .library
}

struct MainDashboardView: View {
    @Bindable var controller: MacLumaController
    @Bindable var navigationState: DashboardNavigationState
    @Bindable var libraryInteraction: LibraryInteractionState
    @Bindable var discoverInteraction: DiscoverInteractionState

    init(
        controller: MacLumaController,
        navigationState: DashboardNavigationState = DashboardNavigationState(),
        libraryInteraction: LibraryInteractionState = LibraryInteractionState(),
        discoverInteraction: DiscoverInteractionState = DiscoverInteractionState()
    ) {
        self.controller = controller
        self.navigationState = navigationState
        self.libraryInteraction = libraryInteraction
        self.discoverInteraction = discoverInteraction
    }

    private var nowPlayingItem: WallpaperItem? {
        guard let id = controller.globalWallpaperID else { return nil }
        return controller.wallpapers.first(where: { $0.id == id })
            ?? MacLumaController.builtInShaderWallpapers.first(where: { $0.id == id })
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 216)
                .background(ML.surface)
            Rectangle().fill(ML.hairline).frame(width: 1)
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mlCanvas()
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var detail: some View {
        switch navigationState.selectedTab {
        case .library:
            WallpaperLibraryView(controller: controller, interaction: libraryInteraction)
        case .discover:
            DiscoverView(controller: controller, interaction: discoverInteraction)
        case .displays:
            DisplaysView(controller: controller)
        case .battery:
            BatteryOptimizationView(controller: controller)
        case .general:
            GeneralSettingsView(controller: controller)
        }
    }

    private static let sidebarOrder: [DashboardTab] = [.discover, .library, .displays, .battery, .general]

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("MacLuma")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(ML.ink)
                .padding(.horizontal, 20)
                .padding(.top, 48)
                .padding(.bottom, 18)

            VStack(spacing: 2) {
                ForEach(Self.sidebarOrder) { tab in
                    let selected = navigationState.selectedTab == tab
                    Button {
                        navigationState.selectedTab = tab
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 13))
                                .frame(width: 18)
                            Text(tab.rawValue)
                                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                            Spacer()
                        }
                        .foregroundStyle(selected ? ML.ink : ML.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            selected ? ML.elevated : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            nowPlayingCard
                .padding(12)
        }
    }

    private var nowPlayingCard: some View {
        let playing = controller.overallPlaybackState.isPlaying
        return HStack(spacing: 10) {
            Group {
                if let item = nowPlayingItem, !item.isBuiltInShader {
                    ThumbnailImageView(path: item.thumbnailPath)
                } else {
                    LinearGradient(colors: [ML.elevated, ML.hairline], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .frame(width: 44, height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(nowPlayingItem?.name ?? "No wallpaper")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ML.ink)
                    .lineLimit(1)
                MLStatusDot(text: playing ? "Playing" : "Paused", color: playing ? ML.active : ML.paused)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(ML.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ML.hairline, lineWidth: 1))
    }
}
