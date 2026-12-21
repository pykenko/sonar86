import SwiftUI

/// The playlists home page: a grid of cards with each playlist's cover and name.
struct PlaylistsGridView: View {
    var onOpen: (Playlist.ID) -> Void
    var onNew: () -> Void
    var onEdit: (Playlist.ID) -> Void
    var onDelete: (Playlist) -> Void

    @Environment(PlaylistStore.self) private var store

    private let columns = [GridItem(.adaptive(minimum: 170, maximum: 170), spacing: 24, alignment: .top)]

    var body: some View {
        Group {
            if store.playlists.isEmpty {
                ContentUnavailableView {
                    Label("No playlists yet", systemImage: "square.stack")
                } description: {
                    Text("Make a playlist, give it a name and a picture, and add songs from your library.")
                } actions: {
                    Button("Create Playlist", action: onNew)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 28) {
                        ForEach(store.playlists) { playlist in
                            PlaylistCard(
                                playlist: playlist,
                                onOpen: { onOpen(playlist.id) },
                                onEdit: { onEdit(playlist.id) },
                                onDelete: { onDelete(playlist) }
                            )
                        }
                        NewPlaylistCard(action: onNew)
                    }
                    .padding(28)
                }
            }
        }
        .navigationTitle("Playlists")
        .toolbar {
            Button("New Playlist", systemImage: "plus", action: onNew)
        }
    }
}

private struct PlaylistCard: View {
    let playlist: Playlist
    var onOpen: () -> Void
    var onEdit: () -> Void
    var onDelete: () -> Void

    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var isHovered = false

    private let size: CGFloat = 170

    var body: some View {
        let tracks = library.tracks(for: playlist)

        VStack(alignment: .leading, spacing: 8) {
            PlaylistCover(playlist: playlist, size: size)
                .shadow(color: .black.opacity(isHovered ? 0.35 : 0.2), radius: isHovered ? 10 : 5, y: 4)
                .overlay(alignment: .bottomTrailing) {
                    if isHovered && !tracks.isEmpty {
                        Button {
                            play(tracks, shuffled: false)
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(.tint))
                                .shadow(radius: 4, y: 2)
                        }
                        .buttonStyle(.plain)
                        .help("Play")
                        .padding(10)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                    }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(tracks.count == 1 ? "1 song" : "\(tracks.count) songs")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, alignment: .leading)
        .scaleEffect(isHovered ? 1.02 : 1)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovered = hovering }
        }
        .contextMenu {
            Button("Open", action: onOpen)
            Button("Play") { play(tracks, shuffled: false) }
                .disabled(tracks.isEmpty)
            Button("Shuffle") { play(tracks, shuffled: true) }
                .disabled(tracks.isEmpty)
            Divider()
            Button("Edit Details…", action: onEdit)
            Button("Delete Playlist…", role: .destructive, action: onDelete)
        }
    }

    private func play(_ tracks: [Track], shuffled: Bool) {
        let queue = shuffled ? tracks.shuffled() : tracks
        if let first = queue.first { player.play(first, in: queue) }
    }
}

private struct NewPlaylistCard: View {
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.secondary.opacity(isHovered ? 0.8 : 0.4), style: StrokeStyle(lineWidth: 2, dash: [7]))
                .frame(width: 170, height: 170)
                .overlay {
                    Image(systemName: "plus")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(.secondary)
                }
            Text("New Playlist")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .onHover { isHovered = $0 }
    }
}
