import SwiftUI

struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var selection = Set<Track.ID>()
    @State private var search = ""

    private var visibleTracks: [Track] {
        guard !search.isEmpty else { return library.tracks }
        return library.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(search) || $0.artist.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        Group {
            if library.tracks.isEmpty && !library.isLoading {
                ContentUnavailableView {
                    Label("No music yet", systemImage: "music.note.list")
                } description: {
                    Text("Save songs from YouTube, or drop audio files into ~/Music/Sonar86.")
                } actions: {
                    Button("Open Music Folder") { library.openFolder() }
                }
            } else {
                table
            }
        }
        .navigationTitle("Library")
        .navigationSubtitle("\(library.tracks.count) songs")
        .searchable(text: $search, prompt: "Search songs")
        .toolbar {
            Button("Reload", systemImage: "arrow.clockwise") {
                Task { await library.reload() }
            }
            Button("Open Folder", systemImage: "folder") { library.openFolder() }
        }
    }

    private var table: some View {
        Table(visibleTracks, selection: $selection) {
            TableColumn("Title") { track in
                HStack(spacing: 8) {
                    Artwork(data: track.artwork, size: 24)
                    Text(track.title)
                        .fontWeight(player.current?.id == track.id ? .semibold : .regular)
                        .lineLimit(1)
                    if player.current?.id == track.id {
                        Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                            .foregroundStyle(.tint)
                            .font(.caption)
                    }
                }
            }
            TableColumn("Artist") { track in
                Text(track.artist).foregroundStyle(.secondary).lineLimit(1)
            }
            .width(min: 100, ideal: 160)
            TableColumn("Time") { track in
                Text(formatTime(track.duration)).monospacedDigit().foregroundStyle(.secondary)
            }
            .width(50)
        }
        .contextMenu(forSelectionType: Track.ID.self) { ids in
            if ids.count == 1, let track = track(ids.first) {
                Button("Play") { player.play(track, in: visibleTracks) }
                Button("Show in Finder") { library.reveal(track) }
                Divider()
                Button("Move to Trash", role: .destructive) {
                    if player.current?.id == track.id { player.stop() }
                    Task { await library.moveToTrash(track) }
                }
            }
        } primaryAction: { ids in
            // Double-click / Return plays
            if let track = track(ids.first) { player.play(track, in: visibleTracks) }
        }
    }

    private func track(_ id: Track.ID?) -> Track? {
        visibleTracks.first { $0.id == id }
    }
}

struct Artwork: View {
    let data: Data?
    let size: CGFloat

    var body: some View {
        Group {
            if let data, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.15))
    }
}
