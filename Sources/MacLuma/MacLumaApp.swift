import SwiftUI
import AppKit
import MacLumaCore

@MainActor
final class MacLumaAppDelegate: NSObject, NSApplicationDelegate {
    let controller = MacLumaController()
    let navigationState = DashboardNavigationState()
    let libraryInteraction = LibraryInteractionState()
    let discoverInteraction = DiscoverInteractionState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }
}

@main
struct MacLumaApp: App {
    @NSApplicationDelegateAdaptor(MacLumaAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(controller: appDelegate.controller)
        } label: {
            let isPlaying = appDelegate.controller.overallPlaybackState.isPlaying
            Image(systemName: isPlaying ? "play.desktopcomputer" : "desktopcomputer")
        }
        .menuBarExtraStyle(.window)

        Window("MacLuma", id: "main") {
            MainDashboardView(
                controller: appDelegate.controller,
                navigationState: appDelegate.navigationState,
                libraryInteraction: appDelegate.libraryInteraction,
                discoverInteraction: appDelegate.discoverInteraction
            )
            .frame(minWidth: 820, minHeight: 560)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 880, height: 580)
        .windowResizability(.contentMinSize)
    }
}
