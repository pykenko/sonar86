import SwiftUI

struct PlaylistView: View {
    let playlistID: Playlist.ID
    var onBack: () -> Void
    var onEdit: () -> Void
    var onDelete: () -> Void

    @Environment(PlaylistStore.self) private var store
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var selection = Set<Track.ID>()
    @State private var showingAddSongs = false
    @State private var renaming: Track?

    var body: some View {
        if let playlist = store.playlist(playlistID) {
            let tracks = library.tracks(for: playlist)
            VStack(spacing: 0) {
                header(playlist, tracks: tracks)
                    .padding(24)
                Divider()
                if tracks.isEmpty {
                    ContentUnavailableView {
                        Label("This playlist is empty", systemImage: "music.note.list")
                    } description: {
                        Text("Pick songs from your library to add them here.")
                    } actions: {
                        Button("Add Songs…") { showingAddSongs = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    songList(tracks)
                }
            }
            .renameSongAlert($renaming)
            .navigationTitle(playlist.name)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button("Playlists", systemImage: "chevron.left", action: onBack)
                        .help("Back to all playlists")
                }
            }
            .sheet(isPresented: $showingAddSongs) {
                AddSongsSheet(playlistID: playlistID)
            }
        }
    }

    private func header(_ playlist: Playlist, tracks: [Track]) -> some View {
        HStack(alignment: .bottom, spacing: 20) {
            PlaylistCover(playlist: playlist, size: 150)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)

            VStack(alignment: .leading, spacing: 6) {
                Text("PLAYLIST")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Text(playlist.name)
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(2)
                Text(summary(tracks))
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Button { play(tracks, shuffled: false) } label: {
                        Label("Play", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(tracks.isEmpty)

                    Button { play(tracks, shuffled: true) } label: {
                        Label("Shuffle", systemImage: "shuffle")
                    }
                    .disabled(tracks.isEmpty)

                    Button { showingAddSongs = true } label: {
                        Label("Add Songs", systemImage: "plus")
                    }

                    Menu {
                        Button("Edit Details…", action: onEdit)
                        Button("Delete Playlist…", role: .destructive, action: onDelete)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
                .controlSize(.large)
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
    }

    private func songList(_ tracks: [Track]) -> some View {
        List(selection: $selection) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { number, track in
                let isCurrent = player.current?.id == track.id
                HStack(spacing: 10) {
                    Text("\(number + 1)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 26, alignment: .trailing)
                    Artwork(data: track.artwork, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .fontWeight(isCurrent ? .semibold : .regular)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if isCurrent {
                        Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                            .foregroundStyle(.tint)
                    }
                    Text(formatTime(track.duration))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .tag(track.id)
            }
            .onMove { source, destination in
                store.move(
                    in: playlistID,
                    visible: tracks.map(\.url.lastPathComponent),
                    from: source,
                    to: destination
                )
            }
        }
        .contextMenu(forSelectionType: Track.ID.self) { ids in
            if !ids.isEmpty {
                let chosen = tracks.filter { ids.contains($0.id) }
                if chosen.count == 1 {
                    Button("Play") { player.play(chosen[0], in: tracks) }
                }
                Button("Play Next") { player.playNext(chosen) }
                Button("Add to Queue") { player.addToQueue(chosen) }
                Divider()
            }
            if ids.count == 1, let track = tracks.first(where: { $0.id == ids.first }) {
                Button("Rename…") { renaming = track }
                Button("Show in Finder") { library.reveal(track) }
                Divider()
            }
            if !ids.isEmpty {
                Button(ids.count == 1 ? "Remove from Playlist" : "Remove \(ids.count) Songs from Playlist") {
                    remove(ids)
                }
            }
        } primaryAction: { ids in
            if let track = tracks.first(where: { $0.id == ids.first }) {
                player.play(track, in: tracks)
            }
        }
        .themedList()
        .onDeleteCommand { remove(selection) }
    }

    private func remove(_ ids: Set<Track.ID>) {
        store.remove(Set(ids.map(\.lastPathComponent)), from: playlistID)
        selection.subtract(ids)
    }

    private func play(_ tracks: [Track], shuffled: Bool) {
        let queue = shuffled ? tracks.shuffled() : tracks
        if let first = queue.first { player.play(first, in: queue) }
    }

    private func summary(_ tracks: [Track]) -> String {
        let count = tracks.count == 1 ? "1 song" : "\(tracks.count) songs"
        let minutes = Int(tracks.reduce(0) { $0 + $1.duration } / 60)
        guard minutes > 0 else { return count }
        let length = minutes >= 60 ? "\(minutes / 60) hr \(minutes % 60) min" : "\(minutes) min"
        return "\(count), \(length)"
    }
}

/// The custom cover if there is one, otherwise a 2×2 mosaic of the songs' art (like Spotify).
struct PlaylistCover: View {
    let playlist: Playlist
    let size: CGFloat

    @Environment(PlaylistStore.self) private var store
    @Environment(Library.self) private var library

    var body: some View {
        Group {
            if let image = store.covers[playlist.id] {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                generated
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(3, size * 0.06)))
    }

    @ViewBuilder
    private var generated: some View {
        let art = Array(library.tracks(for: playlist).compactMap(\.artwork).prefix(4))
        if art.count == 4 {
            VStack(spacing: 0) {
                HStack(spacing: 0) { tile(art[0]); tile(art[1]) }
                HStack(spacing: 0) { tile(art[2]); tile(art[3]) }
            }
        } else if let first = art.first {
            tile(first, side: size)
        } else {
            ZStack {
                Theme.coverGradient
                Image(systemName: "music.note.list")
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(Theme.cream.opacity(0.9))
            }
        }
    }

    private func tile(_ data: Data, side: CGFloat? = nil) -> some View {
        let side = side ?? size / 2
        return Group {
            if let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.gray
            }
        }
        .frame(width: side, height: side)
        .clipped()
    }
}
