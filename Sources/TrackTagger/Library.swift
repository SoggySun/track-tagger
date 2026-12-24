import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class Track: Identifiable {
    nonisolated let id = UUID()
    let duration: Double
    fileprivate(set) var url: URL
    fileprivate(set) var saved: Tags
    var tags: Tags
    fileprivate(set) var cover = CoverEdit.keep
    fileprivate(set) var thumbnail: CGImage?
    fileprivate(set) var palette: [Color] = []
    /// Changes whenever the picture does, so views know when to load it again.
    fileprivate(set) var coverVersion = 0
    fileprivate var savedThumbnail: CGImage?

    init(url: URL, contents: AudioFile.Contents, thumbnail: CGImage?) {
        self.url = url
        duration = contents.duration
        saved = contents.tags
        tags = contents.tags
        savedThumbnail = thumbnail
        show(thumbnail)
    }

    var isChanged: Bool { tags != saved || cover != .keep }
    var hasCover: Bool { thumbnail != nil }
    var fileName: String { url.deletingPathExtension().lastPathComponent }
    var displayTitle: String { tags[.title].isEmpty ? fileName : tags[.title] }

    fileprivate func show(_ picture: CGImage?) {
        thumbnail = picture
        palette = picture.flatMap(Cover.palette) ?? Cover.sleeve(fileName)
        coverVersion += 1
    }

    fileprivate func set(cover data: Data?) {
        cover = data.map(CoverEdit.set) ?? (savedThumbnail == nil ? .keep : .remove)
        show(data.flatMap { Cover.image($0, fitting: 160) })
    }

    fileprivate func revert() {
        tags = saved
        guard cover != .keep else { return }
        cover = .keep
        show(savedThumbnail)
    }

    fileprivate func didSave(_ tags: Tags, _ cover: CoverEdit) {
        if self.tags.trimmed == tags { self.tags = tags }
        saved = tags
        if self.cover == cover { self.cover = .keep; savedThumbnail = thumbnail }
    }

    /// The picture's bytes: the new one, or the one in the file.
    func coverData() async -> Data? {
        switch cover {
        case .set(let data): return data
        case .remove: return nil
        case .keep:
            guard hasCover else { return nil }
            let url = url
            return await Task.detached { AudioFile.read(url)?.cover }.value
        }
    }
}

@MainActor @Observable
final class Library {
    static let shared = Library()

    private(set) var tracks: [Track] = []
    var selection: Set<Track.ID> = []
    private(set) var isBusy = false
    /// Shown as an alert.
    var message: String?
    var rename = RenameStyle(rawValue: UserDefaults.standard.string(forKey: "rename") ?? "") ?? .title {
        didSet { UserDefaults.standard.set(rename.rawValue, forKey: "rename") }
    }

    var selected: [Track] { tracks.filter { selection.contains($0.id) } }
    var changed: [Track] { tracks.filter(\.isChanged) }

    // MARK: Files

    /// A picture becomes the cover of the selected songs, everything else is added to the list.
    func open(_ urls: [URL]) {
        let pictures = urls.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }
        if let picture = pictures.first, !selection.isEmpty { setCover((try? Data(contentsOf: picture)) ?? Data(), for: selected) }
        let songs = urls.filter { !pictures.contains($0) }
        if !songs.isEmpty { Task { await add(songs) } }
    }

    func add(_ urls: [URL]) async {
        isBusy = true
        defer { isBusy = false }
        let known = Set(tracks.map(\.url.standardizedFileURL))
        // In slices, so a big folder appears bit by bit and only a few files are in memory at once.
        let files = await Task.detached { Self.audioFiles(in: urls).filter { !known.contains($0.standardizedFileURL) } }.value
        var unreadable: [String] = [], first: Track?
        for start in stride(from: 0, to: files.count, by: 16) {
            let slice = files[start..<min(start + 16, files.count)]
            let read = await withTaskGroup(of: (URL, AudioFile.Contents?, CGImage?).self) { group in
                for url in slice {
                    group.addTask {
                        var contents = AudioFile.read(url)
                        let picture = contents?.cover.flatMap { Cover.image($0, fitting: 160) }
                        contents?.cover = nil
                        return (url, contents, picture)
                    }
                }
                return await group.reduce(into: [URL: (AudioFile.Contents?, CGImage?)]()) { $0[$1.0] = ($1.1, $1.2) }
            }
            for url in slice where !tracks.contains(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
                guard let (contents, picture) = read[url], let contents else { unreadable.append(url.lastPathComponent); continue }
                let track = Track(url: url, contents: contents, thumbnail: picture)
                tracks.append(track)
                if first == nil { first = track }
            }
        }
        if let first { selection = [first.id] }
        if !unreadable.isEmpty {
            message = "Track Tagger couldn’t read \(unreadable.prefix(5).map { "“\($0)”" }.formatted())\(unreadable.count > 5 ? " and \(unreadable.count - 5) more" : "")."
        } else if files.isEmpty, known.isEmpty {
            message = "There are no songs in there that Track Tagger can open. It reads MP3, M4A, FLAC, OGG, Opus, WMA, AIFF and WAV."
        }
    }

    nonisolated private static func audioFiles(in urls: [URL]) -> [URL] {
        urls.flatMap { url -> [URL] in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return [url] }
            let found = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
            return (found?.allObjects as? [URL] ?? []).sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }.filter { AudioFile.extensions.contains($0.pathExtension.lowercased()) }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = AudioFile.extensions.compactMap { UTType(filenameExtension: $0) }
        panel.message = "Choose songs, or folders of songs."
        if panel.runModal() == .OK { open(panel.urls) }
    }

    /// Only takes them off the list. The files stay where they are.
    func remove(_ gone: Set<Track.ID>) {
        let index = tracks.firstIndex { gone.contains($0.id) } ?? 0
        tracks.removeAll { gone.contains($0.id) }
        selection.subtract(gone)
        if selection.isEmpty, !tracks.isEmpty { selection = [tracks[min(index, tracks.count - 1)].id] }
    }

    func move(from: IndexSet, to: Int) { tracks.move(fromOffsets: from, toOffset: to) }

    func selectNext(_ step: Int) {
        guard !tracks.isEmpty else { return }
        let now = tracks.firstIndex { selection.contains($0.id) } ?? (step > 0 ? -1 : tracks.count)
        selection = [tracks[min(max(now + step, 0), tracks.count - 1)].id]
    }

    // MARK: Editing

    func setCover(_ data: Data?, for targets: [Track], square: Bool = false) {
        guard let data else { return targets.forEach { $0.set(cover: nil) } }
        guard let picture = Cover.prepare(data, square: square) else { return message = "That isn’t a picture Track Tagger can use." }
        targets.forEach { $0.set(cover: picture) }
    }

    func chooseCover(for targets: [Track]) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose a cover."
        if panel.runModal() == .OK, let url = panel.url { setCover((try? Data(contentsOf: url)) ?? Data(), for: targets) }
    }

    func pasteCover(for targets: [Track]) {
        let board = NSPasteboard.general
        if let url = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first,
           let data = try? Data(contentsOf: url) {
            setCover(data, for: targets)
        } else if let data = board.data(forType: .png) ?? board.data(forType: .tiff) {
            setCover(data, for: targets)
        } else {
            message = "There’s no picture on the clipboard. Copy one first."
        }
    }

    func squareCover(of targets: [Track]) async {
        for track in targets { if let data = await track.coverData() { setCover(data, for: [track], square: true) } }
    }

    func fillFromFileName(_ targets: [Track]) {
        for track in targets {
            let guess = guessTags(from: track.fileName)
            track.tags[.title] = guess.title
            if let artist = guess.artist { track.tags[.artist] = artist }
        }
    }

    /// Album, album artist, year, genre and cover of one song, on every other song in the list.
    func copyAlbumToAll(from track: Track) async {
        let picture = await track.coverData()
        for other in tracks where other !== track {
            for field in Field.ofAlbum { other.tags[field] = track.tags[field] }
            if let picture { other.set(cover: picture) }
        }
    }

    func numberInOrder() {
        for (index, track) in tracks.enumerated() { track.tags[.track] = "\(index + 1)/\(tracks.count)" }
    }

    func revert(_ targets: [Track]) { targets.forEach { $0.revert() } }

    // MARK: Saving

    /// Returns true if everything was saved.
    @discardableResult
    func save() async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        var problems: [String] = []
        for track in changed {
            let old = track.saved, new = track.tags.trimmed, cover = track.cover, url = track.url
            do {
                try await Task.detached { try AudioFile.write(url, from: old, to: new, cover: cover) }.value
                track.didSave(new, cover)
                if let name = rename.name(for: new, extension: url.pathExtension) { track.url = try AudioFile.rename(url, to: name) }
            } catch {
                problems.append(error.localizedDescription)
            }
        }
        if !problems.isEmpty { message = problems.prefix(5).joined(separator: "\n\n") + (problems.count > 5 ? "\n\nAnd \(problems.count - 5) more." : "") }
        return changed.isEmpty
    }
}
