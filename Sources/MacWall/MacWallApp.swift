import SwiftUI
import MacWallCore

@main
struct MacWallApp: App {
    var body: some Scene {
        MenuBarExtra("MacWall", systemImage: "play.desktopcomputer") {
            Text("MacWall")
            Divider()
            Button("Quit MacWall") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
