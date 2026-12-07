// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import NucleusCore

/// One row in the search bar's drop-down.
struct SearchItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String?
    let icon: String
    let shortcut: String?
    let action: () -> Void
}

struct SearchSection: Identifiable {
    var id: String { title }
    let title: String
    let items: [SearchItem]
}

/// The search bar at the top of the window: files, commands and "go to line" in one
/// place. Empty: recent files and common tasks. "> …" commands only. ":42" a line.
extension Workspace {
    /// Commands shown under "Common tasks" before anything is typed.
    private static let commonTasks = [
        "application:new-tab", "file:new-file-in-folder",
        "file:new-folder", "application:open", "find-and-replace:show",
        "terminal:toggle", "terminal:run-file", "go-to-line:toggle", "github:toggle-git-panel",
        "help:open-guide"
    ]

    func togglePalette(_ mode: PaletteMode) {
        if palette == mode { closeSearch() } else { openSearch(mode) }
    }

    func openSearch(_ mode: PaletteMode) {
        switch mode {
        case .commands: searchQuery = ">"
        case .goToLine: searchQuery = ":"
        case .files: if searchQuery.hasPrefix(">") || searchQuery.hasPrefix(":") { searchQuery = "" }
        }
        searchSelection = 0
        palette = mode
        searchFocusRequest += 1
    }

    func closeSearch(refocusEditor: Bool = true) {
        palette = nil
        searchQuery = ""
        searchSelection = 0
        if refocusEditor { activeController?.focus() }
    }

    var searchSections: [SearchSection] {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)

        if query.hasPrefix(":") {
            let digits = query.dropFirst().trimmingCharacters(in: .whitespaces)
            guard let line = Int(digits), line > 0, activeController != nil else {
                return [SearchSection(title: "Go to line", items: [])]
            }
            return [SearchSection(title: "Go to line", items: [
                SearchItem(id: "line", title: "Go to line \(line)", subtitle: activeDocument?.displayName,
                           icon: "arrow.right.to.line", shortcut: nil) { [weak self] in
                    self?.activeController?.goToLine(line)
                }
            ])]
        }

        if query.hasPrefix(">") {
            let text = String(query.dropFirst())
            return [SearchSection(title: "Commands", items: commandItems(matching: text, limit: 200))]
        }

        if query.isEmpty {
            var sections: [SearchSection] = []
            let recent = recentFiles.filter { $0 != activeDocument?.url?.standardizedFileURL }.prefix(6)
            if !recent.isEmpty {
                sections.append(SearchSection(title: "Recent files", items: recent.map(fileItem)))
            }
            let tasks = Self.commonTasks.compactMap { commands.commands[$0] }.map(commandItem)
            sections.append(SearchSection(title: "Common tasks", items: tasks))
            return sections
        }

        var sections: [SearchSection] = []
        let files = FuzzyMatch.filter(allFiles, query: query) { self.projectRelativePath(of: $0.url) ?? $0.name }
        if !files.isEmpty {
            sections.append(SearchSection(title: "Files", items: files.prefix(8).map { fileItem($0.url) }))
        }
        let cmds = commandItems(matching: query, limit: 6)
        if !cmds.isEmpty { sections.append(SearchSection(title: "Commands", items: cmds)) }
        return sections
    }

    var searchHint: String {
        if searchQuery.hasPrefix(":") { return "Type a line number, then Return" }
        if searchQuery.hasPrefix(">") { return "Commands · Return to run · Esc to close" }
        return "Type to find files and commands · “>” commands only · “:” go to line"
    }

    func moveSearchSelection(_ delta: Int) {
        let count = searchSections.reduce(0) { $0 + $1.items.count }
        guard count > 0 else { return }
        searchSelection = (searchSelection + delta + count) % count
    }

    func runSearchSelection() {
        let items = searchSections.flatMap(\.items)
        guard items.indices.contains(searchSelection) else { return }
        run(items[searchSelection])
    }

    func run(_ item: SearchItem) {
        let action = item.action
        closeSearch(refocusEditor: false)
        // Let the drop-down close first so commands that open sheets or focus work.
        Task { @MainActor in action() }
    }

    // MARK: - Items

    private func fileItem(_ url: URL) -> SearchItem {
        let relative = projectRelativePath(of: url) ?? (url.path as NSString).abbreviatingWithTildeInPath
        return SearchItem(id: "file:" + url.path, title: url.lastPathComponent, subtitle: relative,
                          icon: FileIcons.symbol(for: url.lastPathComponent), shortcut: nil) { [weak self] in
            self?.openFile(url)
        }
    }

    private func commandItem(_ cmd: EditorCommand) -> SearchItem {
        SearchItem(id: "cmd:" + cmd.id, title: cmd.title,
                   subtitle: cmd.source == "core" ? nil : cmd.source,
                   icon: "command", shortcut: cmd.shortcut, action: cmd.action)
    }

    private func commandItems(matching text: String, limit: Int) -> [SearchItem] {
        // The palette's own commands would just reopen it.
        commands.search(text)
            .filter { !["command-palette:toggle", "fuzzy-finder:toggle-file-finder"].contains($0.id) || text.isEmpty }
            .prefix(limit)
            .map(commandItem)
    }
}
