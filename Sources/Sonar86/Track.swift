import AVFoundation

struct Track: Identifiable, Hashable, Sendable {
    let url: URL
    var title: String
    var artist: String
    var duration: Double
    var artwork: Data?

    var id: URL { url }

    /// Reads title / artist / artwork / duration from the file's metadata.
    static func load(from url: URL) async -> Track {
        let asset = AVURLAsset(url: url)
        var track = Track(
            url: url,
            title: url.deletingPathExtension().lastPathComponent,
            artist: "Unknown Artist",
            duration: 0,
            artwork: nil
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
        return track
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let s = Int(seconds.rounded(.down))
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}
