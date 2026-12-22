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
    /// Songs already read, with the file's modification date. Unchanged files aren't read again.
    @ObservationIgnored private var loadedFiles: [URL: (modified: Date, track: Track)] = [:]

    func reload() async {
        isLoading = true
        defer { isLoading = false }

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let urls = ((try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []).filter { Self.audioExtensions.contains($0.pathExtension.lowercased()) }

        // Reuse songs whose file hasn't changed; read the rest
        var loaded: [Track] = []
        var toRead: [(url: URL, modified: Date)] = []
        for url in urls {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if let known = loadedFiles[url], known.modified == modified {
                loaded.append(known.track)
            } else {
                toRead.append((url, modified))
            }
        }

        for (url, modified, track) in await Self.read(toRead) {
            loadedFiles[url] = (modified, track)
            loaded.append(track)
        }
        let present = Set(urls)
        loadedFiles = loadedFiles.filter { present.contains($0.key) }

        ArtworkCache.shared.prepareThumbnails(for: loaded)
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
        availableURL(name: url.deletingPathExtension().lastPathComponent, ext: url.pathExtension)
    }

    private func availableURL(name: String, ext: String) -> URL {
        var candidate = folder.appendingPathComponent(name).appendingPathExtension(ext)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(name) \(number)").appendingPathExtension(ext)
            number += 1
        }
        return candidate
    }

    struct RenameError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Writes the new title into the file's metadata (with ffmpeg, no re-encoding)
    /// and renames the file to match. Returns the song's new file URL.
    func rename(_ track: Track, to newTitle: String) async throws -> URL {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw RenameError(message: "The name can't be empty.") }
        guard let ffmpeg = Downloader.locate("ffmpeg") else {
            throw RenameError(message: "Renaming needs ffmpeg. Install it with: brew install ffmpeg")
        }

        let ext = track.url.pathExtension
        // Hidden temp file, so a library reload never picks it up
        let temp = folder.appendingPathComponent(".rename-\(UUID().uuidString)").appendingPathExtension(ext)
        defer { try? FileManager.default.removeItem(at: temp) }

        let output = OutputCollector()
        let status = try await Downloader.run(
            ffmpeg,
            arguments: [
                "-nostdin", "-y", "-loglevel", "error",
                "-i", track.url.path,
                "-map", "0", "-c", "copy",        // keep every stream (audio + cover art), no re-encode
                "-map_metadata", "0",             // keep artist, album, etc.
                "-metadata", "title=\(title)",
                temp.path,
            ],
            environment: ProcessInfo.processInfo.environment,
            timeout: .seconds(30)
        ) { output.lines.append($0) }

        if status == SIGTERM {
            throw RenameError(message: "Renaming took too long and was stopped. Please try again.")
        }
        guard status == 0 else {
            throw RenameError(message: output.lines.last ?? "ffmpeg couldn't update the file.")
        }

        // Swap in the updated file, then give it the new file name
        _ = try FileManager.default.replaceItemAt(track.url, withItemAt: temp)

        let safeName = Self.fileName(from: title)
        var destination = track.url
        if safeName.lowercased() != track.url.deletingPathExtension().lastPathComponent.lowercased() {
            destination = availableURL(name: safeName, ext: ext)
            try FileManager.default.moveItem(at: track.url, to: destination)
        } else if safeName != track.url.deletingPathExtension().lastPathComponent {
            // Only the capitalisation changed: go through a temp name (the disk ignores case)
            destination = folder.appendingPathComponent(safeName).appendingPathExtension(ext)
            let step = folder.appendingPathComponent(".rename-\(UUID().uuidString)").appendingPathExtension(ext)
            try FileManager.default.moveItem(at: track.url, to: step)
            try FileManager.default.moveItem(at: step, to: destination)
        }

        await reload()
        return destination
    }

    /// Makes a title safe to use as a file name.
    private static func fileName(from title: String) -> String {
        var name = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.isEmpty { name = "Untitled" }
        return String(name.prefix(200))
    }

    func track(named fileName: String) -> Track? {
        tracksByFileName[fileName]
    }

    /// Reads song details, 8 files at a time.
    private static func read(_ files: [(url: URL, modified: Date)]) async -> [(URL, Date, Track)] {
        await withTaskGroup(of: (URL, Date, Track).self) { group in
            var pending = files[...]
            var results: [(URL, Date, Track)] = []

            func startNext() {
                guard let file = pending.popFirst() else { return }
                group.addTask { (file.url, file.modified, await Track.load(from: file.url)) }
            }

            for _ in 0..<8 { startNext() }
            while let result = await group.next() {
                results.append(result)
                startNext()
            }
            return results
        }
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

@MainActor
private final class OutputCollector {
    var lines: [String] = []
}
