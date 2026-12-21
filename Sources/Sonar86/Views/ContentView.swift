import SwiftUI

enum SidebarItem: Hashable {
    case playlists
    case songs
    case save
    case playlist(Playlist.ID)
}

enum PlaylistEditorMode: Identifiable {
    case new
    case edit(Playlist.ID)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let id): id.uuidString
        }
    }
}

struct ContentView: View {
    @Environment(Downloader.self) private var downloader
    @Environment(PlaylistStore.self) private var playlists
    @State private var selection: SidebarItem? = .songs
    @State private var editor: PlaylistEditorMode?
    @State private var pendingDelete: Playlist?

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                sidebar
            } detail: {
                detail
            }
            Divider()
            PlayerBar()
                .background(Theme.surface)
        }
        .background(Theme.background)
        .toolbarBackground(Theme.background, for: .windowToolbar)
        .sheet(item: $editor) { mode in
            PlaylistEditor(mode: mode) { newID in selection = .playlist(newID) }
        }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "")”?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { playlist in
            Button("Delete Playlist", role: .destructive) {
                if selection == .playlist(playlist.id) { selection = .playlists }
                playlists.delete(playlist.id)
            }
        } message: { _ in
            Text("The songs stay in your library.")
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Section("Library") {
                Label("Songs", systemImage: "music.note")
                    .tag(SidebarItem.songs)
                Label("Playlists", systemImage: "square.grid.2x2")
                    .tag(SidebarItem.playlists)
                Label("Save from YouTube", systemImage: "arrow.down.circle")
                    .badge(downloader.isBusy ? Text("…") : nil)
                    .tag(SidebarItem.save)
            }

            Section("Playlists") {
                ForEach(playlists.playlists) { playlist in
                    Label {
                        Text(playlist.name).lineLimit(1)
                    } icon: {
                        PlaylistCover(playlist: playlist, size: 20)
                    }
                    .tag(SidebarItem.playlist(playlist.id))
                    .contextMenu {
                        Button("Edit Details…") { editor = .edit(playlist.id) }
                        Button("Delete Playlist…", role: .destructive) { pendingDelete = playlist }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surface)
        .safeAreaInset(edge: .bottom) {
            Button {
                editor = .new
            } label: {
                Label("New Playlist", systemImage: "plus")
            }
            .buttonStyle(.borderless)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
    }

    private var detail: some View {
        detailPage
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
    }

    @ViewBuilder
    private var detailPage: some View {
        switch selection ?? .songs {
        case .playlists:
            playlistsGrid
        case .songs:
            LibraryView()
        case .save:
            SaveView()
        case .playlist(let id):
            if playlists.playlist(id) != nil {
                PlaylistView(
                    playlistID: id,
                    onBack: { selection = .playlists },
                    onEdit: { editor = .edit(id) },
                    onDelete: { pendingDelete = playlists.playlist(id) }
                )
                .id(id)
            } else {
                playlistsGrid
            }
        }
    }

    private var playlistsGrid: some View {
        PlaylistsGridView(
            onOpen: { selection = .playlist($0) },
            onNew: { editor = .new },
            onEdit: { editor = .edit($0) },
            onDelete: { pendingDelete = $0 }
        )
    }
}
