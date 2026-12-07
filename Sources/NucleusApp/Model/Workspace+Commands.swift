// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import NucleusCore

/// Built-in commands. Command ids follow Atom's `package:command-name` style so
/// muscle memory (and old keymaps) carry over. The workspace lives as long as the
/// app, so capturing `self` strongly here is intentional.
extension Workspace {
    func registerBuiltInCommands() {
        let add: (String, String?, @escaping () -> Void) -> Void = { [self] id, shortcut, action in
            self.commands.register(EditorCommand(id: id, shortcut: shortcut, action: action))
        }

        // Files
        add("application:open", "⌘O") { [self] in showOpenPanel() }
        add("application:new-file", "⌘N") { [self] in newFile() }
        add("application:new-tab", "⌘T") { [self] in newFile() }
        add("file:new-file-in-folder", "⌥⌘N") { [self] in promptNewFile() }
        add("file:new-folder", "⇧⌘N") { [self] in promptNewFolder() }
        add("file:rename", "⇧⌘R") { [self] in promptRename() }
        add("file:move-to-trash", "⌥⌘⌫") { [self] in confirmMoveToTrash() }
        add("file:reveal-in-finder", nil) { [self] in
            if let url = fileCommandTarget { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        add("core:save", "⌘S") { [self] in save() }
        add("core:save-as", "⇧⌘S") { [self] in saveAs() }
        add("core:close-tab", "⌘W") { [self] in closeActive() }
        add("pane:show-next-item", "⌃⇥") { [self] in cycleTab(by: 1) }
        add("pane:show-previous-item", "⌃⇧⇥") { [self] in cycleTab(by: -1) }
        add("tree-view:reveal-active-file-in-finder", nil) { [self] in
            if let url = activeDocument?.url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }

        // Panels
        add("command-palette:toggle", "⇧⌘P") { [self] in togglePalette(.commands) }
        add("fuzzy-finder:toggle-file-finder", "⌘P") { [self] in togglePalette(.files) }
        add("go-to-line:toggle", "⌃G") { [self] in togglePalette(.goToLine) }
        add("tree-view:toggle", "⌘\\") { [self] in showSidebar.toggle() }
        add("project:add-folder", "⌘O") { [self] in showOpenPanel() }
        add("project:remove-active-folder", nil) { [self] in
            if let url = activeRootURL { removeFolder(url) }
        }
        add("github:toggle-git-panel", "⌃9") { [self] in showGitPanel.toggle() }

        // Editing
        add("editor:toggle-line-comments", "⌘/") { [self] in activeController?.toggleLineComment() }
        add("editor:duplicate-lines", "⇧⌘D") { [self] in activeController?.duplicateLines() }
        add("find-and-replace:show", "⌘F") { [self] in showFind(replace: false) }
        add("find-and-replace:show-replace", "⌥⌘F") { [self] in showFind(replace: true) }
        add("find-and-replace:find-next", "⌘G") { [self] in findNext() }
        add("find-and-replace:find-previous", "⇧⌘G") { [self] in findPrevious() }
        add("find-and-replace:use-selection", "⌘E") { [self] in useSelectionForFind() }
        add("find-and-replace:replace-all", nil) { [self] in replaceAll() }
        add("editor:toggle-soft-wrap", nil) { [self] in updateSettings { $0.wrapLines.toggle() } }
        add("editor:increase-font-size", "⌘=") { [self] in updateSettings { $0.fontSize += 1 } }
        add("editor:decrease-font-size", "⌘-") { [self] in updateSettings { $0.fontSize = max(6, $0.fontSize - 1) } }
        add("editor:reset-font-size", "⌘0") { [self] in updateSettings { $0.fontSize = EditorSettings().fontSize } }
        add("editor:toggle-line-numbers", nil) { [self] in updateSettings { $0.showLineNumbers.toggle() } }

        // Settings, themes, packages
        add("settings-view:open-config", "⌥⌘,") { [self] in openConfigFile() }
        add("settings-view:reload", nil) { [self] in reloadSettings(); reloadThemes() }
        add("settings-view:open-themes-folder", nil) {
            NucleusPaths.ensureExists()
            NSWorkspace.shared.open(NucleusPaths.themes)
        }
        add("settings-view:open-packages-folder", nil) {
            NucleusPaths.ensureExists()
            NSWorkspace.shared.open(NucleusPaths.packages)
        }
        add("packages:reload-all", nil) { [self] in packages.loadAll() }
        for theme in Theme.builtIn {
            commands.register(EditorCommand(id: "theme:\(theme.name.lowercased().replacingOccurrences(of: " ", with: "-"))",
                                            title: "Theme: \(theme.name)") { [self] in
                updateSettings { $0.theme = theme.name }
            })
        }

        // Terminal
        add("terminal:toggle", "⌃`") { [self] in toggleTerminal() }
        add("terminal:new", nil) { [self] in startNewTerminal() }
        add("terminal:go-to-file-folder", nil) { [self] in terminalGoToFileFolder() }
        add("terminal:toggle-position", nil) { [self] in toggleTerminalPosition() }
        add("terminal:run-file", "⌘R") { [self] in runActiveFile() }

        // Help
        add("help:open-guide", "⇧⌘/") { [self] in openHelp() }
        add("help:open-repository", nil) { NSWorkspace.shared.open(Workspace.projectRepository) }
        add("help:report-issue", nil) {
            NSWorkspace.shared.open(Workspace.projectRepository.appendingPathComponent("issues/new"))
        }

        // Git
        add("git:stage-all", nil) { [self] in stageAll() }
        add("git:push", nil) { [self] in push() }
        add("git:commit", nil) { [self] in showGitPanel = true }
        add("git:refresh", nil) { [self] in refreshGit(); refreshTree() }
    }

}
