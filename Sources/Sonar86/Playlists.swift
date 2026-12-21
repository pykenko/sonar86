import AppKit
import Observation
import SwiftUI

struct Playlist: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    /// File names inside the library folder, in playlist order.
    var songs: [String]
}

/// Saves playlists to ~/Library/Application Support/Sonar86/playlists.json
/// and their cover images to …/Sonar86/Covers/<id>.jpg
@MainActor
@Observable
final class PlaylistStore {
    enum CoverChange {
        case keep
        case set(Data)
        case remove
    }

    private(set) var playlists: [Playlist] = []
    private(set) var covers: [Playlist.ID: NSImage] = [:]

    @ObservationIgnored private let folder = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Sonar86", isDirectory: true)

    private var fileURL: URL { folder.appendingPathComponent("playlists.json") }
    private var coversFolder: URL { folder.appendingPathComponent("Covers", isDirectory: true) }

    init() {
        load()
    }

    func playlist(_ id: Playlist.ID) -> Playlist? {
        playlists.first { $0.id == id }
    }

    // MARK: - Editing

    @discardableResult
    func create(name: String, cover: Data?) -> Playlist.ID {
        let playlist = Playlist(id: UUID(), name: name, songs: [])
        playlists.append(playlist)
        if let cover { writeCover(cover, for: playlist.id) }
        save()
        return playlist.id
    }

    func update(_ id: Playlist.ID, name: String, cover: CoverChange) {
        guard let i = index(of: id) else { return }
        playlists[i].name = name
        switch cover {
        case .keep: break
        case .set(let data): writeCover(data, for: id)
        case .remove: deleteCover(for: id)
        }
        save()
    }

    func delete(_ id: Playlist.ID) {
        playlists.removeAll { $0.id == id }
        deleteCover(for: id)
        save()
    }

    /// Adds songs that aren't in the playlist yet. Returns how many were added.
    @discardableResult
    func add(_ fileNames: [String], to id: Playlist.ID) -> Int {
        guard let i = index(of: id) else { return 0 }
        var added = 0
        for name in fileNames where !playlists[i].songs.contains(name) {
            playlists[i].songs.append(name)
            added += 1
        }
        if added > 0 { save() }
        return added
    }

    func remove(_ fileNames: Set<String>, from id: Playlist.ID) {
        guard let i = index(of: id) else { return }
        playlists[i].songs.removeAll { fileNames.contains($0) }
        save()
    }

    /// Used when a song is deleted from the library.
    func removeEverywhere(_ fileName: String) {
        for i in playlists.indices {
            playlists[i].songs.removeAll { $0 == fileName }
        }
        save()
    }

    /// Used when a song's file is renamed.
    func renameEverywhere(_ oldName: String, to newName: String) {
        guard oldName != newName else { return }
        for i in playlists.indices {
            playlists[i].songs = playlists[i].songs.map { $0 == oldName ? newName : $0 }
        }
        save()
    }

    /// Reorders the songs that are shown. `visible` is the list as displayed (songs whose
    /// file is missing are hidden, so the indices don't match `songs` directly).
    func move(in id: Playlist.ID, visible: [String], from source: IndexSet, to destination: Int) {
        guard let i = index(of: id) else { return }
        var reordered = visible
        reordered.move(fromOffsets: source, toOffset: destination)
        let hidden = playlists[i].songs.filter { !visible.contains($0) }
        playlists[i].songs = reordered + hidden
        save()
    }

    // MARK: - Cover images

    /// Crops an image file to a square and shrinks it to at most 600×600 JPEG.
    nonisolated static func makeCover(from url: URL) -> Data? {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        guard let image = NSImage(contentsOf: url),
              let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }

        let side = min(source.width, source.height)
        let square = CGRect(x: (source.width - side) / 2, y: (source.height - side) / 2, width: side, height: side)
        guard let cropped = source.cropping(to: square) else { return nil }

        let target = min(600, side)
        guard let context = CGContext(
            data: nil, width: target, height: target, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: target, height: target))

        guard let output = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: output).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }

    private func coverURL(for id: Playlist.ID) -> URL {
        coversFolder.appendingPathComponent("\(id.uuidString).jpg")
    }

    private func writeCover(_ data: Data, for id: Playlist.ID) {
        try? FileManager.default.createDirectory(at: coversFolder, withIntermediateDirectories: true)
        try? data.write(to: coverURL(for: id), options: .atomic)
        covers[id] = NSImage(data: data)
    }

    private func deleteCover(for id: Playlist.ID) {
        try? FileManager.default.removeItem(at: coverURL(for: id))
        covers[id] = nil
    }

    // MARK: - Saving / loading

    private func index(of id: Playlist.ID) -> Int? {
        playlists.firstIndex { $0.id == id }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Playlist].self, from: data) else { return }
        playlists = decoded
        for playlist in decoded {
            if let image = NSImage(contentsOf: coverURL(for: playlist.id)) {
                covers[playlist.id] = image
            }
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(playlists).write(to: fileURL, options: .atomic)
        } catch {
            print("Couldn't save playlists: \(error)")
        }
    }
}
