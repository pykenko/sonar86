import SwiftUI

struct SaveView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Downloader.self) private var downloader
    @State private var link = ""
    @State private var showingNotice = false
    @AppStorage("acceptedCopyrightNotice") private var acceptedNotice = false

    private var canSave: Bool {
        !downloader.isBusy && !link.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Group {
            if acceptedNotice {
                form
            } else {
                ScrollView {
                    CopyrightNotice { acceptedNotice = true }
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                        .padding(32)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("Save from YouTube")
        .sheet(isPresented: $showingNotice) {
            VStack(spacing: 0) {
                CopyrightNotice()
                HStack {
                    Spacer()
                    Button("Done") { showingNotice = false }
                        .keyboardShortcut(.defaultAction)
                }
                .padding([.horizontal, .bottom], 24)
            }
            .background(Theme.background)
        }
    }

    private var form: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.tint)
                Text("Save from YouTube")
                    .font(.title2.bold())
                Text("Paste a link and the audio is saved to your library.")
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Image(systemName: "c.circle")
                    Text("Only save music you have the right to download.")
                    Button("Learn more") { showingNotice = true }
                        .buttonStyle(.link)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            VStack(spacing: 10) {
                HStack {
                    TextField("https://www.youtube.com/watch?v=…", text: $link)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .onSubmit(save)
                        .disabled(downloader.isBusy)
                    Button("Save", action: save)
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canSave)
                }
                status
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            }
            .frame(maxWidth: 520)

            if !downloader.recent.isEmpty {
                recent.frame(maxWidth: 520)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var status: some View {
        switch downloader.state {
        case .idle:
            Color.clear
        case .downloading(let progress):
            ProgressView(value: progress) {
                Text("Downloading… \(Int(progress * 100))%").font(.caption)
            }
        case .processing:
            ProgressView { Text("Converting & tagging…").font(.caption) }
                .progressViewStyle(.linear)
        case .finished(let title):
            VStack(alignment: .leading, spacing: 4) {
                Label("Saved “\(title)”", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                if let item = downloader.recent.first, !item.isCreativeCommons {
                    Text("This video isn't marked Creative Commons. Only keep it if you have permission from the creator.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .textSelection(.enabled)
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Saved this session")
                .font(.headline)
            ForEach(downloader.recent) { item in
                HStack {
                    Image(systemName: "music.note")
                        .foregroundStyle(.secondary)
                    Text(item.file.deletingPathExtension().lastPathComponent)
                        .lineLimit(1)
                    Spacer()
                    LicenseBadge(item: item)
                        .font(.caption)
                    if let track = library.tracks.first(where: { $0.url == item.file }) {
                        Button("Play", systemImage: "play.fill") {
                            player.play(track, in: library.tracks)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                .padding(8)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private func save() {
        guard canSave else { return }
        let target = link
        Task {
            if await downloader.download(target, into: library.folder) != nil {
                link = ""
                await library.reload()
            }
        }
    }
}
