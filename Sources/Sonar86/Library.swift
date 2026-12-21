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
    private var tracksByFileName: [String: Track] = [:]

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
        tracksByFileName = Dictionary(loaded.map { ($0.url.lastPathComponent, $0) }, uniquingKeysWith: { first, _ in first })
        tracks = loaded.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    struct ImportResult {
        var added = 0
        var skipped: [String] = []
    }

    /// Moves audio files into the library folder. Non-audio files are skipped.
    func importFiles(_ urls: [URL]) async -> ImportResult {
        var result = ImportResult()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        for url in urls {
            let name = url.lastPathComponent
            guard Self.audioExtensions.contains(url.pathExtension.lowercased()) else {
                result.skipped.append("\(name) (not a supported audio file)")
                continue
            }
            if url.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL {
                continue
            }

            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            do {
                try FileManager.default.moveItem(at: url, to: availableDestination(for: url))
                result.added += 1
            } catch {
                result.skipped.append("\(name) (\(error.localizedDescription))")
            }
        }

        await reload()
        return result
    }

    /// "Song.mp3", or "Song 2.mp3", "Song 3.mp3"… if that name is taken.
    private func availableDestination(for url: URL) -> URL {
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var candidate = folder.appendingPathComponent(url.lastPathComponent)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base) \(number)").appendingPathExtension(ext)
            number += 1
        }
        return candidate
    }

    /// The playlist's songs in order, skipping any whose file is gone.
    func tracks(for playlist: Playlist) -> [Track] {
        playlist.songs.compactMap { tracksByFileName[$0] }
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
