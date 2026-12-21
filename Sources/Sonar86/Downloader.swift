import Foundation
import Observation

/// Downloads audio from a YouTube (or any yt-dlp supported) link into the library folder.
@MainActor
@Observable
final class Downloader {
    enum State: Equatable {
        case idle
        case downloading(progress: Double)   // 0...1
        case processing                      // ffmpeg extracting / tagging
        case finished(title: String)
        case failed(message: String)
    }

    private(set) var state: State = .idle
    struct SavedItem: Identifiable, Hashable {
        let file: URL
        /// The license YouTube lists for the video, e.g. "Creative Commons Attribution license (reuse allowed)".
        let license: String?
        var id: URL { file }

        var isCreativeCommons: Bool {
            license?.localizedCaseInsensitiveContains("creative commons") ?? false
        }
    }

    /// Files saved since the app launched, newest first.
    private(set) var recent: [SavedItem] = []

    @ObservationIgnored private var finalPath: String?
    @ObservationIgnored private var lastError = ""
    @ObservationIgnored private var license: String?

    private static let licensePrefix = "SONAR86_LICENSE:"

    var isBusy: Bool {
        switch state {
        case .downloading, .processing: true
        default: false
        }
    }

    /// Homebrew (Apple Silicon + Intel) and pipx locations. GUI apps don't get your shell PATH.
    static let searchDirectories = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin"]

    static func locate(_ tool: String) -> URL? {
        searchDirectories
            .map { URL(fileURLWithPath: $0).appendingPathComponent(tool) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// Returns the downloaded file's URL on success.
    @discardableResult
    func download(_ link: String, into folder: URL) async -> URL? {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            state = .failed(message: "That doesn't look like a link.")
            return nil
        }
        guard let ytdlp = Self.locate("yt-dlp") else {
            state = .failed(message: "yt-dlp not found. Install it with: brew install yt-dlp ffmpeg")
            return nil
        }
        guard Self.locate("ffmpeg") != nil else {
            state = .failed(message: "ffmpeg not found. Install it with: brew install ffmpeg")
            return nil
        }

        state = .downloading(progress: 0)

        let arguments = [
            "-f", "bestaudio[ext=m4a]/bestaudio",   // prefer m4a so no re-encode is needed
            "-x", "--audio-format", "m4a",          // AVFoundation can't play opus/webm
            "--embed-metadata", "--embed-thumbnail",
            "--no-playlist",
            "--newline", "--progress",              // one progress line per update, even in quiet mode
            "--print", "before_dl:\(Self.licensePrefix)%(license|)s",  // the video's license, if listed
            "--print", "after_move:filepath",       // print the final path when done
            "-o", folder.path + "/%(title)s.%(ext)s",
            "--", link,                             // "--" so a link can never be read as an option
        ]

        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = (Self.searchDirectories + ["/usr/bin", "/bin"]).joined(separator: ":")

        finalPath = nil
        license = nil
        lastError = "yt-dlp failed."

        do {
            let status = try await Self.run(ytdlp, arguments: arguments, environment: environment) { line in
                self.handle(line)
            }

            guard status == 0, let finalPath else {
                state = .failed(message: lastError)
                return nil
            }
            let file = URL(fileURLWithPath: finalPath)
            state = .finished(title: file.deletingPathExtension().lastPathComponent)
            recent.removeAll { $0.file == file }
            recent.insert(SavedItem(file: file, license: license), at: 0)
            return file
        } catch {
            state = .failed(message: error.localizedDescription)
            return nil
        }
    }

    // MARK: - Helpers

    private func handle(_ line: String) {
        if line.hasPrefix("[download]"), let pct = Self.percent(in: line) {
            state = pct >= 100 ? .processing : .downloading(progress: pct / 100)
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
