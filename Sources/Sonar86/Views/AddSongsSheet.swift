import SwiftUI

/// Pick songs from the whole library to add to a playlist.
struct AddSongsSheet: View {
    let playlistID: Playlist.ID

    @Environment(PlaylistStore.self) private var store
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = Set<String>()
    @State private var search = ""

    private var visibleTracks: [Track] {
        guard !search.isEmpty else { return library.tracks }
        return library.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(search) || $0.artist.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        let playlist = store.playlist(playlistID)
        let alreadyAdded = Set(playlist?.songs ?? [])

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Add Songs to “\(playlist?.name ?? "Playlist")”")
                    .font(.title3.bold())
                TextField("Search songs", text: $search)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(16)

            Divider()

            if library.tracks.isEmpty {
                ContentUnavailableView(
                    "No songs in your library",
                    systemImage: "music.note",
                    description: Text("Add or save some songs first.")
                )
            } else {
                List(visibleTracks) { track in
                    let fileName = track.url.lastPathComponent
                    row(track, added: alreadyAdded.contains(fileName), picked: chosen.contains(fileName))
                        .contentShape(Rectangle())
                        .onTapGesture { toggle(fileName, alreadyAdded: alreadyAdded) }
                }
                .themedList()
            }

            Divider()

            HStack {
                Text(chosen.isEmpty ? "Click songs to select them" : "\(chosen.count) selected")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(chosen.isEmpty ? "Add" : "Add \(chosen.count)") {
                    // Keep the library's order
                    let names = library.tracks.map(\.url.lastPathComponent).filter(chosen.contains)
                    store.add(names, to: playlistID)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
            }
            .padding(16)
        }
        .frame(width: 500, height: 540)
        .background(Theme.background)
    }

    private func row(_ track: Track, added: Bool, picked: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: added || picked ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(picked ? Color.accentColor : Color.secondary)
            Artwork(data: track.artwork, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).lineLimit(1)
                Text(track.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if added {
                Text("Added")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(formatTime(track.duration))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .opacity(added ? 0.5 : 1)
        .padding(.vertical, 2)
    }

    private func toggle(_ fileName: String, alreadyAdded: Set<String>) {
        guard !alreadyAdded.contains(fileName) else { return }
        if chosen.contains(fileName) {
            chosen.remove(fileName)
        } else {
            chosen.insert(fileName)
        }
    }
}
