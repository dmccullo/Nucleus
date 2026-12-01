// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftTerm
import NucleusCore

/// One shell running in a SwiftTerm terminal view. It survives hiding the panel and
/// moving it between bottom and left; it ends when the shell exits or a new one starts.
@MainActor
final class TerminalSession: ObservableObject, LocalProcessTerminalViewDelegate {
    let view = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 220))
    @Published private(set) var title = "Terminal"
    @Published private(set) var directory = ""
    @Published private(set) var isRunning = false
    private var appliedAppearance = ""

    init() {
        view.processDelegate = self
    }

    /// Starts the user's login shell in `directory`.
    func start(in directory: URL) {
        let env = ProcessInfo.processInfo.environment
        let shell = (env["SHELL"].flatMap { $0.isEmpty ? nil : $0 }) ?? "/bin/zsh"
        let path = directory.path
        self.directory = path

        var vars = env
        vars["TERM"] = "xterm-256color"
        vars["COLORTERM"] = "truecolor"
        vars["TERM_PROGRAM"] = "Nucleus"
        vars["PWD"] = path
        if vars["LANG"] == nil { vars["LANG"] = "en_US.UTF-8" }

        // `cd` first, then replace this shell with an interactive login shell, so the
        // prompt appears already in the file's folder.
        let script = "cd -- \(ShellQuote.quote(path)) 2>/dev/null; exec \(ShellQuote.quote(shell)) -l"
        view.startProcess(executable: shell,
                          args: ["-l", "-c", script],
                          environment: vars.map { "\($0.key)=\($0.value)" })
        isRunning = true
    }

    /// Types a command into the shell and presses Return.
    func run(_ command: String) {
        view.send(txt: command + "\n")
    }

    func changeDirectory(to directory: URL) {
        run("cd -- \(ShellQuote.quote(directory.path))")
    }

    func terminate() {
        if isRunning { view.process?.terminate() }
        isRunning = false
    }

    func focus() {
        view.window?.makeFirstResponder(view)
    }

    /// Matches the terminal to the editor's theme and font.
    func apply(theme: Theme, settings: EditorSettings) {
        let ui = theme.ui
        let key = [ui.background, ui.foreground, ui.cursor, settings.fontName, "\(settings.fontSize)"]
            .joined(separator: "|")
        guard key != appliedAppearance else { return }
        appliedAppearance = key
        view.nativeBackgroundColor = NSColor(hex: theme.ui.background)
        view.nativeForegroundColor = NSColor(hex: theme.ui.foreground)
        view.caretColor = NSColor(hex: theme.ui.cursor)
        view.font = EditorFont.resolve(name: settings.fontName, size: settings.fontSize)
        view.needsDisplay = true
    }

    // MARK: LocalProcessTerminalViewDelegate (called on the main thread)

    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        Task { @MainActor in self.title = title }
    }

    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let directory else { return }
        // Shells report the folder as a file:// URL (OSC 7) or a plain path.
        let path = URL(string: directory).flatMap { $0.isFileURL ? $0.path : nil } ?? directory
        Task { @MainActor in self.directory = path }
    }

    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) {
        Task { @MainActor in self.isRunning = false }
    }
}
