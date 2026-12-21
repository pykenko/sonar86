import AVFoundation
import AppKit
import MediaPlayer
import Observation

@MainActor
@Observable
final class Player {
    private(set) var queue: [Track] = []
    private(set) var index: Int?
    private(set) var isPlaying = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0

    /// 0...1. Saved between launches.
    var volume: Double = 1 {
        didSet {
            player.volume = Float(volume)
            UserDefaults.standard.set(volume, forKey: Self.volumeKey)
        }
    }

    @ObservationIgnored private var volumeBeforeMute: Double = 1
    @ObservationIgnored private static let volumeKey = "volume"

    var current: Track? {
        guard let index, queue.indices.contains(index) else { return nil }
        return queue[index]
    }

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    init() {
        let saved = UserDefaults.standard.object(forKey: Self.volumeKey) as? Double ?? 1
        volume = saved
        player.volume = Float(saved)

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.currentTime = time.seconds
                if let d = self.player.currentItem?.duration, d.isNumeric {
                    self.duration = d.seconds
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.next() }
        }

        setUpRemoteCommands()
    }

    // MARK: - Controls

    /// Plays `track`, using `list` as the queue (so next/previous walk through it).
    func play(_ track: Track, in list: [Track]) {
        queue = list
        index = list.firstIndex(of: track) ?? 0
        startCurrent()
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
    }

    func next() {
        guard let index else { return }
        if index + 1 < queue.count {
            self.index = index + 1
            startCurrent()
        } else {
            stop()
        }
    }

    func previous() {
        // Like most players: restart the song if we're more than 3s in
        guard let index, index > 0, currentTime <= 3 else {
            seek(to: 0)
            return
        }
        self.index = index - 1
        startCurrent()
    }

    /// Called after a song is renamed (its file URL changes).
    func replace(_ oldID: Track.ID, with track: Track) {
        let wasCurrent = current?.id == oldID
        queue = queue.map { $0.id == oldID ? track : $0 }
        guard wasCurrent else { return }

        let position = currentTime
        let wasPlaying = isPlaying
        player.replaceCurrentItem(with: AVPlayerItem(url: track.url))
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600))
        if wasPlaying { player.play() }
        updateNowPlaying()
    }

    func toggleMute() {
        if volume > 0 {
            volumeBeforeMute = volume
            volume = 0
        } else {
            volume = volumeBeforeMute > 0 ? volumeBeforeMute : 1
        }
    }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        currentTime = seconds
        updateNowPlaying()
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        index = nil
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    private func startCurrent() {
        guard let track = current else { stop(); return }
        player.replaceCurrentItem(with: AVPlayerItem(url: track.url))
        currentTime = 0
        duration = track.duration
        player.play()
        isPlaying = true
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
        if let data = track.artwork, let image = NSImage(data: data) {
            dict[MPMediaItemPropertyArtwork] = Self.makeArtwork(image)
        }
        info.nowPlayingInfo = dict
        info.playbackState = isPlaying ? .playing : .paused
    }
}
