// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

struct FileTreeView: View {
    @EnvironmentObject private var ws: Workspace
    @State private var selection: URL?

    var body: some View {
        let theme = ws.theme
        VStack(spacing: 0) {
            header
            if ws.rootURL == nil {
                VStack(spacing: 12) {
                    Text("No folder open").foregroundStyle(.secondary)
                    Button("Open Folder…") { ws.showOpenPanel() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(ws.tree, children: \.children, selection: $selection) { node in
                    FileRow(node: node, gitBadge: gitBadges[node.url.standardizedFileURL.path])
                        .tag(node.url)
                        .contextMenu { contextMenu(for: node) }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .onChange(of: selection) { _, url in
                    guard let url, !isDirectory(url) else { return }
                    ws.openFile(url)
                }
            }
        }
        .background(Color(hex: theme.ui.sidebar))
        .foregroundStyle(Color(hex: theme.ui.foreground))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(ws.rootURL?.lastPathComponent.uppercased() ?? "PROJECT")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button { ws.refreshTree(); ws.refreshGit() } label: { Image(systemName: "arrow.clockwise") }
                .help("Refresh")
            Button { ws.showOpenPanel() } label: { Image(systemName: "folder.badge.plus") }
                .help("Open Folder…")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .frame(height: 32)
    }

    /// Absolute path → status letter, for the coloured badges.
    private var gitBadges: [String: String] {
        guard let root = ws.repo?.root else { return [:] }
        var map: [String: String] = [:]
        for file in ws.gitFiles {
            map[root.appendingPathComponent(file.path).standardizedFileURL.path] = file.badge
        }
        return map
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    @ViewBuilder private func contextMenu(for node: FileNode) -> some View {
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([node.url]) }
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(node.url.path, forType: .string)
        }
        if let root = ws.rootURL, node.url.path.hasPrefix(root.path + "/") {
            Button("Copy Relative Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(String(node.url.path.dropFirst(root.path.count + 1)), forType: .string)
            }
        }
    }
}

private struct FileRow: View {
    let node: FileNode
    let gitBadge: String?
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: node.isDirectory ? "folder.fill" : FileIcons.symbol(for: node.name))
                .foregroundStyle(node.isDirectory ? Color(hex: ws.theme.ui.accent) : .secondary)
                .frame(width: 16)
            Text(node.name)
                .lineLimit(1)
                .foregroundStyle(gitColor ?? Color(hex: ws.theme.ui.foreground))
            Spacer(minLength: 4)
            if let gitBadge {
                Text(gitBadge)
                    .font(.caption2.monospaced().weight(.bold))
                    .foregroundStyle(gitColor ?? .secondary)
            }
        }
    }

    private var gitColor: Color? {
        switch gitBadge ?? "" {
        case "A", "U", "?": Color(hex: ws.theme.ui.gitAdded)
        case "M", "R": Color(hex: ws.theme.ui.gitModified)
        case "D": Color(hex: ws.theme.ui.gitDeleted)
        default: nil
        }
    }
}

enum FileIcons {
    static func symbol(for name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "swift": "swift"
        case "md", "markdown", "txt", "rtf": "doc.text"
        case "json", "yml", "yaml", "toml", "plist", "xml": "curlybraces"
        case "png", "jpg", "jpeg", "gif", "svg", "heic", "webp", "icns": "photo"
        case "html", "htm", "css", "scss": "globe"
        case "sh", "bash", "zsh", "command": "terminal"
        case "js", "ts", "jsx", "tsx", "py", "rb", "rs", "go", "c", "h", "cpp", "m", "mm", "java", "kt":
            "chevron.left.forwardslash.chevron.right"
        default: "doc"
        }
    }
}
