import SwiftUI

struct PlayerBar: View {
    @Environment(Player.self) private var player
    @State private var scrubPosition: Double?   // non-nil while the user drags the slider

    var body: some View {
        HStack(spacing: 14) {
            Artwork(data: player.current?.artwork, size: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(player.current?.title ?? "Not playing")
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(player.current?.artist ?? " ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 170, alignment: .leading)

            HStack(spacing: 16) {
                Button("Previous", systemImage: "backward.fill") { player.previous() }
                Button(player.isPlaying ? "Pause" : "Play",
                       systemImage: player.isPlaying ? "pause.fill" : "play.fill") { player.togglePlayPause() }
                    .font(.title2)
                Button("Next", systemImage: "forward.fill") { player.next() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .disabled(player.current == nil)

            HStack(spacing: 6) {
                Text(formatTime(scrubPosition ?? player.currentTime))
                Slider(
                    value: Binding(
                        get: { scrubPosition ?? player.currentTime },
                        set: { scrubPosition = $0 }
                    ),
                    in: 0...max(player.duration, 1)
                ) { editing in
                    if !editing, let target = scrubPosition {
                        player.seek(to: target)
                        scrubPosition = nil
                    }
                }
                Text(formatTime(player.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .disabled(player.current == nil)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
