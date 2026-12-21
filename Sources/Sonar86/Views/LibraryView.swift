import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(PlaylistStore.self) private var playlists
    @State private var selection = Set<Track.ID>()
    @State private var search = ""
    @State private var showingImporter = false
    @State private var isDropTarget = false
    @State private var importMessage: String?
    @State private var renaming: Track?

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
                    Text("Add songs from your Mac, drag audio files here, or save them from YouTube.")
                } actions: {
                    Button("Add Songs…") { showingImporter = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                table
            }
        }
        .renameSongAlert($renaming)
        .navigationTitle("Songs")
        .navigationSubtitle("\(library.tracks.count) songs")
        .searchable(text: $search, prompt: "Search songs")
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.tint, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .background(.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    .overlay {
                        Label("Drop to add to your library", systemImage: "plus.circle.fill")
                            .font(.title3.bold())
                            .foregroundStyle(.tint)
                    }
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            add(urls)
            return true
        } isTargeted: { isDropTarget = $0 }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { add(urls) }
        }
        .alert("Some files weren't added", isPresented: Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(importMessage ?? "")
        }
        .toolbar {
            Button("Add Songs", systemImage: "plus") { showingImporter = true }
                .help("Add audio files to your library (they are moved into ~/Music/Sonar86)")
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
        .alternatingRowBackgrounds(.disabled)
        .themedList()
        .contextMenu(forSelectionType: Track.ID.self) { ids in
            if ids.count == 1, let track = track(ids.first) {
                Button("Play") { player.play(track, in: visibleTracks) }
            }
            if !ids.isEmpty {
                let chosen = visibleTracks.filter { ids.contains($0.id) }
                Button("Play Next") { player.playNext(chosen) }
                Button("Add to Queue") { player.addToQueue(chosen) }
                Divider()
                addToPlaylistMenu(ids)
            }
            if ids.count == 1, let track = track(ids.first) {
                Button("Rename…") { renaming = track }
                Button("Show in Finder") { library.reveal(track) }
                Divider()
                Button("Move to Trash", role: .destructive) {
                    if player.current?.id == track.id { player.stop() }
                    playlists.removeEverywhere(track.url.lastPathComponent)
                    Task { await library.moveToTrash(track) }
                }
            }
        } primaryAction: { ids in
            // Double-click / Return plays
            if let track = track(ids.first) { player.play(track, in: visibleTracks) }
        }
    }

    private func addToPlaylistMenu(_ ids: Set<Track.ID>) -> some View {
        Menu(ids.count == 1 ? "Add to Playlist" : "Add \(ids.count) Songs to Playlist") {
            if playlists.playlists.isEmpty {
                Text("No playlists yet")
            }
            ForEach(playlists.playlists) { playlist in
                Button(playlist.name) {
                    // Keep the order the songs appear in the table
                    let names = visibleTracks.filter { ids.contains($0.id) }.map(\.url.lastPathComponent)
                    playlists.add(names, to: playlist.id)
                }
            }
        }
    }

    private func add(_ urls: [URL]) {
        Task {
            let result = await library.importFiles(urls)
            if !result.skipped.isEmpty {
                let added = result.added == 1 ? "Added 1 song." : "Added \(result.added) songs."
                importMessage = added + "\n\nSkipped:\n" + result.skipped.joined(separator: "\n")
            }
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
                    .background(Theme.surface)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.15))
    }
}
