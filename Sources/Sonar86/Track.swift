import AVFoundation

struct Track: Identifiable, Hashable, Sendable {
    let url: URL
    var title: String
    var artist: String
    var duration: Double
    var artwork: Data?
    /// The YouTube video this song was saved from (yt-dlp stores its link in the file's comment).
    var youtubeID: String?

    var id: URL { url }

    /// The video's public thumbnail, for places that need a web address (like Discord).
    var thumbnailURL: String? {
        youtubeID.map { "https://i.ytimg.com/vi/\($0)/mqdefault.jpg" }
    }

    /// Reads title / artist / artwork / duration from the file's metadata.
    static func load(from url: URL) async -> Track {
        let asset = AVURLAsset(url: url)
        var track = Track(
            url: url,
            title: url.deletingPathExtension().lastPathComponent,
            artist: "Unknown Artist",
            duration: 0,
            artwork: nil,
            youtubeID: nil
        )

        if let duration = try? await asset.load(.duration), duration.isNumeric {
            track.duration = duration.seconds
        }

        if let items = try? await asset.load(.commonMetadata) {
            for item in items {
                switch item.commonKey {
                case .commonKeyTitle?:
                    if let v = try? await item.load(.stringValue), !v.isEmpty { track.title = v }
                case .commonKeyArtist?:
                    if let v = try? await item.load(.stringValue), !v.isEmpty { track.artist = v }
                case .commonKeyArtwork?:
                    track.artwork = try? await item.load(.dataValue)
                default:
                    break
                }
            }
        }
        track.youtubeID = await youtubeID(in: asset)
        return track
    }

    /// Only the comment field: the description can mention other videos.
    private static let commentFields: Set<AVMetadataIdentifier> = [
        .iTunesMetadataUserComment,   // m4a
        .id3MetadataComments,         // mp3
        .quickTimeMetadataComment,
        .commonIdentifierDescription,
    ]

    private static func youtubeID(in asset: AVURLAsset) async -> String? {
        guard let formats = try? await asset.load(.availableMetadataFormats) else { return nil }
        for format in formats {
            guard let items = try? await asset.loadMetadata(for: format) else { continue }
            for item in items where item.identifier.map(commentFields.contains) == true {
                guard let text = try? await item.load(.stringValue),
                      let range = text.range(of: #"(?:youtube\.com/watch\?v=|youtu\.be/)([A-Za-z0-9_-]{11})"#, options: .regularExpression)
                else { continue }
                return String(text[range].suffix(11))
            }
        }
        return nil
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let s = Int(seconds.rounded(.down))
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}
