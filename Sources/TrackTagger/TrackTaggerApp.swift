import SwiftUI

@main
struct TrackTaggerApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var library = Library.shared
    @State private var player = Player()

    var body: some Scene {
        Window("Track Tagger", id: "main") {
            ContentView()
                .environment(library)
                .environment(player)
        }
        .defaultSize(width: 1120, height: 740)
        .windowToolbarStyle(.unified)
        .commands { commands }
    }

    @CommandsBuilder private var commands: some Commands {
        SidebarCommands()
        CommandGroup(replacing: .newItem) {
            Button("Open…") { library.chooseFiles() }.keyboardShortcut("o")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { Task { await library.save() } }
                .keyboardShortcut("s")
                .disabled(library.changed.isEmpty)
            Button("Revert Changes") { library.revert(library.selected) }
                .disabled(!library.selected.contains(where: \.isChanged))
        }
        CommandMenu("Song") {
            Button("Play or Pause") { if let track = library.selected.first { player.toggle(track) } }.keyboardShortcut("p").disabled(library.selection.isEmpty)
            Button("Next") { library.selectNext(1) }.keyboardShortcut(.downArrow).disabled(library.tracks.isEmpty)
            Button("Previous") { library.selectNext(-1) }.keyboardShortcut(.upArrow).disabled(library.tracks.isEmpty)
            Divider()
            Button("Choose Cover…") { library.chooseCover(for: library.selected) }.keyboardShortcut("k").disabled(library.selection.isEmpty)
            Button("Paste Cover") { library.pasteCover(for: library.selected) }.keyboardShortcut("v", modifiers: [.command, .shift]).disabled(library.selection.isEmpty)
            Button("Fill In from File Name") { library.fillFromFileName(library.selected) }.keyboardShortcut("g").disabled(library.selection.isEmpty)
            Divider()
            Button("Copy Album Details to All Songs") { if let track = library.selected.first { Task { await library.copyAlbumToAll(from: track) } } }
                .disabled(library.selection.count != 1 || library.tracks.count < 2)
            Button("Number Songs in This Order") { library.numberInOrder() }.disabled(library.tracks.isEmpty)
            Divider()
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(library.selected.map(\.url)) }
                .keyboardShortcut("r").disabled(library.selection.isEmpty)
            Button("Remove from List") { library.remove(library.selection) }.keyboardShortcut(.delete).disabled(library.selection.isEmpty)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        Installer.run()
    }

    func application(_ application: NSApplication, open urls: [URL]) { Library.shared.open(urls) }

    // With unsaved changes the app stays in the Dock, and a click brings the window back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { Library.shared.changed.isEmpty }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let count = Library.shared.changed.count
        guard count > 0 else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = count == 1 ? "Save the changes to “\(Library.shared.changed[0].displayTitle)”?" : "Save the changes to \(count) songs?"
        alert.informativeText = "If you don’t save, your changes are lost."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Don’t Save").hasDestructiveAction = true
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            Task { NSApp.reply(toApplicationShouldTerminate: await Library.shared.save()) }
            return .terminateLater
        case .alertThirdButtonReturn: return .terminateNow
        default: return .terminateCancel
        }
    }
}
