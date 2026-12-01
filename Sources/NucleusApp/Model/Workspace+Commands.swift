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
        add("find-and-replace:show", "⌘F") { [self] in showFinder(.showFindInterface) }
        add("find-and-replace:show-replace", "⌥⌘F") { [self] in showFinder(.showReplaceInterface) }
        add("find-and-replace:find-next", "⌘G") { [self] in showFinder(.nextMatch) }
        add("find-and-replace:find-previous", "⇧⌘G") { [self] in showFinder(.previousMatch) }
        add("find-and-replace:use-selection", "⌘E") { [self] in showFinder(.setSearchString) }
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

        // Git
        add("git:stage-all", nil) { [self] in stageAll() }
        add("git:push", nil) { [self] in push() }
        add("git:commit", nil) { [self] in showGitPanel = true }
        add("git:refresh", nil) { [self] in refreshGit(); refreshTree() }
    }

    func togglePalette(_ mode: PaletteMode) {
        palette = palette == mode ? nil : mode
    }

    private func showFinder(_ action: NSTextFinder.Action) {
        guard let tv = activeController?.textView else { return }
        let item = NSMenuItem()
        item.tag = action.rawValue
        tv.window?.makeFirstResponder(tv)
        tv.performTextFinderAction(item)
    }
}
