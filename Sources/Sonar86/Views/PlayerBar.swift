import SwiftUI

struct PlayerBar: View {
    var onOpenNowPlaying: () -> Void

    @Environment(Player.self) private var player
    @State private var showingUpNext = false

    var body: some View {
        HStack(spacing: 14) {
            // Cover + title open the Now Playing view
            Button(action: onOpenNowPlaying) {
                HStack(spacing: 14) {
                    Artwork(track: player.current, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.current?.title ?? "Not playing")
                            .fontWeight(.medium)
                            .lineLimit(1)
                        Text(player.current?.artist ?? " ")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(width: 150, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(player.current == nil)
            .help("Show Now Playing")

            TransportControls(large: false)

            SeekBar()

            VolumeControl()

            Button("Up Next", systemImage: "list.bullet") { showingUpNext.toggle() }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(showingUpNext ? Theme.accent : Color.secondary)
                .help("Up Next")
                .popover(isPresented: $showingUpNext, arrowEdge: .top) {
                    UpNextView()
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// Shuffle, previous, play/pause, next, repeat. Used by the player bar and Now Playing.
struct TransportControls: View {
    let large: Bool

    @Environment(Player.self) private var player

    var body: some View {
        @Bindable var player = player
        HStack(spacing: large ? 28 : 14) {
            Toggle(isOn: $player.shuffle) {
                Image(systemName: "shuffle")
            }
            .toggleStyle(.button)
            .foregroundStyle(player.shuffle ? Theme.accent : Color.secondary)
            .help(player.shuffle ? "Shuffle is on" : "Shuffle is off")

            Group {
                Button("Previous", systemImage: "backward.fill") { player.previous() }
                    .font(large ? .title : .body)
                Button(player.isPlaying ? "Pause" : "Play",
                       systemImage: player.isPlaying ? "pause.fill" : "play.fill") { player.togglePlayPause() }
                    .font(large ? .system(size: 44) : .title2)
                    .contentTransition(.symbolEffect(.replace))
                Button("Next", systemImage: "forward.fill") { player.next() }
                    .font(large ? .title : .body)
            }
            .disabled(player.current == nil)

            Button("Repeat", systemImage: player.repeatMode == .one ? "repeat.1" : "repeat") {
                player.repeatMode = player.repeatMode.next
            }
            .foregroundStyle(player.repeatMode == .off ? Color.secondary : Theme.accent)
            .help(repeatHelp)
        }
        .font(large ? .title3 : .body)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private var repeatHelp: String {
        switch player.repeatMode {
        case .off: "Repeat is off"
        case .all: "Repeating all"
        case .one: "Repeating this song"
        }
    }
}

/// Elapsed time, seek slider, total time.
struct SeekBar: View {
    @Environment(Player.self) private var player
    @State private var scrubPosition: Double?   // non-nil while the user drags the slider

    var body: some View {
        HStack(spacing: 6) {
            // Fixed widths, so the changing digits never resize (and re-lay out) the player bar
            Text(formatTime(scrubPosition ?? player.currentTime))
                .frame(width: 40, alignment: .trailing)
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
                .frame(width: 40, alignment: .leading)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .disabled(player.current == nil)
    }
}

struct VolumeControl: View {
    @Environment(Player.self) private var player

    private var icon: String {
        switch player.volume {
        case 0: "speaker.slash.fill"
        case ..<0.34: "speaker.wave.1.fill"
        case ..<0.67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }

    var body: some View {
        @Bindable var player = player
        HStack(spacing: 6) {
            Button(player.volume == 0 ? "Unmute" : "Mute", systemImage: icon) {
                player.toggleMute()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(width: 20)
            .help(player.volume == 0 ? "Unmute" : "Mute")

            Slider(value: $player.volume, in: 0...1)
                .frame(width: 90)
                .help("Volume \(Int(player.volume * 100))%")
        }
        .foregroundStyle(.secondary)
    }
}

/// What's playing now and what plays after it.
struct UpNextView: View {
    @Environment(Player.self) private var player

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Up Next")
                .font(.title3.bold())
                .padding(14)

            Divider()

            if player.current == nil {
                ContentUnavailableView(
                    "Nothing playing",
                    systemImage: "music.note",
                    description: Text("Play a song, or right-click songs and choose Add to Queue.")
                )
            } else {
                List {
                    if let current = player.current {
                        Section("Now Playing") {
                            row(current, highlighted: true)
                        }
                    }
                    if !player.upNext.isEmpty {
                        Section {
                            ForEach(Array(player.upNext.enumerated()), id: \.offset) { offset, track in
                                row(track)
                                    .contextMenu {
                                        Button("Remove from Queue") { player.removeFromUpNext(at: offset) }
                                    }
                            }
                        } header: {
                            HStack {
                                Text("Queue")
                                Spacer()
                                Button("Clear") { player.clearUpNext() }
                                    .buttonStyle(.link)
                            }
                        }
                    }
                    let rest = player.index.map { Array(player.queue.dropFirst($0 + 1)) } ?? []
                    if !rest.isEmpty {
                        Section(player.shuffle ? "Next (shuffled)" : "Next") {
                            ForEach(Array(rest.enumerated()), id: \.offset) { _, track in
                                row(track)
                            }
                        }
                    }
                    if player.upcoming.isEmpty {
                        Text(player.repeatMode == .off ? "Nothing after this song." : "Starts over after this song.")
                            .foregroundStyle(.secondary)
                    }
                }
                .themedList()
            }
        }
        .frame(width: 340, height: 420)
        .background(Theme.background)
    }

    private func row(_ track: Track, highlighted: Bool = false) -> some View {
        HStack(spacing: 10) {
            Artwork(track: track, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .fontWeight(highlighted ? .semibold : .regular)
                    .foregroundStyle(highlighted ? Theme.accent : Theme.cream)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(formatTime(track.duration))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
