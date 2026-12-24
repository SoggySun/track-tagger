import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(Library.self) private var library
    @State private var isTargeted = false
    @State private var columns = NavigationSplitViewVisibility.all

    var body: some View {
        @Bindable var library = library
        Group {
            if library.tracks.isEmpty {
                EmptyLibrary(isTargeted: isTargeted)
            } else {
                NavigationSplitView(columnVisibility: $columns) {
                    Sidebar().navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 400)
                } detail: {
                    if library.selected.isEmpty {
                        ContentUnavailableView("No Song Selected", systemImage: "music.note", description: Text("Choose one from the list."))
                    } else {
                        Editor(tracks: library.selected)
                    }
                }
            }
        }
        .frame(minWidth: 860, minHeight: 600)
        .toolbar { toolbar }
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .dropDestination(for: URL.self) { urls, _ in
            library.open(urls)
            return true
        } isTargeted: { isTargeted = $0 }
        .alert("Something needs your attention", isPresented: Binding { library.message != nil } set: { if !$0 { library.message = nil } }) {
        } message: { Text(library.message ?? "") }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if !library.tracks.isEmpty {
            ToolbarItem(placement: .primaryAction) { Spacer() }.withoutGlass
            ToolbarItem(placement: .primaryAction) {
                Button("Add Songs", systemImage: "plus") { library.chooseFiles() }.help("Add songs or folders (⌘O)")
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Album", systemImage: "square.stack") {
                    Button("Copy Album Details to All Songs") { if let track = library.selected.first { Task { await library.copyAlbumToAll(from: track) } } }
                        .disabled(library.selection.count != 1 || library.tracks.count < 2)
                    Button("Number Songs in This Order") { library.numberInOrder() }
                }.help("Work on the whole list").accessibilityLabel("Whole list")
            }
        }
    }
}

private extension ToolbarContent {
    @ToolbarContentBuilder var withoutGlass: some ToolbarContent {
        if #available(macOS 26, *) { sharedBackgroundVisibility(.hidden) } else { self }
    }
}

struct EmptyLibrary: View {
    let isTargeted: Bool
    @Environment(Library.self) private var library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            sleeves
            Spacer()
            HStack(alignment: .bottom) {
                Text(isTargeted ? "Let go." : "Drop your\nsongs here.")
                    .font(.system(size: 76, weight: .heavy)).fontWidth(.expanded).tracking(-2).lineSpacing(-14)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 24)
                VStack(alignment: .leading, spacing: 16) {
                    Text("Give them a title, an artist and a cover before you upload them. MP3, M4A, FLAC, OGG, Opus, WMA, AIFF or WAV.")
                        .font(.title3).frame(width: 270, alignment: .leading)
                    Button { library.chooseFiles() } label: { Text("Choose Songs").fontWeight(.semibold).padding(.horizontal, 10).padding(.vertical, 4) }
                        .controlSize(.extraLarge).modifier(GlassButton())
                }
                .padding(.bottom, 10)
            }
        }
        .foregroundStyle(.white)
        .padding(44)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Backdrop(palette: Self.dusk, isPlain: true) }
        .environment(\.colorScheme, .dark)
    }

    private static let dusk: [Color] = [
        Color(red: 1, green: 0.62, blue: 0.24), Color(red: 1, green: 0.47, blue: 0.2), Color(red: 0.98, green: 0.38, blue: 0.3),
        Color(red: 0.95, green: 0.3, blue: 0.16), Color(red: 0.9, green: 0.22, blue: 0.22), Color(red: 0.72, green: 0.15, blue: 0.38),
        Color(red: 0.62, green: 0.1, blue: 0.24), Color(red: 0.36, green: 0.07, blue: 0.3), Color(red: 0.16, green: 0.05, blue: 0.24),
    ]

    /// Blank record sleeves that fan out when songs are over the window.
    private var sleeves: some View {
        ZStack {
            ForEach([-2, 2, -1, 1, 0], id: \.self) { place in
                let away = Double(abs(place))
                CoverImage(picture: nil, palette: place == 0 ? Array(Self.dusk[0..<4] + Self.dusk[0..<5]) : Cover.sleeve([3, 1, 0, 2, 4][place + 2]), corner: 18)
                    .frame(width: 210, height: 210)
                    .shadow(color: .black.opacity(0.3), radius: 24, y: 14)
                    .scaleEffect(1 - away * 0.12)
                    .rotationEffect(.degrees(Double(place) * (isTargeted ? 9 : 5)))
                    .offset(x: Double(place) * (isTargeted ? 158 : 112), y: away * away * (isTargeted ? 16 : 8))
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.35), value: isTargeted)
        .accessibilityHidden(true)
    }
}

/// The logo: two T's that are also a pair of notes. Same measures as Resources/logo.svg.
struct Mark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in [0.0, 114] {
            let head = CGPath(ellipseIn: CGRect(x: -33, y: -25, width: 66, height: 50), transform: nil)
            var turn = CGAffineTransform(translationX: x + 33.88, y: 152).rotated(by: -20 * .pi / 180)
            var note = CGPath(roundedRect: CGRect(x: x, y: 0, width: 100, height: 36), cornerWidth: 8, cornerHeight: 8, transform: nil)
            note = note.union(CGPath(rect: CGRect(x: x + 34, y: 18, width: 32, height: 129), transform: nil))
            path.addPath(Path(note.union(head.copy(using: &turn)!)))
        }
        let scale = min(rect.width / 214, rect.height / 178)
        return path.applying(CGAffineTransform(translationX: rect.midX - 107 * scale, y: rect.midY - 89 * scale).scaledBy(x: scale, y: scale))
    }
}

struct Sidebar: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player

    var body: some View {
        @Bindable var library = library
        List(selection: $library.selection) {
            ForEach(library.tracks) { TrackRow(track: $0) }
                .onMove(perform: library.move)
        }
        .contextMenu(forSelectionType: Track.ID.self) { ids in
            let targets = library.tracks.filter { ids.contains($0.id) }
            if !targets.isEmpty {
                Button("Fill In from File Name") { library.fillFromFileName(targets) }
                Button("Revert Changes") { library.revert(targets) }.disabled(!targets.contains(where: \.isChanged))
                Divider()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(targets.map(\.url)) }
                Button("Remove from List") { library.remove(ids) }
            }
        } primaryAction: { ids in
            if let track = library.tracks.first(where: { ids.contains($0.id) }) { player.toggle(track) }
        }
        .onDeleteCommand { library.remove(library.selection) }
        .onKeyPress(.space) {
            if let track = library.selected.first { player.toggle(track) }
            return .handled
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text(library.tracks.count == 1 ? "1 song" : "\(library.tracks.count) songs")
                Spacer()
                if library.isBusy { ProgressView().controlSize(.small) }
            }
            .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 9)
        }
    }
}

struct TrackRow: View {
    let track: Track
    @Environment(Player.self) private var player

    var body: some View {
        HStack(spacing: 10) {
            CoverImage(picture: track.thumbnail, palette: track.palette, corner: 8)
                .frame(width: 44, height: 44)
                .overlay {
                    if player.track === track {
                        RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.45))
                        Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill").font(.caption).foregroundStyle(.white)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(track.displayTitle).fontWeight(.semibold).lineLimit(1)
                Text(track.tags[.artist].isEmpty ? "No artist" : track.tags[.artist]).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if track.isChanged { Circle().fill(.tint).frame(width: 7, height: 7).help("Not saved yet") }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityValue(track.isChanged ? "Not saved yet" : "")
    }
}

struct CoverImage: View {
    let picture: CGImage?
    let palette: [Color]
    var corner = 18.0

    var body: some View {
        ZStack {
            if let picture {
                Color.clear.overlay { Image(decorative: picture, scale: 1).resizable().interpolation(.high).scaledToFill() }
            } else {
                LinearGradient(colors: [palette[0], palette[8]], startPoint: .topLeading, endPoint: .bottomTrailing)
                GeometryReader { space in
                    Mark().fill(.white.opacity(0.92)).frame(width: space.size.width * 0.46, height: space.size.height * 0.46)
                        .frame(width: space.size.width, height: space.size.height)
                }
            }
        }
        .clipShape(.rect(cornerRadius: corner, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(.white.opacity(0.16)) }
    }
}

/// The cover's colours, over the whole window. It's drawn once per song, so it costs nothing while you type.
struct Backdrop: View {
    let palette: [Color]
    var isPlain = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        MeshGradient(width: 3, height: 3, points: [[0, 0], [0.55, 0], [1, 0], [0, 0.45], [0.42, 0.58], [1, 0.4], [0, 1], [0.6, 1], [1, 1]], colors: palette)
            .overlay { if !isPlain { scheme == .dark ? Color.black.opacity(0.48) : Color.white.opacity(0.62) } }
            .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: palette)
            .ignoresSafeArea()
    }
}
