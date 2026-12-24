<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Track Tagger app icon: two letters T that are also two music notes">
</p>

<h1 align="center">Track Tagger</h1>

<p align="center">
  <b>Give your songs their names back.</b><br>
  Fix the title, artist, album and cover of audio files before you upload them.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-444?logo=apple" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white" alt="Swift and SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-444" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://soggysun.github.io/track-tagger/">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#install">Install</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#limitations">Limitations</a>
</p>

![A song open in Track Tagger: its cover with a record sliding out, a large title, and tiles for album, genre, year and track](docs/hero.webp)

Downloaded songs often arrive as `Neon Orchard - Static Bloom [Official Video].flac`, with no artist, no album and no cover. Upload them to YouTube Music like that and they stay that way.

Drop them on Track Tagger instead. Type what's missing, add a cover, and save. The file gets the song's name too.

## Features

- **Edit the details that matter:** title, artist, album, album artist, genre, year, track and disc.
- **Set the cover** by dropping a picture, choosing a file or pasting one. Track Tagger can also crop it to a square.
- **Fill in from the file name.** One click reads the title and artist, and leaves out things like "Official Video" and video IDs.
- **Rename the file when you save:** by title, by artist and title, by track number and title, or not at all. You see the new name before it happens.
- **Do a whole album at once.** Select several songs to change what they share, copy one song's album details to the rest, and number them in order.
- **Listen while you work.** The record slides out of its sleeve and spins.
- **MP3, M4A, FLAC, OGG, Opus, WMA, AIFF and WAV.**
- **Nothing leaves your Mac.** There's no network code, no account and no tracking.

| A fresh download, filled in from its file name | Two songs from the same album |
|---|---|
| ![A download with its old file name crossed out next to the new one](docs/before.webp) | ![Two selected songs with the details they share](docs/album.webp) |

## Install

You need macOS 15 or later, on Apple Silicon or Intel. The glass controls appear on macOS 26 and later.

1. Download [Track-Tagger.dmg](https://github.com/SoggySun/track-tagger/releases/latest/download/Track-Tagger.dmg) and open it.
2. Double-click Track Tagger in the window and choose **Install**. It copies itself to Applications, opens from there, and moves the disk image to the Trash. Or drag it onto the Applications folder yourself.
3. macOS blocks the first launch, because the app isn't notarized by Apple. Go to System Settings › Privacy & Security, scroll down and click **Open Anyway**.

<p align="center">
  <img src="docs/install.png" width="660" alt="The install window: Track Tagger on the left, the Applications folder on the right, and a dashed trail with a pointer between them, above a record">
</p>

If the disk image is in Downloads, macOS may ask whether Track Tagger can access that folder. It's only for moving the disk image to the Trash, and you can say no.

### Build it yourself

If you'd rather not run a download, this builds the app and puts it in Applications. It needs [Xcode 26](https://developer.apple.com/xcode/) or later.

```bash
git clone https://github.com/SoggySun/track-tagger.git && cd track-tagger && ./build.sh --install
```

## Shortcuts

| | |
|---|---|
| ⌘O | Add songs or folders |
| ⌘S | Save every changed song |
| ⌘G | Fill in from the file name |
| ⌘K | Choose a cover |
| ⇧⌘V | Paste a cover |
| ⌘P | Play or pause |
| ⌘↑ ⌘↓ | Previous or next song |
| ⌘R | Show in Finder |
| ⌘⌫ | Remove from the list (the file stays) |

## How it works

Track Tagger is written in SwiftUI. [TagLib](https://taglib.org) reads and writes the tags, through [CXXTagLib](https://github.com/sbooth/CXXTagLib). The sound itself is never re-encoded.

Each save goes to a copy first, and the copy replaces your file only once it's complete. If something goes wrong halfway, your song is untouched. Renaming never overwrites another file.

The background is a gradient made once from the cover's colors, and the spinning record is drawn by Core Animation. While a song plays, the app uses about 2% of one processor core and 100 MB of memory on an Apple Silicon Mac.

## Limitations

- **It doesn't look songs up.** You type the details, or it takes them from the file name.
- **It doesn't upload.** Once your files are ready, add them on [music.youtube.com](https://music.youtube.com) with **Upload music**.
- **OGG, Opus and WMA files can be tagged,** but whether they play depends on your version of macOS.
- It doesn't edit lyrics or composer. If a file has them, they stay in it.

## Uninstall

Quit Track Tagger and move it to the Trash.

## Contributing

[Bug reports](https://github.com/SoggySun/track-tagger/issues), ideas and pull requests are welcome. For a bug, please include your macOS version and the kind of file. `swift test` runs the tests, `./build.sh --dmg` makes the disk image, and [`installer/window.swift`](installer/window.swift) draws its window.

If Track Tagger tidied up your library, a star helps other people find it.

## License

[MIT](LICENSE). TagLib is included under the [Mozilla Public License 1.1](https://www.mozilla.org/en-US/MPL/1.1/). The songs, artists and covers in the pictures are made up. Mac and macOS are trademarks of Apple Inc., and YouTube Music is a trademark of Google LLC. This project isn't affiliated with either.
