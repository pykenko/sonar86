import Foundation
import Observation

/// One time a song was listened to.
struct Play: Identifiable, Codable, Hashable {
    var id = UUID()
    /// File name in the library folder
    var song: String
    /// Kept so the history still reads well if the song is deleted later
    var title: String
    var artist: String
    var date: Date
}

/// Listening history, saved to ~/Library/Application Support/Sonar86/history.json
@MainActor
@Observable
final class HistoryStore {
    struct Ranked: Identifiable {
        let song: String
        let title: String
        let artist: String
        let count: Int
        var id: String { song }
    }

    /// Newest first.
    private(set) var plays: [Play] = []

    /// Keeps the file from growing forever (years of listening).
    static let limit = 10_000

    @ObservationIgnored private let fileURL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Sonar86", isDirectory: true)
        .appendingPathComponent("history.json")

    init() {
        load()
    }

    func record(_ track: Track) {
        plays.insert(Play(song: track.url.lastPathComponent, title: track.title, artist: track.artist, date: Date()), at: 0)
        if plays.count > Self.limit {
            plays.removeLast(plays.count - Self.limit)
        }
        save()
    }

    /// Songs ranked by how often they were played since `date` (or ever).
    func mostPlayed(since date: Date?) -> [Ranked] {
        var counts: [String: Int] = [:]
        var latest: [String: Play] = [:]
        for play in plays where date.map({ play.date >= $0 }) ?? true {
            counts[play.song, default: 0] += 1
            if latest[play.song] == nil { latest[play.song] = play }   // plays are newest first
        }
        return counts
            .compactMap { song, count in
                latest[song].map { Ranked(song: song, title: $0.title, artist: $0.artist, count: count) }
            }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.title < $1.title }
    }

    /// Used when a song is renamed, so its history follows it.
    func renameEverywhere(_ oldName: String, to newName: String, title: String) {
        var changed = false
        for i in plays.indices where plays[i].song == oldName {
            plays[i].song = newName
            plays[i].title = title
            changed = true
        }
        if changed { save() }
    }

    func clear() {
        plays.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        plays = (try? decoder.decode([Play].self, from: data)) ?? []
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(plays).write(to: fileURL, options: .atomic)
        } catch {
            print("Couldn't save history: \(error)")
        }
    }
}
