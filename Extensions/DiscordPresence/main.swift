// Sonar86 extension: Discord Rich Presence
//
// Shows the song you're playing on your Discord profile ("Listening to Sonar86").
// Sonar86 starts this program when the extension is turned on in Settings, and stops it when it quits.
// It only talks to Sonar86 through its "now playing" notifications, and to Discord
// through the Discord app's local IPC socket.
//
// Usage: Sonar86Discord <discord-application-id>
// Prints status lines for Sonar86: "status: connected", "status: waiting", "error: <message>"

import Foundation

setvbuf(stdout, nil, _IOLBF, 0)   // line-buffered, so Sonar86 sees each status line right away
signal(SIGPIPE, SIG_IGN)          // a closed Discord socket must not kill us

guard CommandLine.arguments.count > 1, !CommandLine.arguments[1].isEmpty else {
    print("error: Missing Discord Application ID")
    exit(1)
}
let clientID = CommandLine.arguments[1]

let nowPlayingName = Notification.Name("io.github.sonar86.nowPlaying")
let requestName = Notification.Name("io.github.sonar86.requestNowPlaying")

// MARK: - Discord IPC

/// Discord's local socket protocol: each frame is [opcode: UInt32 LE][length: UInt32 LE][JSON].
final class DiscordIPC {
    enum Failure: Error {
        case notRunning
        case rejected(String)
    }

    private var fd: Int32 = -1
    var isConnected: Bool { fd >= 0 }

    func connect(clientID: String) throws {
        let tmp = ProcessInfo.processInfo.environment["TMPDIR"] ?? NSTemporaryDirectory()
        for i in 0..<10 {
            let path = (tmp as NSString).appendingPathComponent("discord-ipc-\(i)")
            let socketFD = socket(AF_UNIX, SOCK_STREAM, 0)
            guard socketFD >= 0 else { continue }

            var address = sockaddr_un()
            address.sun_family = sa_family_t(AF_UNIX)
            withUnsafeMutableBytes(of: &address.sun_path) { buffer in
                path.utf8CString.withUnsafeBytes { source in
                    buffer.copyBytes(from: source.prefix(buffer.count - 1))
                }
            }
            let connected = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(socketFD, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            guard connected == 0 else {
                Darwin.close(socketFD)
                continue
            }

            var timeout = timeval(tv_sec: 3, tv_usec: 0)
            setsockopt(socketFD, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            var on: Int32 = 1
            setsockopt(socketFD, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            fd = socketFD

            // Handshake: Discord answers READY, or closes the connection if the ID is wrong
            guard let reply = send(op: 0, ["v": 1, "client_id": clientID]) else {
                close()
                throw Failure.notRunning
            }
            if reply.op == 2 {   // CLOSE
                close()
                throw Failure.rejected(reply.json["message"] as? String ?? "Discord rejected the Application ID")
            }
            return
        }
        throw Failure.notRunning
    }

    /// Sends a frame and waits for Discord's reply. Returns nil if the connection is gone.
    func send(op: UInt32, _ object: [String: Any]) -> (op: UInt32, json: [String: Any])? {
        guard isConnected, let payload = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        var frame = Data()
        withUnsafeBytes(of: op.littleEndian) { frame.append(contentsOf: $0) }
        withUnsafeBytes(of: UInt32(payload.count).littleEndian) { frame.append(contentsOf: $0) }
        frame.append(payload)

        let written = frame.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, frame.count) }
        guard written == frame.count,
              let header = read(count: 8) else { return nil }
        let replyOp = header.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0, as: UInt32.self) }.littleEndian
        let length = header.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }.littleEndian
        guard let body = read(count: Int(length)) else { return nil }
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        return (replyOp, json)
    }

    func close() {
        if fd >= 0 { Darwin.close(fd) }
        fd = -1
    }

    private func read(count: Int) -> Data? {
        var data = Data(count: count)
        var received = 0
        while received < count {
            let n = data.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress! + received, count - received) }
            guard n > 0 else { return nil }
            received += n
        }
        return data
    }
}

// MARK: - Presence

/// What Sonar86 says is playing.
struct NowPlaying: Sendable {
    var title: String?
    var artist = ""
    var duration: Double = 0
    var position: Double = 0
    var isPlaying = false
    var artworkURL: String?

    init(_ info: [AnyHashable: Any]?) {
        title = info?["title"] as? String
        artist = info?["artist"] as? String ?? ""
        duration = info?["duration"] as? Double ?? 0
        position = info?["position"] as? Double ?? 0
        isPlaying = info?["isPlaying"] as? Bool ?? false
        artworkURL = info?["artworkURL"] as? String
    }
}

@MainActor
final class Presence {
    static let shared = Presence()

    private let discord = DiscordIPC()
    private var lastStatus = ""
    var nowPlaying = NowPlaying(nil)

    func update() {
        if !discord.isConnected {
            do {
                try discord.connect(clientID: clientID)
                report("status: connected")
            } catch DiscordIPC.Failure.rejected(let message) {
                report("error: \(message). Check the Application ID in Sonar86's Settings.")
                exit(2)
            } catch {
                report("status: waiting")   // Discord isn't open; we retry every few seconds
                return
            }
        }

        var args: [String: Any] = ["pid": Int(getpid())]
        if let activity { args["activity"] = activity }   // no activity = clear the status
        let reply = discord.send(op: 1, ["cmd": "SET_ACTIVITY", "args": args, "nonce": UUID().uuidString])

        if reply == nil {
            discord.close()   // Discord was closed; reconnect later
            report("status: waiting")
        } else if reply?.json["evt"] as? String == "ERROR" {
            let message = (reply?.json["data"] as? [String: Any])?["message"] as? String ?? "unknown error"
            report("error: Discord: \(message)")
        } else {
            report("status: connected")
        }
    }

    /// Every few seconds: retry while Discord is closed, and quit if Sonar86 is gone.
    func tick() {
        if getppid() == 1 {   // our parent (Sonar86) exited and launchd adopted us
            nowPlaying = NowPlaying(nil)
            if discord.isConnected { update() }
            exit(0)
        }
        if !discord.isConnected { update() }
    }

    private var activity: [String: Any]? {
        guard nowPlaying.isPlaying, let title = nowPlaying.title else { return nil }   // paused or stopped
        var activity: [String: Any] = [
            "type": 2,   // "Listening to"
            "details": fit(title),
            "assets": assets,
        ]
        if !nowPlaying.artist.isEmpty, nowPlaying.artist != "Unknown Artist" {
            activity["state"] = fit("by \(nowPlaying.artist)")
        }
        if nowPlaying.duration > 0 {
            let start = Date().timeIntervalSince1970 - nowPlaying.position
            activity["timestamps"] = ["start": Int(start * 1000), "end": Int((start + nowPlaying.duration) * 1000)]
        }
        return activity
    }

    /// The song's picture (YouTube thumbnail) with the Sonar86 logo as a small badge,
    /// or just the logo for songs that weren't saved from YouTube.
    private var assets: [String: String] {
        guard let artwork = nowPlaying.artworkURL else {
            return ["large_image": "logo", "large_text": "Sonar86"]
        }
        return [
            "large_image": artwork,
            "large_text": fit(nowPlaying.title ?? "Sonar86"),
            "small_image": "logo",
            "small_text": "Sonar86",
        ]
    }

    /// Discord needs 2–128 characters.
    private func fit(_ text: String) -> String {
        let trimmed = String(text.prefix(128))
        return trimmed.count < 2 ? trimmed + "  " : trimmed
    }

    private func report(_ line: String) {
        guard line != lastStatus else { return }
        lastStatus = line
        print(line)
    }
}

// Sonar86 tells us whenever the song, play state or position changes
DistributedNotificationCenter.default().addObserver(forName: nowPlayingName, object: nil, queue: .main) { note in
    let nowPlaying = NowPlaying(note.userInfo)
    MainActor.assumeIsolated {
        Presence.shared.nowPlaying = nowPlaying
        Presence.shared.update()
    }
}

Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
    MainActor.assumeIsolated { Presence.shared.tick() }
}

// Ask Sonar86 for what's playing right now
DistributedNotificationCenter.default().postNotificationName(requestName, object: nil, userInfo: nil, deliverImmediately: true)
Presence.shared.update()
RunLoop.main.run()
