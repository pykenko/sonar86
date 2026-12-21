import SwiftUI

struct SaveView: View {
    @Environment(Library.self) private var library
    @Environment(Downloader.self) private var downloader
    @State private var links = ""
    @State private var skippedMessage: String?
    @State private var showingNotice = false
    @AppStorage("acceptedCopyrightNotice") private var acceptedNotice = false

    private var canAdd: Bool {
        !links.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.tint)
                Text("Save from YouTube")
                    .font(.title2.bold())
                Text("Paste one or more links. They download one after another.")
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

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TextField("https://www.youtube.com/watch?v=…", text: $links)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .onSubmit(add)
                    Button("Add to Queue", action: add)
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canAdd)
                }
                if let skippedMessage {
                    Label(skippedMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: 560)

            if !downloader.queue.isEmpty {
                queueList
                    .frame(maxWidth: 560)
            }
            Spacer(minLength: 0)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var queueList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Queue").font(.headline)
                if downloader.remainingCount > 0 {
                    Text("\(downloader.remainingCount) left")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if downloader.queue.contains(where: \.isFinished) {
                    Button("Clear Finished") { downloader.clearFinished() }
                        .buttonStyle(.link)
                }
            }
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(downloader.queue) { item in
                        QueueRow(item: item)
                    }
                }
            }
        }
    }

    private func add() {
        guard canAdd else { return }
        let notLinks = downloader.enqueue(links, into: library.folder)
        links = ""
        skippedMessage = notLinks.isEmpty
            ? nil
            : "Skipped \(notLinks.count == 1 ? "1 entry" : "\(notLinks.count) entries") that \(notLinks.count == 1 ? "isn't a link" : "aren't links"): \(notLinks.joined(separator: " "))"
    }
}

private struct QueueRow: View {
    let item: Downloader.QueueItem

    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Downloader.self) private var downloader

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                detail
            }

            Spacer(minLength: 8)
            actions
        }
        .padding(10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
    }

    private var name: String {
        if case .saved(let saved) = item.status {
            return saved.file.deletingPathExtension().lastPathComponent
        }
        return item.title ?? item.link
    }

    @ViewBuilder
    private var icon: some View {
        switch item.status {
        case .waiting:
            Image(systemName: "clock").foregroundStyle(.secondary)
        case .downloading, .processing:
            ProgressView().controlSize(.small)
        case .saved:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch item.status {
        case .waiting:
            Text("Waiting").font(.caption).foregroundStyle(.secondary)
        case .downloading(let progress):
            HStack(spacing: 8) {
                ProgressView(value: progress)
                Text("\(Int(progress * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 34, alignment: .trailing)
            }
        case .processing:
            Text("Converting & tagging…").font(.caption).foregroundStyle(.secondary)
        case .saved(let saved):
            HStack(spacing: 8) {
                LicenseBadge(item: saved).font(.caption)
                if !saved.isCreativeCommons {
                    Text("Only keep it if you have permission.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        case .failed(let message):
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
                .textSelection(.enabled)
                .lineLimit(3)
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch item.status {
        case .waiting:
            Button("Remove from Queue", systemImage: "xmark") { downloader.remove(item.id) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Remove from queue")
        case .saved(let saved):
            if let track = library.tracks.first(where: { $0.url == saved.file }) {
                Button("Play", systemImage: "play.fill") { player.play(track, in: library.tracks) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Play")
            }
        case .failed:
            Button("Retry") { downloader.retry(item.id) }
                .buttonStyle(.borderless)
        default:
            EmptyView()
        }
    }
}
