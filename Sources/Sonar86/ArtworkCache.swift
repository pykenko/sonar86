import AppKit
import ImageIO

/// Decodes cover art once, shrunk to the size it's shown at, and keeps it in memory.
/// Without this, every row decoded the full-size image (often 1280×720) on every redraw.
final class ArtworkCache: @unchecked Sendable {   // NSCache is thread-safe
    static let shared = ArtworkCache()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 3000
    }

    /// `points` is the size it's drawn at. Images are made at 2× for Retina screens.
    func image(for track: Track, points: CGFloat) -> NSImage? {
        guard let data = track.artwork else { return nil }
        let pixels = Self.pixelSize(for: points * 2)
        let key = "\(track.url.path)#\(pixels)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = Self.downsample(data, maxPixels: pixels) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    /// Makes the small list thumbnails in the background, so scrolling never has to.
    func prepareThumbnails(for tracks: [Track]) {
        Task.detached(priority: .utility) {
            for track in tracks {
                _ = self.image(for: track, points: 32)
            }
        }
    }

    /// A few fixed sizes, so one decode serves views of similar size.
    private static func pixelSize(for pixels: CGFloat) -> Int {
        [64, 128, 256, 512, 1024].first { CGFloat($0) >= pixels } ?? 1024
    }

    private static func downsample(_ data: Data, maxPixels: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
}
