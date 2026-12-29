import SwiftUI
import AppKit
import MacWallCore

@MainActor
final class MacWallAppDelegate: NSObject, NSApplicationDelegate {
    let controller = MacWallController()
    let navigationState = DashboardNavigationState()
    let libraryInteraction = LibraryInteractionState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }
}

@main
struct MacWallApp: App {
    @NSApplicationDelegateAdaptor(MacWallAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(controller: appDelegate.controller)
        } label: {
            let isPlaying = appDelegate.controller.overallPlaybackState.isPlaying
            Image(systemName: isPlaying ? "play.desktopcomputer" : "desktopcomputer")
        }
        .menuBarExtraStyle(.window)

        Window("MacWall", id: "main") {
            MainDashboardView(
                controller: appDelegate.controller,
                navigationState: appDelegate.navigationState,
                libraryInteraction: appDelegate.libraryInteraction
            )
            .frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 880, height: 580)
        .windowResizability(.contentMinSize)
    }
}
