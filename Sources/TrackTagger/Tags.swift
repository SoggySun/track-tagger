import Foundation
import TagCore

/// The details people can edit. Raw values are TagLib's property names.
enum Field: String, CaseIterable, Sendable {
    case title = "TITLE", artist = "ARTIST", album = "ALBUM", albumArtist = "ALBUMARTIST"
    case year = "DATE", genre = "GENRE", track = "TRACKNUMBER", disc = "DISCNUMBER"

    var label: String {
        switch self {
        case .title: "Title"
        case .artist: "Artist"
        case .album: "Album"
        case .albumArtist: "Album Artist"
        case .year: "Year"
        case .genre: "Genre"
        case .track: "Track"
        case .disc: "Disc"
        }
    }

    /// Shared by every song on an album.
    static let ofAlbum: [Field] = [.album, .albumArtist, .year, .genre]
}

struct Tags: Equatable, Sendable {
    private var values: [Field: String] = [:]

    subscript(field: Field) -> String {
        get { values[field] ?? "" }
        set { values[field] = newValue.isEmpty ? nil : newValue }
    }

    var trimmed: Tags {
        var copy = Tags()
        for (field, value) in values { copy[field] = value.trimmingCharacters(in: .whitespacesAndNewlines) }
        return copy
    }
}

enum CoverEdit: Equatable, Sendable {
    case keep, remove, set(Data)
}

/// Reads and writes audio files. Nothing here touches the main thread's state.
enum AudioFile {
    static let extensions: Set<String> = ["mp3", "m4a", "flac", "ogg", "opus", "wma", "aif", "aiff", "wav"]

    struct Contents: Sendable {
        var tags = Tags()
        var cover: Data?
        var duration = 0.0
    }

    enum Problem: LocalizedError {
        case unwritable(String), nameTaken(String)
        var errorDescription: String? {
            switch self {
            case .unwritable(let name): "“\(name)” couldn’t be changed. It may be locked, damaged or no longer there."
            case .nameTaken(let name): "The details were saved, but the file kept its old name because “\(name)” already exists."
            }
        }
    }

    static func read(_ url: URL) -> Contents? {
        guard let file = TagFile.read(url) else { return nil }
        var contents = Contents(cover: file.cover, duration: file.duration)
        for field in Field.allCases { contents.tags[field] = file.properties[field.rawValue] ?? "" }
        return contents
    }

    /// Writes to a copy and swaps it in, so a crash or a full disk can't damage the song.
    static func write(_ url: URL, from old: Tags, to new: Tags, cover: CoverEdit) throws {
        var changes: [String: String] = [:]
        for field in Field.allCases where old[field] != new[field] { changes[field.rawValue] = new[field] }
        let picture: Data? = switch cover {
        case .keep: nil
        case .remove: Data()
        case .set(let data): data
        }
        guard !changes.isEmpty || picture != nil else { return }

        let files = FileManager.default
        guard files.isWritableFile(atPath: url.path) else { throw Problem.unwritable(url.lastPathComponent) }
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? files.removeItem(at: folder) }
        let copy = folder.appending(path: url.lastPathComponent)
        try files.copyItem(at: url, to: copy)
        guard TagFile.write(copy, properties: changes, cover: picture) else { throw Problem.unwritable(url.lastPathComponent) }
        _ = try files.replaceItemAt(url, withItemAt: copy)
    }

    static func rename(_ url: URL, to name: String) throws -> URL {
        let new = url.deletingLastPathComponent().appending(path: name)
        guard new.lastPathComponent != url.lastPathComponent else { return url }
        // "song" to "Song" is the same file on most Macs, so it isn't taken.
        let sameFile = name.compare(url.lastPathComponent, options: .caseInsensitive) == .orderedSame
        guard sameFile || !FileManager.default.fileExists(atPath: new.path) else { throw Problem.nameTaken(name) }
        try FileManager.default.moveItem(at: url, to: new)
        return new
    }
}

enum RenameStyle: String, CaseIterable, Sendable {
    case title, artistTitle, trackTitle, off

    var label: String {
        switch self {
        case .title: "Title"
        case .artistTitle: "Artist - Title"
        case .trackTitle: "01 Title"
        case .off: "Keep the current name"
        }
    }

    /// The new file name, or nil to keep the old one.
    func name(for tags: Tags, extension ext: String) -> String? {
        let title = tags[.title], artist = tags[.artist]
        guard self != .off, !title.isEmpty else { return nil }
        let base = switch self {
        case .artistTitle where !artist.isEmpty: "\(artist) - \(title)"
        case .trackTitle: (Int(tags[.track].prefix { $0.isNumber }).map { String(format: "%02d ", $0) } ?? "") + title
        default: title
        }
        var safe = base.replacing(/[\/:*?"<>|\\\x00-\x1f]/, with: "-").trimmingCharacters(in: .whitespaces)
        while safe.hasPrefix(".") { safe.removeFirst() }
        while safe.utf8.count > 200 { safe.removeLast() }  // file names stop at 255 bytes
        return safe.isEmpty ? nil : "\(safe).\(ext.lowercased())"
    }
}

/// "03. Artist - Song (Official Video)" to artist and title.
func guessTags(from fileName: String) -> (artist: String?, title: String) {
    var name = fileName.replacing("_", with: " ")
    name = name.replacing(/[\[(](?:official|lyrics?|audio|video|hd|hq|4k|m\/?v|visuali[sz]er)[^\])]*[\])]/.ignoresCase(), with: "")
    name = name.replacing(/\s*\[[\w-]{11}\]\s*$/, with: "")  // the video ID that downloaders add
    name = name.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
    let plain = name.replacing(/^\d{1,3}(?:\s*[.\-]\s*|\s+)(?=\S)/, with: "")
    if let match = plain.firstMatch(of: /^(.+?)\s+[-–—]\s+(.+)$/) { return (String(match.1), String(match.2)) }
    return (nil, plain)
}
