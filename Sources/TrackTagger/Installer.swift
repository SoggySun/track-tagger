import AppKit

/// Opened from its disk image, the app offers to install itself. Afterwards it ejects the image and puts it in the Trash.
@MainActor
enum Installer {
    private static let justInstalled = "--just-installed"
    private static let home = URL(filePath: "/Applications").appending(path: Bundle.main.bundleURL.lastPathComponent)

    /// Call before any window opens.
    static func run() {
        guard Bundle.main.bundleIdentifier != nil, let disk = disk() else { return }
        if Bundle.main.bundleURL.resolvingSymlinksInPath().path == home.resolvingSymlinksInPath().path {
            // Opened by the copy on the disk image, or for the first time after being dragged here. Not an older version, still waiting for its update.
            let onDisk = disk.volume.appending(path: "\(home.lastPathComponent)/Contents/MacOS/\(Bundle.main.executableURL!.lastPathComponent)")
            guard FileManager.default.contentsEqual(atPath: Bundle.main.executablePath!, andPath: onDisk.path) else { return }
            guard CommandLine.arguments.contains(justInstalled) || ask(
                "Track Tagger is installed", "You no longer need the installer.", yes: "Move Installer to Trash", no: "Keep")
            else { return }
            Task { await remove(disk) }
        } else if ask("Install Track Tagger?", "It goes in your Applications folder and opens from there. The installer then moves to the Trash.",
                      yes: "Install", no: "Not Now") {
            do { try install() } catch {
                let alert = NSAlert(error: error)
                alert.informativeText = "Drag Track Tagger onto the Applications folder instead."
                alert.runModal()
            }
        }
    }

    private static func ask(_ title: String, _ text: String, yes: String, no: String) -> Bool {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: yes)
        alert.addButton(withTitle: no).keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }

    private static func install() throws {
        let files = FileManager.default
        // Copied next to its place first, so a copy that fails leaves the installed app as it was.
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: home, create: true)
        defer { try? files.removeItem(at: folder) }
        let copy = folder.appending(path: home.lastPathComponent)
        try files.copyItem(at: Bundle.main.bundleURL, to: copy)
        try? files.setAttributes([.modificationDate: Date.now], ofItemAtPath: copy.path)  // makes Finder draw a changed icon

        // An older version may be open. It asks about unsaved changes itself, so wait for the answer.
        let running = NSWorkspace.shared.runningApplications.filter { $0 != .current && $0.bundleURL?.path == home.path }
        running.forEach { $0.terminate() }
        let deadline = Date.now + 60
        while running.contains(where: { !$0.isTerminated }) {
            guard Date.now < deadline else { throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "Track Tagger is still open."]) }
            RunLoop.current.run(until: .now + 0.1)
        }

        if files.fileExists(atPath: home.path) {
            _ = try files.replaceItemAt(home, withItemAt: copy)
        } else {
            try files.moveItem(at: copy, to: home)
        }

        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = true
        options.arguments = [justInstalled]
        NSWorkspace.shared.openApplication(at: home, configuration: options) { _, error in
            // Not `terminate`: the app has not finished opening yet.
            if error == nil { exit(0) }
        }
        RunLoop.current.run(until: .now + 10)
    }

    private struct Disk { let image: URL, volume: URL }

    /// The mounted disk image this app came on. Looked up by its contents, because macOS may run a downloaded app from a hidden path.
    private static func disk() -> Disk? {
        // Asking hdiutil takes a moment, so only when a disk like that is there at all.
        let volumes = (try? FileManager.default.contentsOfDirectory(atPath: "/Volumes")) ?? []
        guard volumes.contains(where: { FileManager.default.fileExists(atPath: "/Volumes/\($0)/\(home.lastPathComponent)") }),
              let data = try? hdiutil("info", "-plist"),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let images = info["images"] as? [[String: Any]] else { return nil }
        for image in images {
            guard let path = image["image-path"] as? String else { continue }
            for entity in image["system-entities"] as? [[String: Any]] ?? [] {
                guard let volume = (entity["mount-point"] as? String).map({ URL(filePath: $0) }),
                      let app = Bundle(url: volume.appending(path: home.lastPathComponent)),
                      app.bundleIdentifier == Bundle.main.bundleIdentifier else { continue }
                return Disk(image: URL(filePath: path), volume: volume)
            }
        }
        return nil
    }

    private static func remove(_ disk: Disk) async {
        // The copy that ran from the disk image may still be quitting, or Finder reading it.
        for _ in 0..<20 where FileManager.default.fileExists(atPath: disk.volume.path) {
            _ = try? hdiutil("detach", disk.volume.path)
            try? await Task.sleep(for: .seconds(0.5))
        }
        guard !FileManager.default.fileExists(atPath: disk.volume.path) else { return }
        try? FileManager.default.trashItem(at: disk.image, resultingItemURL: nil)
    }

    private static func hdiutil(_ arguments: String...) throws -> Data {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }
}
