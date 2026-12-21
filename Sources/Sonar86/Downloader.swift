import Foundation
import Observation

/// Downloads audio from YouTube (or any yt-dlp supported) links into the library folder,
/// one at a time, from a queue.
@MainActor
@Observable
final class Downloader {
    struct SavedItem: Hashable {
        let file: URL
        /// The license YouTube lists for the video, e.g. "Creative Commons Attribution license (reuse allowed)".
        let license: String?

        var isCreativeCommons: Bool {
            license?.localizedCaseInsensitiveContains("creative commons") ?? false
        }
    }

    struct QueueItem: Identifiable, Equatable {
        enum Status: Equatable {
            case waiting
            case downloading(progress: Double)   // 0...1
            case processing                      // ffmpeg extracting / tagging
            case saved(SavedItem)
            case failed(message: String)
        }

        let id = UUID()
        let link: String
        let folder: URL
        /// The video's title, once yt-dlp has looked it up.
        var title: String?
        var status: Status = .waiting

        var isFinished: Bool {
            switch status {
            case .saved, .failed: true
            default: false
            }
        }
    }

    /// Everything added this session, in the order it was added.
    private(set) var queue: [QueueItem] = []

    /// Called after each song is saved (the app reloads the library).
    @ObservationIgnored var onSaved: (() async -> Void)?

    /// Songs still waiting or downloading.
    var remainingCount: Int {
        queue.filter { !$0.isFinished }.count
    }

    var isBusy: Bool { remainingCount > 0 }

    @ObservationIgnored private var isWorking = false
    @ObservationIgnored private var currentID: QueueItem.ID?
    @ObservationIgnored private var finalPath: String?
    @ObservationIgnored private var lastError = ""
    @ObservationIgnored private var license: String?

    private static let licensePrefix = "SONAR86_LICENSE:"
    private static let titlePrefix = "SONAR86_TITLE:"

    /// Homebrew (Apple Silicon + Intel) and pipx locations. GUI apps don't get your shell PATH.
    static let searchDirectories = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin"]

    static func locate(_ tool: String) -> URL? {
        searchDirectories
            .map { URL(fileURLWithPath: $0).appendingPathComponent(tool) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    // MARK: - Queue

    /// Adds every link found in `text` (separated by spaces or new lines) to the queue.
    /// Returns the words that weren't links, so the user can be told.
    @discardableResult
    func enqueue(_ text: String, into folder: URL) -> [String] {
        var notLinks: [String] = []
        for word in text.split(whereSeparator: \.isWhitespace).map(String.init) {
            guard let url = URL(string: word), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
                notLinks.append(word)
                continue
            }
            // Skip a link that's already waiting or downloading
            if queue.contains(where: { $0.link == word && !$0.isFinished }) { continue }
            queue.append(QueueItem(link: word, folder: folder))
        }
        startIfNeeded()
        return notLinks
    }

    /// Removes a song that hasn't started downloading yet.
    func remove(_ id: QueueItem.ID) {
        queue.removeAll { $0.id == id && $0.status == .waiting }
    }

    func retry(_ id: QueueItem.ID) {
        guard let i = index(of: id), case .failed = queue[i].status else { return }
        queue[i].status = .waiting
        startIfNeeded()
    }

    func clearFinished() {
        queue.removeAll { $0.isFinished }
    }

    private func startIfNeeded() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            while let next = queue.first(where: { $0.status == .waiting }) {
                await download(next)
            }
            isWorking = false
        }
    }

    private func index(of id: QueueItem.ID) -> Int? {
        queue.firstIndex { $0.id == id }
    }

    private func setStatus(_ status: QueueItem.Status, for id: QueueItem.ID) {
        if let i = index(of: id) { queue[i].status = status }
    }

    // MARK: - Downloading one song

    private func download(_ item: QueueItem) async {
        guard let ytdlp = Self.locate("yt-dlp") else {
            setStatus(.failed(message: "yt-dlp not found. Install it with: brew install yt-dlp ffmpeg"), for: item.id)
            return
        }
        guard Self.locate("ffmpeg") != nil else {
            setStatus(.failed(message: "ffmpeg not found. Install it with: brew install ffmpeg"), for: item.id)
            return
        }

        try? FileManager.default.createDirectory(at: item.folder, withIntermediateDirectories: true)
        setStatus(.downloading(progress: 0), for: item.id)

        let arguments = [
            "-f", "bestaudio[ext=m4a]/bestaudio",   // prefer m4a so no re-encode is needed
            "-x", "--audio-format", "m4a",          // AVFoundation can't play opus/webm
            "--embed-metadata", "--embed-thumbnail",
            "--no-playlist",
            "--newline", "--progress",              // one progress line per update, even in quiet mode
            "--print", "before_dl:\(Self.titlePrefix)%(title)s",                 // shown in the queue
            "--print", "before_dl:\(Self.licensePrefix)%(license|)s",            // the video's license, if listed
            "--print", "after_move:filepath",       // print the final path when done
            "-o", item.folder.path + "/%(title)s.%(ext)s",
            "--", item.link,                        // "--" so a link can never be read as an option
        ]

        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = (Self.searchDirectories + ["/usr/bin", "/bin"]).joined(separator: ":")

        currentID = item.id
        finalPath = nil
        license = nil
        lastError = "yt-dlp failed."
        defer { currentID = nil }

        do {
            let status = try await Self.run(ytdlp, arguments: arguments, environment: environment) { line in
                self.handle(line)
            }
            guard status == 0, let finalPath else {
                setStatus(.failed(message: lastError), for: item.id)
                return
            }
            let file = URL(fileURLWithPath: finalPath)
            setStatus(.saved(SavedItem(file: file, license: license)), for: item.id)
            await onSaved?()
        } catch {
            setStatus(.failed(message: error.localizedDescription), for: item.id)
        }
    }

    // MARK: - Helpers

    private func handle(_ line: String) {
        guard let id = currentID, let i = index(of: id) else { return }
        if line.hasPrefix("[download]"), let pct = Self.percent(in: line) {
            queue[i].status = pct >= 100 ? .processing : .downloading(progress: pct / 100)
        } else if line.hasPrefix(Self.titlePrefix) {
            let value = line.dropFirst(Self.titlePrefix.count).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { queue[i].title = value }
        } else if line.hasPrefix(Self.licensePrefix) {
            let value = line.dropFirst(Self.licensePrefix.count).trimmingCharacters(in: .whitespaces)
            license = value.isEmpty ? nil : value
        } else if line.hasPrefix("ERROR:") {
            lastError = String(line.dropFirst("ERROR:".count)).trimmingCharacters(in: .whitespaces)
        } else if line.hasPrefix("/") {
            finalPath = line
        }
    }

    private static func percent(in line: String) -> Double? {
        guard let range = line.range(of: #"\d+(\.\d+)?(?=%)"#, options: .regularExpression) else { return nil }
        return Double(line[range])
    }

    /// Runs a process, streaming stdout+stderr line by line. Returns the exit status.
    nonisolated static func run(
        _ executable: URL,
        arguments: [String],
        environment: [String: String],
        timeout: Duration? = nil,
        onLine: @escaping @MainActor @Sendable (String) -> Void
    ) async throws -> Int32 {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment

        let pipe = Pipe()
        process.standardInput = FileHandle.nullDevice   // never share the app's input (ffmpeg would wait on it)
        process.standardOutput = pipe
        process.standardError = pipe

        let exit = AsyncStream<Int32> { continuation in
            process.terminationHandler = { p in
                continuation.yield(p.terminationStatus)
                continuation.finish()
            }
        }

        try process.run()

        // Stop the process if it runs longer than `timeout`
        let watchdog = timeout.map { limit in
            Task {
                try? await Task.sleep(for: limit)
                if !Task.isCancelled, process.isRunning { process.terminate() }
            }
        }
        defer { watchdog?.cancel() }

        for try await line in pipe.fileHandleForReading.bytes.lines {
            await onLine(line)   // hop to the main actor, in order
        }
        for await status in exit {
            return status
        }
        return process.terminationStatus
    }
}
