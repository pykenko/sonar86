import AppKit
import Observation

/// Runs the optional Discord Rich Presence extension (Extensions/DiscordPresence)
/// while it's turned on in Settings.
@MainActor
@Observable
final class DiscordPresenceExtension {
    enum Status: Equatable {
        case off
        case starting
        case connected
        case waitingForDiscord
        case failed(String)
    }

    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Keys.enabled)
            restart()
        }
    }

    /// Sonar86's own Discord application (the "Sonar86" in "Listening to Sonar86").
    /// Discord Application IDs are public and never change, so nobody has to create their own.
    static let defaultApplicationID = "1584832057685577851"

    /// Starts out as Sonar86's ID; can be changed to someone's own Discord application.
    /// Saved as you type; applied with `restart()`.
    var applicationID: String {
        didSet { UserDefaults.standard.set(applicationID, forKey: Keys.applicationID) }
    }

    private(set) var status = Status.off

    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var quitObserver: NSObjectProtocol?

    private enum Keys {
        static let enabled = "discordPresenceEnabled"
        static let applicationID = "discordApplicationID"
    }

    init() {
        isEnabled = UserDefaults.standard.bool(forKey: Keys.enabled)
        let saved = UserDefaults.standard.string(forKey: Keys.applicationID) ?? ""
        applicationID = saved.isEmpty ? Self.defaultApplicationID : saved
        quitObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    /// Starts the extension if it's on (or stops it if it's off).
    func restart() {
        stop()
        guard isEnabled else { return }

        // An empty field means Sonar86's own ID
        if applicationID.trimmingCharacters(in: .whitespaces).isEmpty {
            applicationID = Self.defaultApplicationID
        }
        let id = applicationID.trimmingCharacters(in: .whitespaces)
        guard id.allSatisfy(\.isNumber) else {
            status = .failed("The Application ID is a long number. Clear the field to use Sonar86's.")
            return
        }
        // Next to the app's own executable: inside Sonar86.app, or in .build/ with `swift run`
        guard let executable = Bundle.main.executableURL?
                .deletingLastPathComponent()
                .appendingPathComponent("Sonar86Discord"),
              FileManager.default.isExecutableFile(atPath: executable.path) else {
            status = .failed("The Discord extension wasn't found. Rebuild the app with ./scripts/build-app.sh.")
            return
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = [id]
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        // The extension prints "status: connected", "status: waiting" or "error: …"
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let lines = String(decoding: handle.availableData, as: UTF8.self).split(separator: "\n").map(String.init)
            guard !lines.isEmpty else { return }
            Task { @MainActor in lines.forEach { self?.handle($0) } }
        }
        process.terminationHandler = { [weak self] ended in
            Task { @MainActor in
                guard let self, self.process === ended else { return }
                self.process = nil
                if case .failed = self.status { return }
                self.status = .failed("The extension stopped unexpectedly.")
            }
        }

        do {
            try process.run()
            self.process = process
            status = .starting
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func stop() {
        if let process {
            self.process = nil
            (process.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
            process.terminate()
        }
        status = .off
    }

    private func handle(_ line: String) {
        if line.hasPrefix("status: connected") {
            status = .connected
        } else if line.hasPrefix("status: waiting") {
            status = .waitingForDiscord
        } else if line.hasPrefix("error: ") {
            status = .failed(String(line.dropFirst("error: ".count)))
        }
    }
}
