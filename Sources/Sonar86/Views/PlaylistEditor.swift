import SwiftUI
import UniformTypeIdentifiers

/// Sheet for creating a playlist or editing its name and cover picture.
struct PlaylistEditor: View {
    let mode: PlaylistEditorMode
    var onCreate: (Playlist.ID) -> Void

    @Environment(PlaylistStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var newCover: Data?
    @State private var removeCover = false
    @State private var showingImagePicker = false
    @State private var imageError = false

    private var editingID: Playlist.ID? {
        if case .edit(let id) = mode { id } else { nil }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var previewImage: NSImage? {
        if let newCover { return NSImage(data: newCover) }
        if !removeCover, let editingID { return store.covers[editingID] }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(editingID == nil ? "New Playlist" : "Edit Details")
                .font(.title2.bold())

            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 8) {
                    Button { showingImagePicker = true } label: { coverPreview }
                        .buttonStyle(.plain)
                        .help("Choose a cover picture")
                    HStack {
                        Button("Choose…") { showingImagePicker = true }
                        if previewImage != nil {
                            Button("Remove") {
                                newCover = nil
                                removeCover = true
                            }
                        }
                    }
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Name").font(.headline)
                    TextField("My Playlist", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .onSubmit(save)
                    if imageError {
                        Text("That image couldn't be opened.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(editingID == nil ? "Create" : "Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 460)
        .fileImporter(isPresented: $showingImagePicker, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            if let data = PlaylistStore.makeCover(from: url) {
                newCover = data
                removeCover = false
                imageError = false
            } else {
                imageError = true
            }
        }
        .onAppear {
            if let editingID, let playlist = store.playlist(editingID) {
                name = playlist.name
            }
        }
    }

    private var coverPreview: some View {
        ZStack {
            if let image = previewImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 30))
                    Text("Add picture")
                        .font(.caption)
                }
                .foregroundStyle(.white.opacity(0.9))
            }
        }
        .frame(width: 140, height: 140)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        if let editingID {
            let change: PlaylistStore.CoverChange =
                if let newCover { .set(newCover) } else if removeCover { .remove } else { .keep }
            store.update(editingID, name: trimmedName, cover: change)
        } else {
            onCreate(store.create(name: trimmedName, cover: newCover))
        }
        dismiss()
    }
}
