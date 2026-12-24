import XCTest
@testable import TrackTagger

final class TagTests: XCTestCase {
    private var folder: URL!
    private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// One second of silence in each format this Mac can make.
    private func samples() throws -> [URL] {
        let mp3 = folder.appending(path: "a.mp3")
        try Data((0..<40).flatMap { _ in [0xFF, 0xFB, 0x90, 0x00] + [UInt8](repeating: 0, count: 413) }).write(to: mp3)
        var wav = Data("RIFF".utf8) + bytes(36 + 88200) + Data("WAVEfmt ".utf8) + bytes(16) + Data([1, 0, 1, 0])
        wav += bytes(44100) + bytes(88200) + Data([2, 0, 16, 0]) + Data("data".utf8) + bytes(88200) + Data(count: 88200)
        let source = folder.appending(path: "b.wav")
        try wav.write(to: source)
        var made = [mp3, source]
        for (name, type, codec) in [("c.m4a", "m4af", "aac"), ("d.flac", "flac", "flac"), ("e.aiff", "AIFF", "BEI16")] {
            let url = folder.appending(path: name), convert = Process()
            convert.executableURL = URL(filePath: "/usr/bin/afconvert")
            convert.arguments = ["-f", type, "-d", codec, source.path, url.path]
            convert.standardError = FileHandle.nullDevice
            try convert.run()
            convert.waitUntilExit()
            XCTAssertEqual(convert.terminationStatus, 0, name)
            made.append(url)
        }
        // macOS can't write these, so they're only tested where ffmpeg is installed.
        if let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first(where: FileManager.default.isExecutableFile) {
            for name in ["f.opus", "g.ogg", "h.wma"] {
                let url = folder.appending(path: name), convert = Process()
                convert.executableURL = URL(filePath: ffmpeg)
                convert.arguments = ["-v", "error", "-i", source.path] + (name == "g.ogg" ? ["-ac", "2", "-c:a", "vorbis", "-strict", "-2"] : []) + [url.path]
                try convert.run()
                convert.waitUntilExit()
                XCTAssertEqual(convert.terminationStatus, 0, name)
                made.append(url)
            }
        }
        return made
    }
    private func bytes(_ n: UInt32) -> Data { withUnsafeBytes(of: n.littleEndian) { Data($0) } }

    func testEveryFormatKeepsWhatItIsGiven() throws {
        for url in try samples() {
            var tags = Tags()
            for (field, value) in [(Field.title, "Änderung 夜 🎧"), (.artist, "Ärtist"), (.album, "Album"), (.albumArtist, "Various"),
                                   (.year, "2024"), (.genre, "Pop"), (.track, "3/12"), (.disc, "1/2")] { tags[field] = value }
            try AudioFile.write(url, from: Tags(), to: tags, cover: .set(png))
            var read = try XCTUnwrap(AudioFile.read(url), url.lastPathComponent)
            for field in Field.allCases { XCTAssertEqual(read.tags[field], tags[field], "\(url.lastPathComponent) \(field)") }
            XCTAssertEqual(read.cover, png, url.lastPathComponent)
            XCTAssertGreaterThan(read.duration, 0.9, url.lastPathComponent)

            // Clear one, remove the cover, and the rest stays.
            var fewer = tags
            fewer[.genre] = ""
            try AudioFile.write(url, from: tags, to: fewer, cover: .remove)
            read = try XCTUnwrap(AudioFile.read(url))
            XCTAssertEqual(read.tags, fewer, url.lastPathComponent)
            XCTAssertNil(read.cover, url.lastPathComponent)
        }
    }

    func testLockedAndBrokenFilesAreLeftAlone() throws {
        let text = folder.appending(path: "not-audio.flac")
        try Data("hello".utf8).write(to: text)
        var tags = Tags()
        tags[.title] = "X"
        XCTAssertThrowsError(try AudioFile.write(text, from: Tags(), to: tags, cover: .keep))
        XCTAssertEqual(try Data(contentsOf: text), Data("hello".utf8))
    }

    func testRename() throws {
        let one = folder.appending(path: "one.mp3"), two = folder.appending(path: "Two.mp3")
        try Data([1]).write(to: one)
        try Data([2]).write(to: two)
        XCTAssertThrowsError(try AudioFile.rename(one, to: "Two.mp3"))
        XCTAssertEqual(try AudioFile.rename(one, to: "One.mp3").lastPathComponent, "One.mp3")
        XCTAssertEqual(try Set(FileManager.default.contentsOfDirectory(atPath: folder.path)), ["One.mp3", "Two.mp3"])
    }

    /// Open, edit the whole list, save, and open again.
    @MainActor func testLibrary() async throws {
        let songs = Array(try samples().prefix(4)), library = Library()
        library.rename = .title
        await library.add(songs + [folder])  // the folder holds the same songs: none may show up twice
        XCTAssertEqual(library.tracks.count, Set(library.tracks.map(\.url.lastPathComponent)).count)
        library.remove(Set(library.tracks.dropFirst(4).map(\.id)))
        let tracks = library.tracks
        XCTAssertEqual(tracks.count, 4)
        XCTAssertTrue(library.changed.isEmpty)

        tracks[0].tags[.album] = "Night"
        library.setCover(png, for: [tracks[0]])
        await library.copyAlbumToAll(from: tracks[0])
        library.numberInOrder()
        for (index, track) in tracks.enumerated() { track.tags[.title] = "Song \(index)" }
        // Someone else's file already has the name that the last song wants.
        let taken = folder.appending(path: "Song 3.\(tracks[3].url.pathExtension)")
        try Data("mine".utf8).write(to: taken)
        let allSaved = await library.save()
        XCTAssertTrue(allSaved)
        XCTAssertNotNil(library.message)
        XCTAssertEqual(try Data(contentsOf: taken), Data("mine".utf8))
        XCTAssertEqual(tracks[0].url.lastPathComponent, "Song 0.mp3")

        for (index, track) in tracks.enumerated() {
            let file = try XCTUnwrap(AudioFile.read(track.url))
            XCTAssertEqual(file.tags[.album], "Night")
            XCTAssertEqual(file.tags[.track], "\(index + 1)/4")
            XCTAssertNotNil(file.cover)
        }
        library.setCover(nil, for: [tracks[1]])
        tracks[1].tags[.title] = "Oops"
        library.revert([tracks[1]])
        XCTAssertFalse(tracks[1].isChanged)
        XCTAssertTrue(tracks[1].hasCover)
    }

    func testFileNames() {
        var tags = Tags()
        XCTAssertNil(RenameStyle.title.name(for: tags, extension: "mp3"))
        tags[.title] = "AC/DC: Live?"
        XCTAssertEqual(RenameStyle.artistTitle.name(for: tags, extension: "MP3"), "AC-DC- Live-.mp3")
        tags[.artist] = "Me"
        tags[.track] = "3/12"
        XCTAssertEqual(RenameStyle.artistTitle.name(for: tags, extension: "mp3"), "Me - AC-DC- Live-.mp3")
        XCTAssertEqual(RenameStyle.trackTitle.name(for: tags, extension: "mp3"), "03 AC-DC- Live-.mp3")
        XCTAssertNil(RenameStyle.off.name(for: tags, extension: "mp3"))
        tags[.title] = "...hidden"
        XCTAssertEqual(RenameStyle.title.name(for: tags, extension: "mp3"), "hidden.mp3")
    }

    func testGuess() {
        for (name, artist, title) in [("Some Artist - Cool Song (Official Audio)", "Some Artist", "Cool Song"), ("03. Me - Song_Name", "Me", "Song Name"),
                                      ("07 Just a Title", nil, "Just a Title"), ("Band – Tune [dQw4w9WgXcQ]", "Band", "Tune"),
                                      ("1999", nil, "1999"), ("Song (Live)", nil, "Song (Live)")] as [(String, String?, String)] {
            let guess = guessTags(from: name)
            XCTAssertEqual(guess.artist, artist, name)
            XCTAssertEqual(guess.title, title, name)
        }
    }
}
