import SwiftUI
import MacLumaCore

enum DashboardTab: String, CaseIterable, Identifiable {
    case library = "Wallpapers"
    case discover = "Discover"
    case displays = "Displays"
    case battery = "Battery & Power"
    case general = "General"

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

    var body: some View {
        NavigationSplitView {
            List(DashboardTab.allCases, selection: $navigationState.selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.symbol)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .bottom) {
                sidebarStatusCard
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 240)
        } detail: {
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
    }

    private var sidebarStatusCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(controller.overallPlaybackState.isPlaying ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(controller.overallPlaybackState.isPlaying ? "Active" : "Paused")
                    .font(.caption.weight(.semibold))
                Spacer()
                Button {
                    controller.toggleManualPause()
                } label: {
                    Image(systemName: controller.isManuallyPaused ? "play.fill" : "pause.fill")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            Text(controller.overallPlaybackState.statusText)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .padding(10)
    }
}
