import SwiftUI

struct HistoryView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case recent = "Recently Played"
        case mostPlayed = "Most Played"
        var id: Self { self }
    }

    enum Period: String, CaseIterable, Identifiable {
        case allTime = "All time"
        case month = "Last 30 days"
        case week = "Last 7 days"
        var id: Self { self }

        var start: Date? {
            switch self {
            case .allTime: nil
            case .month: Calendar.current.date(byAdding: .day, value: -30, to: Date())
            case .week: Calendar.current.date(byAdding: .day, value: -7, to: Date())
            }
        }
    }

    @Environment(HistoryStore.self) private var history
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var tab = Tab.recent
    @State private var period = Period.allTime
    @State private var confirmingClear = false

    /// Showing more than this many recent plays would only slow the list down.
    private let recentLimit = 500

    var body: some View {
        Group {
            if history.plays.isEmpty {
                ContentUnavailableView {
                    Label("No listening history yet", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("Songs you listen to for at least 30 seconds show up here.")
                }
            } else {
                switch tab {
                case .recent: recentList
                case .mostPlayed: mostPlayedList
                }
            }
        }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            ToolbarItem {
                Button("Clear History", systemImage: "trash") { confirmingClear = true }
                    .disabled(history.plays.isEmpty)
                    .help("Clear History")
            }
        }
        .confirmationDialog("Clear your listening history?", isPresented: $confirmingClear) {
            Button("Clear History", role: .destructive) { history.clear() }
        } message: {
            Text("This removes every play from Recently Played and Most Played. Your songs aren't affected.")
        }
    }

    // MARK: - Recently Played

    private var recentList: some View {
        let recent = Array(history.plays.prefix(recentLimit))
        let queue = uniqueTracks(recent.map(\.song))
        return List {
            ForEach(groupedByDay(recent), id: \.title) { day in
                Section(day.title) {
                    ForEach(day.plays) { play in
                        HistoryRow(
                            song: play.song, title: play.title, artist: play.artist,
                            detail: play.date.formatted(date: .omitted, time: .shortened),
                            queue: queue
                        )
                    }
                }
            }
        }
        .themedList()
    }

    private func groupedByDay(_ plays: [Play]) -> [(title: String, plays: [Play])] {
        let calendar = Calendar.current
        var groups: [(title: String, plays: [Play])] = []
        for play in plays {
            let title: String
            if calendar.isDateInToday(play.date) {
                title = "Today"
            } else if calendar.isDateInYesterday(play.date) {
                title = "Yesterday"
            } else {
                title = play.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
            }
            if groups.last?.title == title {
                groups[groups.count - 1].plays.append(play)
            } else {
                groups.append((title, [play]))
            }
        }
        return groups
    }

    // MARK: - Most Played

    private var mostPlayedList: some View {
        let ranking = Array(history.mostPlayed(since: period.start).prefix(100))
        let queue = uniqueTracks(ranking.map(\.song))
        return VStack(spacing: 0) {
            HStack {
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
                Button {
                    if let first = queue.first { player.play(first, in: queue) }
                } label: {
                    Label("Play All", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(queue.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Divider()

            if ranking.isEmpty {
                ContentUnavailableView("Nothing played in this period", systemImage: "clock")
            } else {
                List {
                    ForEach(Array(ranking.enumerated()), id: \.element.id) { rank, item in
                        HistoryRow(
                            song: item.song, title: item.title, artist: item.artist,
                            detail: item.count == 1 ? "1 play" : "\(item.count) plays",
                            rank: rank + 1,
                            queue: queue
                        )
                    }
                }
                .themedList()
            }
        }
    }

    /// The songs that still exist, once each, in order — used as the play queue.
    private func uniqueTracks(_ songs: [String]) -> [Track] {
        var seen = Set<String>()
        return songs.compactMap { song in
            guard seen.insert(song).inserted else { return nil }
            return library.track(named: song)
        }
    }
}

private struct HistoryRow: View {
    let song: String
    let title: String
    let artist: String
    let detail: String
    var rank: Int?
    let queue: [Track]

    @Environment(Library.self) private var library
    @Environment(Player.self) private var player

    var body: some View {
        let track = library.track(named: song)
        let isCurrent = track != nil && player.current?.id == track?.id

        HStack(spacing: 10) {
            if let rank {
                Text("\(rank)")
                    .font(.callout.monospacedDigit().bold())
                    .foregroundStyle(rank <= 3 ? Theme.accent : Color.secondary)
                    .frame(width: 28, alignment: .trailing)
            }
            Artwork(track: track, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(track?.title ?? title)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .lineLimit(1)
                Text(track == nil ? "\(artist) · removed from library" : (track?.artist ?? artist))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if isCurrent {
                NowPlayingIndicator(isPlaying: player.isPlaying)
            }
            Text(detail)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .opacity(track == nil ? 0.5 : 1)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if let track { player.play(track, in: queue) }
        }
        .contextMenu {
            if let track {
                Button("Play") { player.play(track, in: queue) }
                Button("Play Next") { player.playNext([track]) }
                Button("Add to Queue") { player.addToQueue([track]) }
                Divider()
                Button("Show in Finder") { library.reveal(track) }
            } else {
                Text("This song was removed from your library")
            }
        }
    }
}
