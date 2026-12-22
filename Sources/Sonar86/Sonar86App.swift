import SwiftUI

@main
struct Sonar86App: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @State private var library = Library()
    @State private var player = Player()
    @State private var downloader = Downloader()
    @State private var playlists = PlaylistStore()
    @State private var history = HistoryStore()
    @State private var discord = DiscordPresenceExtension()
    @State private var showingSplash = true

    var body: some Scene {
        Window("Sonar86", id: "main") {
            ZStack {
                ContentView()
                if showingSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .environment(library)
            .environment(player)
            .environment(downloader)
            .environment(playlists)
            .environment(history)
            .frame(minWidth: 780, minHeight: 440)
            .tint(Theme.accent)
            .foregroundStyle(Theme.cream)
            .preferredColorScheme(.dark)
            .task {
                downloader.onSaved = { [library] in await library.reload() }
                player.onPlayCounted = { [history] track in history.record(track) }
                SpaceBarShortcut.install(for: player)
                await library.reload()
                player.restoreSession(from: library)
                discord.restart()   // starts the Discord extension if it's turned on
            }
            .task {
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation(.easeOut(duration: 0.4)) { showingSplash = false }
            }
        }
        .defaultSize(width: 920, height: 600)
        .commands { PlayerCommands(player: player) }

        Settings {
            SettingsView()
                .environment(discord)
        }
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
