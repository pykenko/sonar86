import SwiftUI

@main
struct Sonar86App: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @State private var library = Library()
    @State private var player = Player()
    @State private var downloader = Downloader()
    @State private var playlists = PlaylistStore()

    var body: some Scene {
        Window("Sonar86", id: "main") {
            ContentView()
                .environment(library)
                .environment(player)
                .environment(downloader)
                .environment(playlists)
                .frame(minWidth: 680, minHeight: 420)
                .tint(Theme.accent)
                .foregroundStyle(Theme.cream)
                .preferredColorScheme(.dark)
                .task { await library.reload() }
        }
        .defaultSize(width: 760, height: 560)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare binary via `swift run` (no .app bundle)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
