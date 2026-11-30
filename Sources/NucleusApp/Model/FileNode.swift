// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// One entry in the project tree. `children` is nil for files so SwiftUI's
/// `List(_:children:)` shows a disclosure triangle only on folders.
struct FileNode: Identifiable, Hashable, Sendable {
    var id: URL { url }
    let url: URL
    let name: String
    let isDirectory: Bool
    var children: [FileNode]?

    /// Walks a folder, skipping ignored names. Capped so opening `~` can't hang the app.
    static func load(_ url: URL, ignored: Set<String>, limit: Int = 25_000) -> [FileNode] {
        var budget = limit
        return loadChildren(of: url, ignored: ignored, budget: &budget)
    }

    private static func loadChildren(of url: URL, ignored: Set<String>, budget: inout Int) -> [FileNode] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isHiddenKey]
        guard budget > 0,
              let items = try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: keys, options: [])
        else { return [] }

        var nodes: [FileNode] = []
        for item in items {
            let name = item.lastPathComponent
            if ignored.contains(name) { continue }
            budget -= 1
            if budget <= 0 { break }
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                let kids = loadChildren(of: item, ignored: ignored, budget: &budget)
                nodes.append(FileNode(url: item, name: name, isDirectory: true, children: kids))
            } else {
                nodes.append(FileNode(url: item, name: name, isDirectory: false, children: nil))
            }
        }
        // Folders first, then case-insensitive alphabetical — like Atom's tree view.
        return nodes.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// All files in the tree, for "Go to File".
    static func flattenFiles(_ nodes: [FileNode]) -> [FileNode] {
        nodes.flatMap { n in n.isDirectory ? flattenFiles(n.children ?? []) : [n] }
    }
}
