import SwiftUI

/// Adds the rename window to a view. Set the binding to a track to open it.
struct RenameSongModifier: ViewModifier {
    @Binding var track: Track?

    func body(content: Content) -> some View {
        content.sheet(item: $track) { song in
            RenameSongSheet(song: song)
        }
    }
}

extension View {
    func renameSongSheet(_ track: Binding<Track?>) -> some View {
        modifier(RenameSongModifier(track: track))
    }
}

struct RenameSongSheet: View {
    let song: Track

    @Environment(Library.self) private var library
    @Environment(PlaylistStore.self) private var playlists
    @Environment(Player.self) private var player
    @Environment(HistoryStore.self) private var history
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var isWorking = false
    @State private var errorMessage: String?

    init(song: Track) {
        self.song = song
        _title = State(initialValue: song.title)
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Rename Song")
                .font(.title2.bold())

            HStack(spacing: 12) {
                Artwork(track: song, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).lineLimit(1)
                    Text(song.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField("Song name", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .onSubmit(rename)
                    .disabled(isWorking)
                Text("The file in your music folder is renamed too.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if isWorking {
                    ProgressView().controlSize(.small)
                    Text("Renaming…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isWorking)
                Button("Rename", action: rename)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedTitle.isEmpty || isWorking)
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(Theme.background)
    }

    private func rename() {
        let newTitle = trimmedTitle
        guard !newTitle.isEmpty, !isWorking else { return }
        guard newTitle != song.title else {
            dismiss()
            return
        }

        isWorking = true
        errorMessage = nil

        Task {
            do {
                let newURL = try await library.rename(song, to: newTitle)
                playlists.renameEverywhere(song.url.lastPathComponent, to: newURL.lastPathComponent)
                history.renameEverywhere(song.url.lastPathComponent, to: newURL.lastPathComponent, title: newTitle)
                if let updated = library.tracks.first(where: { $0.url == newURL }) {
                    player.replace(song.id, with: updated)
                }
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isWorking = false
            }
        }
    }
}
