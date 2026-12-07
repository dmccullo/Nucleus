// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

@main
struct NucleusMain: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var workspace = Workspace()
    @StateObject private var updates = UpdateController()

    var body: some Scene {
        Window("Nucleus", id: "main") {
            ContentView()
                .environmentObject(workspace)
                .frame(minWidth: 720, minHeight: 420)
                .onAppear {
                    appDelegate.workspace = workspace
                    workspace.start()
                }
        }
        .commands { NucleusCommands(workspace: workspace, updates: updates) }

        Settings {
            SettingsView()
                .environmentObject(workspace)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var workspace: Workspace?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched via `swift run` (no .app bundle) so the window gets focus.
        NSApp.setActivationPolicy(.regular)
        // Nucleus has its own tabs; macOS window tabs would also claim ⌘T.
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        (workspace?.confirmQuit() ?? true) ? .terminateNow : .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Files/folders dropped on the Dock icon or opened via "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { workspace?.open(url) }
    }
}

extension Workspace {
    /// Opens a file or folder, deciding which by looking at the disk.
    func open(_ url: URL) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return }
        if isDir.boolValue { openFolder(url) } else { openFile(url) }
    }

    /// Supports `swift run Nucleus ~/Projects/app` and `Nucleus.app/Contents/MacOS/Nucleus .`
    func openLaunchArguments() {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        for arg in CommandLine.arguments.dropFirst() where !arg.hasPrefix("-") {
            let url = arg.hasPrefix("/") ? URL(fileURLWithPath: arg) : cwd.appendingPathComponent(arg)
            open(url.standardizedFileURL)
        }
    }
}

@MainActor
struct NucleusCommands: Commands {
    let workspace: Workspace
    let updates: UpdateController

    private func run(_ id: String) { workspace.commands.run(id) }

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { updates.checkForUpdates() }
                .disabled(!updates.isAvailable)
        }

        CommandGroup(replacing: .newItem) {
            Button("New File") { run("application:new-file") }
                .keyboardShortcut("n")
            Button("New Tab") { run("application:new-tab") }
                .keyboardShortcut("t")
            Button("New File in Folder…") { run("file:new-file-in-folder") }
                .keyboardShortcut("n", modifiers: [.command, .option])
            Button("New Folder…") { run("file:new-folder") }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            Button("Open…") { run("application:open") }
                .keyboardShortcut("o")
        }

        CommandGroup(replacing: .saveItem) {
            Button("Save") { run("core:save") }
                .keyboardShortcut("s")
            Button("Save As…") { run("core:save-as") }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Divider()
            Button("Close Tab") { run("core:close-tab") }
                .keyboardShortcut("w")
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: [.command, .shift])
            Divider()
            Button("Rename…") { run("file:rename") }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Button("Move to Trash…") { run("file:move-to-trash") }
                .keyboardShortcut(.delete, modifiers: [.command, .option])
            Button("Reveal in Finder") { run("file:reveal-in-finder") }
        }

        CommandGroup(replacing: .printItem) {}

        // Replaces SwiftUI's default Find/Spelling group: its Find items didn't reach the
        // AppKit editor. These route straight to the active editor's find bar.
        CommandGroup(replacing: .textEditing) {
            Button("Find…") { run("find-and-replace:show") }
                .keyboardShortcut("f")
            Button("Find and Replace…") { run("find-and-replace:show-replace") }
                .keyboardShortcut("f", modifiers: [.command, .option])
            Button("Find Next") { run("find-and-replace:find-next") }
                .keyboardShortcut("g")
            Button("Find Previous") { run("find-and-replace:find-previous") }
                .keyboardShortcut("g", modifiers: [.command, .shift])
            Button("Use Selection for Find") { run("find-and-replace:use-selection") }
                .keyboardShortcut("e")
            Divider()
            Button("Toggle Line Comments") { run("editor:toggle-line-comments") }
                .keyboardShortcut("/")
            Button("Duplicate Lines") { run("editor:duplicate-lines") }
                .keyboardShortcut("d", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .sidebar) {
            Button("Toggle Tree View") { run("tree-view:toggle") }
                .keyboardShortcut("\\")
            Button("Toggle Git Panel") { run("github:toggle-git-panel") }
                .keyboardShortcut("9", modifiers: .control)
            Button("Toggle Soft Wrap") { run("editor:toggle-soft-wrap") }
            Divider()
            Button("Increase Font Size") { run("editor:increase-font-size") }
                .keyboardShortcut("=")
            Button("Decrease Font Size") { run("editor:decrease-font-size") }
                .keyboardShortcut("-")
            Button("Reset Font Size") { run("editor:reset-font-size") }
                .keyboardShortcut("0")
            Divider()
        }

        CommandMenu("Go") {
            Button("Search Files and Commands…") { run("fuzzy-finder:toggle-file-finder") }
                .keyboardShortcut("p")
            Button("Commands…") { run("command-palette:toggle") }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Button("Go to Line…") { run("go-to-line:toggle") }
                .keyboardShortcut("g", modifiers: .control)
            Divider()
            Button("Next Tab") { run("pane:show-next-item") }
                .keyboardShortcut(.tab, modifiers: .control)
            Button("Previous Tab") { run("pane:show-previous-item") }
                .keyboardShortcut(.tab, modifiers: [.control, .shift])
        }

        CommandMenu("Terminal") {
            Button("Toggle Terminal") { run("terminal:toggle") }
                .keyboardShortcut("`", modifiers: .control)
            Button("Run File") { run("terminal:run-file") }
                .keyboardShortcut("r")
            Divider()
            Button("New Terminal") { run("terminal:new") }
            Button("Go to Current File's Folder") { run("terminal:go-to-file-folder") }
            Button("Move Terminal (Bottom ↔ Left)") { run("terminal:toggle-position") }
        }

        CommandGroup(replacing: .help) {
            Button("Nucleus Help") { run("help:open-guide") }
                .keyboardShortcut("?", modifiers: .command)
            Divider()
            Button("Nucleus on GitHub") { run("help:open-repository") }
            Button("Report an Issue…") { run("help:report-issue") }
        }

        CommandMenu("Packages") {
            Button("Reload Packages") { run("packages:reload-all") }
            Button("Open Packages Folder") { run("settings-view:open-packages-folder") }
            Button("Open Themes Folder") { run("settings-view:open-themes-folder") }
            Divider()
            Button("Open config.json") { run("settings-view:open-config") }
                .keyboardShortcut(",", modifiers: [.command, .option])
        }
    }
}
