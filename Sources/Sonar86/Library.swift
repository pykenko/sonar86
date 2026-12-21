import AppKit
import Observation

@MainActor
@Observable
final class Library {
    static let audioExtensions: Set<String> = ["m4a", "mp3", "aac", "wav", "aif", "aiff", "flac", "caf"]

    /// ~/Music/Sonar86 — downloads go here, and every audio file in it shows up in the library.
    let folder: URL = FileManager.default
        .urls(for: .musicDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Sonar86", isDirectory: true)

    private(set) var tracks: [Track] = []
    private(set) var isLoading = false

    func reload() async {
        isLoading = true
        defer { isLoading = false }

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []

        var loaded: [Track] = []
        for url in urls where Self.audioExtensions.contains(url.pathExtension.lowercased()) {
            loaded.append(await Track.load(from: url))
        }
        tracks = loaded.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func openFolder() {
        NSWorkspace.shared.open(folder)
    }

    func reveal(_ track: Track) {
        NSWorkspace.shared.activateFileViewerSelecting([track.url])
    }

    func moveToTrash(_ track: Track) async {
        try? FileManager.default.trashItem(at: track.url, resultingItemURL: nil)
        await reload()
    }
}
