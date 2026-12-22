import AVFoundation
import AppKit
import MediaPlayer
import Observation

@MainActor
@Observable
final class Player {
    enum RepeatMode: String {
        case off, all, one

        var next: RepeatMode {
            switch self {
            case .off: .all
            case .all: .one
            case .one: .off
            }
        }
    }

    private(set) var current: Track?
    private(set) var isPlaying = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0

    /// What's playing, in play order (shuffled when shuffle is on).
    private(set) var queue: [Track] = []
    /// Position in `queue` of the last song played from it.
    private(set) var index: Int?
    /// Songs added with "Play Next" / "Add to Queue". They play before the rest of `queue`.
    private(set) var upNext: [Track] = []

    var shuffle = false {
        didSet {
            guard shuffle != oldValue else { return }
            UserDefaults.standard.set(shuffle, forKey: Keys.shuffle)
            reorderForShuffle()
        }
    }

    var repeatMode = RepeatMode.off {
        didSet { UserDefaults.standard.set(repeatMode.rawValue, forKey: Keys.repeatMode) }
    }

    /// 0...1. Saved between launches.
    var volume: Double = 1 {
        didSet {
            player.volume = Float(volume)
            UserDefaults.standard.set(volume, forKey: Keys.volume)
        }
    }

    /// Everything that will play after the current song.
    var upcoming: [Track] {
        let rest = index.map { Array(queue.dropFirst($0 + 1)) } ?? []
        return upNext + rest
    }

    /// The queue in its original (unshuffled) order.
    @ObservationIgnored private var originalQueue: [Track] = []
    @ObservationIgnored private var volumeBeforeMute: Double = 1
    @ObservationIgnored private var lastSessionSave = Date.distantPast

    /// Called once per song when it counts as played (the app adds it to the history).
    @ObservationIgnored var onPlayCounted: ((Track) -> Void)?
    @ObservationIgnored private var listenedSeconds: Double = 0
    @ObservationIgnored private var playCounted = false
    @ObservationIgnored private var lastTick: Date?

    private enum Keys {
        static let volume = "volume"
        static let shuffle = "shuffle"
        static let repeatMode = "repeatMode"
        static let session = "lastSession"
    }

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var quitObserver: NSObjectProtocol?
    @ObservationIgnored private var requestObserver: NSObjectProtocol?

    /// Extensions listen for this (see Extensions/). userInfo: title, artist, duration, position, isPlaying,
    /// and artworkURL (a public image address) for songs saved from YouTube.
    static let nowPlayingNotification = Notification.Name("io.github.sonar86.nowPlaying")
    /// Extensions post this when they start, to get the current song.
    static let requestNowPlayingNotification = Notification.Name("io.github.sonar86.requestNowPlaying")

    init() {
        let defaults = UserDefaults.standard
        let savedVolume = defaults.object(forKey: Keys.volume) as? Double ?? 1
        volume = savedVolume
        player.volume = Float(savedVolume)
        shuffle = defaults.bool(forKey: Keys.shuffle)
        repeatMode = RepeatMode(rawValue: defaults.string(forKey: Keys.repeatMode) ?? "") ?? .off

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.currentTime = time.seconds
                // Only write when it changes: every write makes SwiftUI redraw what shows it
                if let d = self.player.currentItem?.duration, d.isNumeric, d.seconds != self.duration {
                    self.duration = d.seconds
                }
                self.countListening()
                // Remember the position every few seconds
                if self.isPlaying, Date().timeIntervalSince(self.lastSessionSave) > 5 {
                    self.saveSession()
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.songEnded() }
        }

        quitObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.saveSession()
                self?.announceNowPlaying(stopped: true)
            }
        }

        requestObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.requestNowPlayingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.announceNowPlaying() }
        }

        setUpRemoteCommands()
    }

    // MARK: - Playing

    /// Plays `track`, using `list` as the queue (so next/previous walk through it).
    func play(_ track: Track, in list: [Track]) {
        originalQueue = list
        if shuffle {
            queue = [track] + list.filter { $0.id != track.id }.shuffled()
            index = 0
        } else {
            queue = list
            index = list.firstIndex(of: track) ?? 0
        }
        start(track)
    }

    /// Puts songs at the front of Up Next.
    func playNext(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        if current == nil {
            play(tracks[0], in: tracks)
            return
        }
        upNext.insert(contentsOf: tracks, at: 0)
        saveSession()
    }

    /// Adds songs to the end of Up Next.
    func addToQueue(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        if current == nil {
            play(tracks[0], in: tracks)
            return
        }
        upNext.append(contentsOf: tracks)
        saveSession()
    }

    func removeFromUpNext(at offset: Int) {
        guard upNext.indices.contains(offset) else { return }
        upNext.remove(at: offset)
        saveSession()
    }

    func clearUpNext() {
        upNext.removeAll()
        saveSession()
    }

    func togglePlayPause() {
        guard current != nil else { return }
        isPlaying ? pause() : resume()
    }

    func resume() {
        guard current != nil else { return }
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlaying()
        saveSession()
    }

    func next() {
        if !upNext.isEmpty {
            start(upNext.removeFirst())
        } else if let index, index + 1 < queue.count {
            self.index = index + 1
            start(queue[index + 1])
        } else if repeatMode != .off, !queue.isEmpty {
            // Repeat all: back to the start (reshuffled if shuffle is on)
            if shuffle { queue.shuffle() }
            index = 0
            start(queue[0])
        } else {
            stop()
        }
    }

    func previous() {
        // Like most players: restart the song if we're more than 3s in
        guard currentTime <= 3, let index, index > 0 else {
            seek(to: 0)
            return
        }
        self.index = index - 1
        start(queue[index - 1])
    }

    private func songEnded() {
        if repeatMode == .one {
            resetPlayCount()   // each repeat counts as a new play
            seek(to: 0)
            player.play()
        } else {
            next()
        }
    }

    private func reorderForShuffle() {
        guard let current, !originalQueue.isEmpty else { return }
        if shuffle {
            queue = [current] + originalQueue.filter { $0.id != current.id }.shuffled()
            index = 0
        } else {
            queue = originalQueue
            index = originalQueue.firstIndex(of: current) ?? index
        }
        saveSession()
    }

    /// Called after a song is renamed (its file URL changes).
    func replace(_ oldID: Track.ID, with track: Track) {
        queue = queue.map { $0.id == oldID ? track : $0 }
        originalQueue = originalQueue.map { $0.id == oldID ? track : $0 }
        upNext = upNext.map { $0.id == oldID ? track : $0 }
        guard current?.id == oldID else { return }

        current = track
        let position = currentTime
        let wasPlaying = isPlaying
        player.replaceCurrentItem(with: AVPlayerItem(url: track.url))
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600))
        if wasPlaying { player.play() }
        updateNowPlaying()
        saveSession()
    }

    func toggleMute() {
        if volume > 0 {
            volumeBeforeMute = volume
            volume = 0
        } else {
            volume = volumeBeforeMute > 0 ? volumeBeforeMute : 1
        }
    }

    func changeVolume(by amount: Double) {
        volume = min(1, max(0, volume + amount))
    }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        currentTime = seconds
        updateNowPlaying()
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        current = nil
        isPlaying = false
        index = nil
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        announceNowPlaying()
        saveSession()
    }

    private func start(_ track: Track) {
        resetPlayCount()
        current = track
        player.replaceCurrentItem(with: AVPlayerItem(url: track.url))
        currentTime = 0
        duration = track.duration
        player.play()
        isPlaying = true
        updateNowPlaying()
        saveSession()
    }

    // MARK: - Listening history

    /// Adds up time actually spent playing (seeking doesn't count), then reports the play once.
    private func countListening() {
        let now = Date()
        if isPlaying, let lastTick {
            listenedSeconds += min(now.timeIntervalSince(lastTick), 1)
        }
        lastTick = now

        guard !playCounted, let current else { return }
        let needed = min(30, max(duration, 2) / 2)   // 30 s, or half of a short song
        if listenedSeconds >= needed {
            playCounted = true
            onPlayCounted?(current)
        }
    }

    private func resetPlayCount() {
        listenedSeconds = 0
        playCounted = false
        lastTick = nil
    }

    // MARK: - Remember where you left off

    private struct Session: Codable {
        var queue: [String]
        var originalQueue: [String]
        var upNext: [String]
        var index: Int?
        var current: String
        var position: Double
    }

    private func saveSession() {
        lastSessionSave = Date()
        guard let current else {
            UserDefaults.standard.removeObject(forKey: Keys.session)
            return
        }
        let session = Session(
            queue: queue.map(\.url.lastPathComponent),
            originalQueue: originalQueue.map(\.url.lastPathComponent),
            upNext: upNext.map(\.url.lastPathComponent),
            index: index,
            current: current.url.lastPathComponent,
            position: currentTime
        )
        if let data = try? JSONEncoder().encode(session) {
            UserDefaults.standard.set(data, forKey: Keys.session)
        }
    }

    /// Loads the last song (paused, at the same position) once the library is loaded.
    func restoreSession(from library: Library) {
        guard current == nil,
              let data = UserDefaults.standard.data(forKey: Keys.session),
              let session = try? JSONDecoder().decode(Session.self, from: data),
              let track = library.track(named: session.current) else { return }

        queue = session.queue.compactMap(library.track(named:))
        originalQueue = session.originalQueue.compactMap(library.track(named:))
        upNext = session.upNext.compactMap(library.track(named:))
        index = queue.firstIndex(of: track)

        resetPlayCount()
        current = track
        player.replaceCurrentItem(with: AVPlayerItem(url: track.url))
        player.seek(to: CMTime(seconds: session.position, preferredTimescale: 600))
        currentTime = session.position
        duration = track.duration
        isPlaying = false
        updateNowPlaying()
    }

    // MARK: - Media keys / Control Center "Now Playing"

    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }

    /// MediaPlayer asks for the image on a background thread, so this closure must not be
    /// tied to the main actor (it would crash Swift 6's isolation check).
    nonisolated private static func makeArtwork(_ image: NSImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image }
    }

    private func updateNowPlaying() {
        let info = MPNowPlayingInfoCenter.default()
        guard let track = current else {
            info.nowPlayingInfo = nil
            return
        }

        var dict: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let image = ArtworkCache.shared.image(for: track, points: 256) {
            dict[MPMediaItemPropertyArtwork] = Self.makeArtwork(image)
        }
        info.nowPlayingInfo = dict
        info.playbackState = isPlaying ? .playing : .paused
        announceNowPlaying()
    }

    /// Tells extensions (like Discord Rich Presence) what's playing. Local to this Mac only.
    private func announceNowPlaying(stopped: Bool = false) {
        var info: [String: Any] = ["isPlaying": !stopped && isPlaying]
        if !stopped, let current {
            info["title"] = current.title
            info["artist"] = current.artist
            info["duration"] = duration
            info["position"] = currentTime
            if let thumbnail = current.thumbnailURL { info["artworkURL"] = thumbnail }
        }
        DistributedNotificationCenter.default().postNotificationName(
            Self.nowPlayingNotification, object: nil, userInfo: info, deliverImmediately: true
        )
    }
}
