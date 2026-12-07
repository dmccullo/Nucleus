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

/// The search bar's own state. Kept apart from `Workspace` so typing doesn't
/// redraw the file tree, tabs and editor on every keystroke.
@MainActor
final class SearchState: ObservableObject {
    @Published var query = "" {
        didSet { if query != oldValue { onQueryChange?() } }
    }
    @Published var selection = 0
    /// The results for `query` (files are matched in the background).
    @Published var sections: [SearchSection] = []
    var onQueryChange: (() -> Void)?

    var itemCount: Int { sections.reduce(0) { $0 + $1.items.count } }

    /// The part of the query that results are matched against (no ">" prefix).
    var matchText: String {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix(">") ? String(trimmed.dropFirst()) : trimmed
    }
}

/// A file in the search index: what's shown and matched, precomputed once.
struct SearchFileEntry: Sendable {
    let url: URL
    let relativePath: String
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
        updateSearchResults()
        searchFocusRequest += 1
    }

    func closeSearch(refocusEditor: Bool = true) {
        searchTask?.cancel()
        palette = nil
        searchQuery = ""
        searchSelection = 0
        if refocusEditor { activeController?.focus() }
    }

    /// Recomputes the drop-down for the current query. Line numbers, commands and
    /// the empty state are instant; files are matched off the main thread so typing
    /// stays smooth even with very large folders.
    func updateSearchResults() {
        searchTask?.cancel()
        let query = searchQuery.trimmingCharacters(in: .whitespaces)

        if query.hasPrefix(":") {
            let digits = query.dropFirst().trimmingCharacters(in: .whitespaces)
            var items: [SearchItem] = []
            if let line = Int(digits), line > 0, activeController != nil {
                items = [SearchItem(id: "line", title: "Go to line \(line)", subtitle: activeDocument?.displayName,
                                    icon: "arrow.right.to.line", shortcut: nil) { [weak self] in
                    self?.activeController?.goToLine(line)
                }]
            }
            setSearchSections([SearchSection(title: "Go to line", items: items)])
            return
        }

        if query.hasPrefix(">") {
            let text = String(query.dropFirst())
            setSearchSections([SearchSection(title: "Commands", items: commandItems(matching: text, limit: 200))])
            return
        }

        if query.isEmpty {
            var sections: [SearchSection] = []
            let recent = recentFiles.filter { $0 != activeDocument?.url?.standardizedFileURL }.prefix(6)
            if !recent.isEmpty {
                sections.append(SearchSection(title: "Recent files", items: recent.map(fileItem)))
            }
            let tasks = Self.commonTasks.compactMap { commands.commands[$0] }.map(commandItem)
            sections.append(SearchSection(title: "Common tasks", items: tasks))
            setSearchSections(sections)
            return
        }

        let matchedCommands = commandMatches(query)
        let cmds = matchedCommands.prefix(6).map(commandItem)
        let bestCommand = matchedCommands.first.flatMap { FuzzyMatch.score(query, in: $0.title) }
        let index = fileIndex()
        searchTask = Task { [weak self] in
            let matches = await Task.detached(priority: .userInitiated) {
                Self.topFiles(in: index, matching: query, limit: 6)
            }.value
            guard !Task.isCancelled, let self,
                  self.searchQuery.trimmingCharacters(in: .whitespaces) == query else { return }
            let files = SearchSection(title: "Files",
                                      items: matches.map { self.fileItem($0.entry.url, relative: $0.entry.relativePath) })
            let commands = SearchSection(title: "Commands", items: Array(cmds))
            // Whichever kind matches the query better goes first, so "new file" or
            // "toggle" leads with commands and "readme" leads with files.
            let commandsFirst = (bestCommand ?? Int.min) >= (matches.first?.score ?? Int.min)
            let ordered = commandsFirst ? [commands, files] : [files, commands]
            self.setSearchSections(ordered.filter { !$0.items.isEmpty })
        }
    }

    private func setSearchSections(_ sections: [SearchSection]) {
        search.sections = sections
        search.selection = 0
    }

    /// The flattened file list, built once and reused until the tree changes.
    private func fileIndex() -> [SearchFileEntry] {
        if let searchFileIndex { return searchFileIndex }
        let index = allFiles.map { node in
            SearchFileEntry(url: node.url, relativePath: projectRelativePath(of: node.url) ?? node.name)
        }
        searchFileIndex = index
        return index
    }

    /// The best `limit` files for `query`, matching on the path inside the project.
    /// A file name match counts for more than a match spread across the folder path.
    nonisolated private static func topFiles(in index: [SearchFileEntry], matching query: String,
                                             limit: Int) -> [(entry: SearchFileEntry, score: Int)] {
        var scored: [(entry: SearchFileEntry, score: Int)] = []
        for (n, entry) in index.enumerated() {
            if n % 2048 == 0 && Task.isCancelled { return [] }
            guard let pathScore = FuzzyMatch.score(query, in: entry.relativePath) else { continue }
            let nameScore = FuzzyMatch.score(query, in: entry.url.lastPathComponent) ?? Int.min
            scored.append((entry, max(pathScore, nameScore)))
        }
        return Array(scored.sorted { $0.score > $1.score }.prefix(limit))
    }

    var searchHint: String {
        if searchQuery.hasPrefix(":") { return "Type a line number, then Return" }
        if searchQuery.hasPrefix(">") { return "Commands · Return to run · Esc to close" }
        return "Tip: start with “>” for commands only (⇧⌘P) · “:” to go to a line (⌃G)"
    }

    func moveSearchSelection(_ delta: Int) {
        let count = search.itemCount
        guard count > 0 else { return }
        searchSelection = (searchSelection + delta + count) % count
    }

    func runSearchSelection() {
        let items = search.sections.flatMap(\.items)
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
        fileItem(url, relative: projectRelativePath(of: url) ?? (url.path as NSString).abbreviatingWithTildeInPath)
    }

    private func fileItem(_ url: URL, relative: String) -> SearchItem {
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
        commandMatches(text).prefix(limit).map(commandItem)
    }

    private func commandMatches(_ text: String) -> [EditorCommand] {
        // The palette's own commands would just reopen it.
        commands.search(text)
            .filter { !["command-palette:toggle", "fuzzy-finder:toggle-file-finder"].contains($0.id) || text.isEmpty }
    }
}
