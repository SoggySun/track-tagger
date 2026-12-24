import SwiftUI
import UniformTypeIdentifiers

/// The details of one song, or what several songs share.
struct Editor: View {
    let tracks: [Track]
    @Environment(Library.self) private var library
    @FocusState private var focus: Field?
    /// The cover takes the space that the window has left.
    @State private var coverSide = 230.0

    private var one: Track? { tracks.count == 1 ? tracks[0] : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                tiles
            }
            .padding(.horizontal, 36).padding(.top, 12).padding(.bottom, 8)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { bottomBar }
        // 380 is everything below the cover: tiles, gaps and the bar with Save.
        .onGeometryChange(for: Double.self) { min($0.size.height - 380, $0.size.width * 0.4, 380) } action: { coverSide = max($0.rounded(), 230) }
        .background { Backdrop(palette: tracks[0].palette) }
        .navigationTitle(one?.displayTitle ?? "\(tracks.count) Songs")
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 0) {
            CoverEditor(tracks: tracks, side: coverSide)
            VStack(alignment: .leading, spacing: 6) {
                if let one, one.tags[.title].isEmpty {
                    Button { library.fillFromFileName([one]) } label: { Label("Fill In from File Name", systemImage: "wand.and.sparkles").padding(.vertical, 2) }
                        .modifier(GlassButton()).padding(.bottom, 8)
                }
                if let one {
                    let length = one.tags[.title].isEmpty ? guessTags(from: one.fileName).title.count : one.tags[.title].count
                    field(.title, prompt: guessTags(from: one.fileName).title, wraps: true)
                        .font(.system(size: length > 34 ? 30 : length > 16 ? 40 : 54, weight: .heavy)).fontWidth(.expanded).tracking(-1)
                } else {
                    Text("\(tracks.count) songs").font(.system(size: 54, weight: .heavy)).fontWidth(.expanded).tracking(-1)
                }
                field(.artist, prompt: "Artist").font(.system(size: 24, weight: .medium)).opacity(0.75)
            }
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tiles: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) { tile(.album); tile(.albumArtist) }
            HStack(spacing: 10) {
                tile(.genre)
                HStack(spacing: 10) {
                    tile(.year)
                    if one != nil { tile(.track, prompt: "1/12") }
                    tile(.disc, prompt: "1/1")
                }
            }
            fileName
        }
    }

    private func tile(_ field: Field, prompt: String = "") -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(field.label).font(.callout.weight(.medium)).opacity(0.6).accessibilityHidden(true)
            self.field(field, prompt: prompt).font(.title2.weight(.semibold))
        }
        .modifier(Tile(isFocused: focus == field))
        .onTapGesture { focus = field }
    }

    /// The name before and after saving.
    private var fileName: some View {
        @Bindable var library = library
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("File name").font(.callout.weight(.medium)).opacity(0.6)
                if let one {
                    let old = one.url.lastPathComponent
                    let new = library.rename.name(for: one.tags.trimmed, extension: one.url.pathExtension) ?? old
                    HStack(spacing: 10) {
                        if new != old {
                            Text(old).strikethrough().opacity(0.5).layoutPriority(-1)
                            Image(systemName: "arrow.right").opacity(0.6).accessibilityLabel("becomes")
                        }
                        Text(new).fontWeight(.semibold)
                    }
                    .font(.title3).lineLimit(1).truncationMode(.middle)
                } else {
                    Text(library.rename == .off ? "Stays as it is" : "Changes when you save").font(.title3.weight(.semibold))
                }
            }
            Spacer(minLength: 0)
            Picker("Name files by", selection: $library.rename) {
                ForEach(RenameStyle.allCases, id: \.self) { Text($0.label) }
            }
            .labelsHidden().fixedSize().controlSize(.large)
        }
        .modifier(Tile())
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if let one { PlayerBar(track: one) } else { Spacer() }
            let count = library.changed.count
            Button { Task { await library.save() } } label: {
                Text(library.isBusy ? "Saving…" : count > 1 ? "Save \(count) Songs" : count == 1 ? "Save" : "Saved")
                    .font(.title3.weight(.semibold)).padding(.horizontal, 14).frame(height: 34)
            }
            .buttonBorderShape(.capsule)
            .modifier(GlassButton(isProminent: count > 0))
            .disabled(count == 0 || library.isBusy)
            .help("Save every change (⌘S)")
        }
        .padding(.horizontal, 36).padding(.bottom, 22).padding(.top, 8)
        .frame(maxWidth: 980)
    }

    private func field(_ field: Field, prompt: String = "", wraps: Bool = false) -> some View {
        let shared = Set(tracks.map { $0.tags[field] })
        return TextField(field.label, text: Binding { shared.count == 1 ? shared.first! : "" } set: { new in
            // Leaving a field with several values untouched must not clear them.
            guard shared.count == 1 || !new.isEmpty else { return }
            let line = new.replacing(/[\r\n]+/, with: " ")
            tracks.forEach { $0.tags[field] = line }
        }, prompt: Text(shared.count > 1 ? "Several values" : prompt).foregroundStyle(.primary.opacity(0.3)), axis: wraps ? .vertical : .horizontal)
        .lineLimit(wraps ? 1...3 : 1...1)
        .textFieldStyle(.plain)
        .labelsHidden()
        .focused($focus, equals: field)
        .onSubmit { focus = nil }
        .accessibilityLabel(field.label)
        .id("\(field) \(tracks.map(\.id))")  // a new song starts a new undo history
    }
}

struct CoverEditor: View {
    let tracks: [Track]
    let side: Double
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picture: CGImage?
    @State private var isTargeted = false
    @State private var isHovered = false

    private var hasCover: Bool { tracks.contains(where: \.hasCover) }
    private var isMixed: Bool { tracks.count > 1 && Set(tracks.map { $0.thumbnail.map(ObjectIdentifier.init) }).count > 1 }
    private var isPlaying: Bool { tracks.count == 1 && player.track === tracks[0] && player.isPlaying }

    var body: some View {
        ZStack(alignment: .leading) {
            // The record comes out of its sleeve while the song plays.
            if tracks.count == 1 {
                Record(label: tracks[0].thumbnail, isSpinning: isPlaying && !reduceMotion)
                    .frame(width: side * 0.94, height: side * 0.94)
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                    .offset(x: isPlaying ? side * 0.42 : side * 0.16)
                    .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.2), value: isPlaying)
                    .accessibilityHidden(true)
            }
            Button { library.chooseCover(for: tracks) } label: { cover }
                .buttonStyle(.plain)
                .contextMenu { actions }
                .onDrop(of: [.fileURL, .image], isTargeted: $isTargeted, perform: receive)
                .accessibilityLabel(hasCover ? "Cover. Click to change it" : "No cover. Click to choose one")
                .overlay(alignment: .bottom) { controls.padding(12) }
        }
        .frame(width: side)
        .padding(.trailing, tracks.count == 1 ? (isPlaying ? side * 0.36 + 28 : side * 0.1 + 28) : 32)
        .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.2), value: isPlaying)
        .onHover { isHovered = $0 }
        .task(id: tracks.map { "\($0.id)\($0.coverVersion)" }) {
            let first = tracks[0]
            picture = first.thumbnail  // at once, then sharp
            guard !isMixed, let data = await first.coverData() else { return }
            let sharp = await Task.detached { Cover.image(data, fitting: 640) }.value
            if !Task.isCancelled { picture = sharp }
        }
    }

    /// Always there without a cover, on hover with one.
    private var controls: some View {
        HStack(spacing: 8) {
            Button { library.chooseCover(for: tracks) } label: { Text(hasCover ? "Change" : "Add Cover").fontWeight(.semibold).padding(.vertical, 2) }
            Button { library.pasteCover(for: tracks) } label: { Image(systemName: "doc.on.clipboard").padding(.vertical, 2) }
                .help("Paste a picture (⇧⌘V)").accessibilityLabel("Paste cover")
            Menu { actions } label: { Image(systemName: "ellipsis").padding(.vertical, 2) }
                .menuIndicator(.hidden).fixedSize().accessibilityLabel("More for the cover")
        }
        .buttonBorderShape(.capsule)
        .modifier(GlassButton())
        .opacity(isHovered || !hasCover ? 1 : 0)
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }

    private var cover: some View {
        ZStack {
            if isMixed {
                ForEach(Array(tracks.prefix(3).enumerated().reversed()), id: \.element.id) { index, track in
                    CoverImage(picture: track.thumbnail, palette: track.palette)
                        .frame(width: side * 0.8, height: side * 0.8)
                        .offset(x: Double(index - 1) * side * 0.1, y: Double(1 - index) * side * 0.1)
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
                }
            } else {
                CoverImage(picture: hasCover ? picture ?? tracks[0].thumbnail : nil, palette: tracks[0].palette)
                    .shadow(color: .black.opacity(0.35), radius: 26, y: 14)
            }
        }
        .frame(width: side, height: side)
        .overlay { if isTargeted { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white, lineWidth: 5) } }
        .contentShape(.rect)
    }

    @ViewBuilder private var actions: some View {
        Button("Choose Cover…") { library.chooseCover(for: tracks) }
        Button("Paste Cover") { library.pasteCover(for: tracks) }
        Button("Crop to Square") { Task { await library.squareCover(of: tracks) } }.disabled(!hasCover)
        Divider()
        Button("Remove Cover", role: .destructive) { library.setCover(nil, for: tracks) }.disabled(!hasCover)
    }

    /// Files from Finder, and pictures dragged out of a browser.
    private func receive(_ items: [NSItemProvider]) -> Bool {
        guard let item = items.first else { return false }
        if item.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            _ = item.loadDataRepresentation(for: .image) { data, _ in
                Task { @MainActor in library.setCover(data ?? Data(), for: tracks) }
            }
        } else {
            for item in items {
                _ = item.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in library.open([url]) }
                }
            }
        }
        return true
    }
}

/// A vinyl record. Core Animation turns it outside the app's process, so a playing record costs the app next to nothing.
struct Record: NSViewRepresentable {
    let label: CGImage?
    let isSpinning: Bool

    func makeNSView(context: Context) -> Disc { Disc() }
    func updateNSView(_ view: Disc, context: Context) { view.update(label: label, isSpinning: isSpinning) }

    final class Disc: NSView {
        private let disc = CALayer(), art = CALayer(), hole = CALayer(), shine = CAGradientLayer()

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.addSublayer(disc)
            disc.contents = Self.vinyl
            art.masksToBounds = true
            art.contentsGravity = .resizeAspectFill
            art.backgroundColor = NSColor(srgbRed: 0.95, green: 0.4, blue: 0.16, alpha: 1).cgColor
            hole.backgroundColor = NSColor(white: 0.08, alpha: 1).cgColor
            disc.addSublayer(art)
            disc.addSublayer(hole)
            // The light stays where it is while the record turns under it.
            shine.type = .conic
            shine.startPoint = CGPoint(x: 0.5, y: 0.5)
            shine.endPoint = CGPoint(x: 0.9, y: 0.1)
            shine.colors = [0, 0.22, 0, 0, 0.22, 0, 0].map { CGColor(gray: 1, alpha: $0) }
            shine.locations = [0.02, 0.1, 0.18, 0.52, 0.6, 0.68, 1]
            shine.masksToBounds = true
            layer?.addSublayer(shine)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let side = bounds.width
            disc.bounds = bounds
            disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
            shine.frame = bounds
            shine.cornerRadius = side / 2
            for (part, size) in [(art, side * 0.38), (hole, side * 0.035)] {
                part.bounds = CGRect(x: 0, y: 0, width: size, height: size)
                part.position = CGPoint(x: side / 2, y: side / 2)
                part.cornerRadius = size / 2
            }
            CATransaction.commit()
        }

        func update(label: CGImage?, isSpinning: Bool) {
            art.contents = label
            if isSpinning, disc.animation(forKey: "spin") == nil {
                let spin = CABasicAnimation(keyPath: "transform.rotation.z")
                spin.byValue = -2 * Double.pi
                spin.duration = 60 / 33.3
                spin.repeatCount = .infinity
                disc.add(spin, forKey: "spin")
            } else if !isSpinning {
                disc.removeAnimation(forKey: "spin")
            }
        }

        /// Drawn once: black with fine grooves.
        private static let vinyl: CGImage? = {
            let side = 520.0, middle = CGPoint(x: side / 2, y: side / 2)
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            guard let page = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            page.addEllipse(in: CGRect(x: 1, y: 1, width: side - 2, height: side - 2))
            page.clip()
            page.setFillColor(CGColor(gray: 0.07, alpha: 1))
            page.fill(CGRect(x: 0, y: 0, width: side, height: side))
            page.setLineWidth(1)
            for radius in stride(from: 108.0, to: 252, by: 4) {
                page.setStrokeColor(CGColor(gray: Int(radius) % 36 == 0 ? 0 : 0.2, alpha: 0.7))
                page.strokeEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
            }
            return page.makeImage()
        }()
    }
}

struct PlayerBar: View {
    let track: Track
    @Environment(Player.self) private var player
    @State private var dragged: Double?

    private var isCurrent: Bool { player.track === track }

    var body: some View {
        HStack(spacing: 14) {
            Button { player.toggle(track) } label: {
                Image(systemName: isCurrent && player.isPlaying ? "pause.fill" : "play.fill").font(.title2).frame(width: 30, height: 30).contentShape(.rect)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCurrent && player.isPlaying ? "Pause" : "Play")
            // Redraws twice a second while it plays, and never otherwise.
            TimelineView(.animation(minimumInterval: 0.5, paused: !(isCurrent && player.isPlaying))) { _ in
                let time = dragged ?? (isCurrent ? player.time : 0)
                HStack(spacing: 12) {
                    Text(clock(time)).frame(width: 42, alignment: .trailing)
                    Slider(value: Binding { min(time, track.duration) } set: { dragged = $0 }, in: 0...max(track.duration, 0.1)) { editing in
                        if !editing, let to = dragged { player.time = to; dragged = nil }
                    }
                    .disabled(!isCurrent)
                    .tint(.primary)
                    .accessibilityLabel("Position")
                    Text(clock(track.duration)).frame(width: 42, alignment: .leading)
                }
                .font(.body.weight(.medium).monospacedDigit())
            }
        }
        .padding(.horizontal, 18).frame(height: 50)
        .modifier(GlassCapsule())
    }

    private func clock(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

struct Tile: ViewModifier {
    var isFocused = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(.primary.opacity(isFocused ? 0.14 : 0.08), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(isFocused ? 0.5 : 0.07), lineWidth: isFocused ? 2 : 1) }
            .contentShape(shape)
            .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}

/// Liquid Glass where macOS has it.
struct GlassCapsule: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(.regularMaterial, in: .capsule).overlay { Capsule().strokeBorder(.primary.opacity(0.08)) }
        }
    }
}

struct GlassButton: ViewModifier {
    var isProminent = false

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            if isProminent { content.buttonStyle(.glassProminent) } else { content.buttonStyle(.glass) }
        } else {
            if isProminent { content.buttonStyle(.borderedProminent) } else { content.buttonStyle(.bordered) }
        }
    }
}
