import AppKit
import SwiftUI

/// The "Controls" menu in the menu bar, with keyboard shortcuts.
struct PlayerCommands: Commands {
    let player: Player

    var body: some Commands {
        CommandMenu("Controls") {
            Button(player.isPlaying ? "Pause" : "Play") { player.togglePlayPause() }
                .disabled(player.current == nil)
            Text("Press Space to play or pause")

            Divider()

            Button("Next") { player.next() }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(player.current == nil)
            Button("Previous") { player.previous() }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(player.current == nil)

            Divider()

            Button("Volume Up") { player.changeVolume(by: 0.1) }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Button("Volume Down") { player.changeVolume(by: -0.1) }
                .keyboardShortcut(.downArrow, modifiers: .command)

            Divider()

            Button(player.shuffle ? "Turn Shuffle Off" : "Turn Shuffle On") { player.shuffle.toggle() }
            Menu("Repeat") {
                Button("Off" + (player.repeatMode == .off ? " ✓" : "")) { player.repeatMode = .off }
                Button("All" + (player.repeatMode == .all ? " ✓" : "")) { player.repeatMode = .all }
                Button("One" + (player.repeatMode == .one ? " ✓" : "")) { player.repeatMode = .one }
            }
        }
    }
}

/// Space plays/pauses, unless you're typing in a text field or a sheet is open.
@MainActor
enum SpaceBarShortcut {
    private static var monitor: Any?

    static func install(for player: Player) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak player] event in
            let isSpace = event.keyCode == 49
                && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
            guard isSpace,
                  let window = NSApp.keyWindow,
                  window.sheetParent == nil,                  // not in a sheet
                  !(window.firstResponder is NSText),         // not typing
                  let player else { return event }
            player.togglePlayPause()
            return nil
        }
    }
}
