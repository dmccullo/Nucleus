// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

/// The project tree. Each open folder is its own collapsible group; the group holding
/// the active tab's file is highlighted, and that file is revealed and selected.
struct FileTreeView: View {
    @EnvironmentObject private var ws: Workspace
    @State private var selection: URL?
    /// Expanded sub-folders, by path (paths avoid trailing-slash URL mismatches).
    @State private var expanded: Set<String> = []
    @State private var collapsedRoots: Set<URL> = []

    var body: some View {
        let theme = ws.theme
        VStack(spacing: 0) {
            header
            if ws.roots.isEmpty {
                VStack(spacing: 12) {
                    Text("No folder open").foregroundStyle(.secondary)
                    Button("Open Folder…") { ws.showOpenPanel() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    List(selection: $selection) {
                        ForEach(ws.roots) { root in
                            Section(isExpanded: rootExpansion(root.url)) {
                                ForEach(root.nodes) { node in
                                    TreeNodeView(node: node, expanded: $expanded, badges: gitBadges)
                                }
                            } header: {
                                RootHeader(root: root, isActive: root.url == ws.activeRootURL)
                            }
                        }
                    }
                    .listStyle(.sidebar)
                    .scrollContentBackground(.hidden)
                    .onChange(of: selection) { _, url in
                        guard let url, !isDirectory(url) else { return }
                        ws.treeSelection = url
                        ws.openFile(url)
                    }
                    .onChange(of: ws.activeID) { _, _ in revealActiveFile(proxy) }
                    .onChange(of: ws.roots.map(\.nodes.count)) { _, _ in revealActiveFile(proxy) }
                    .onAppear { revealActiveFile(proxy) }
                }
            }
        }
        .background(Color(hex: theme.ui.sidebar))
        .foregroundStyle(Color(hex: theme.ui.foreground))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("PROJECT")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Button { ws.refreshTree(); ws.refreshGit() } label: { Image(systemName: "arrow.clockwise") }
                .help("Refresh")
            Button { ws.showOpenPanel() } label: { Image(systemName: "folder.badge.plus") }
                .help("Add Folder to Project…")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .frame(height: 32)
    }

    private func rootExpansion(_ url: URL) -> Binding<Bool> {
        Binding(
            get: { !collapsedRoots.contains(url) },
            set: { if $0 { collapsedRoots.remove(url) } else { collapsedRoots.insert(url) } }
        )
    }

    /// Expands the active file's group and parent folders, selects it and scrolls to it.
    private func revealActiveFile(_ proxy: ScrollViewProxy) {
        guard let url = ws.activeDocument?.url?.standardizedFileURL,
              let root = ws.rootURL(containing: url) else { return }
        collapsedRoots.remove(root)
        var dir = url.deletingLastPathComponent()
        while dir.path.count > root.path.count {
            expanded.insert(dir.path)
            dir = dir.deletingLastPathComponent()
        }
        // Match the tree's own URL for the file so the row shows as selected.
        let match = ws.allFiles.first { $0.url.standardizedFileURL.path == url.path }?.url ?? url
        if selection != match { selection = match }
        DispatchQueue.main.async { proxy.scrollTo(match) }
    }

    /// Absolute path → status letter across every folder's repository.
    private var gitBadges: [String: String] {
        var map: [String: String] = [:]
        for state in ws.git.values {
            for file in state.files {
                map[state.repo.root.appendingPathComponent(file.path).standardizedFileURL.path] = file.badge
            }
        }
        return map
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }
}

/// The highlighted title row for one project folder.
private struct RootHeader: View {
    let root: ProjectRoot
    let isActive: Bool
    @EnvironmentObject private var ws: Workspace
    @State private var hovering = false

    var body: some View {
        let accent = Color(hex: ws.theme.ui.accent)
        HStack(spacing: 6) {
            Image(systemName: isActive ? "folder.fill" : "folder")
            Text(root.name)
                .font(.callout.weight(isActive ? .bold : .semibold))
                .lineLimit(1)
            if let branch = ws.git[root.url]?.branch {
                Text(branch)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if hovering {
                Button { ws.removeFolder(root.url) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .font(.caption2.weight(.bold))
                    .help("Remove Folder from Project")
            }
        }
        .foregroundStyle(isActive ? accent : Color(hex: ws.theme.ui.foreground).opacity(0.8))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 5).fill(isActive ? accent.opacity(0.18) : .clear))
        .overlay(alignment: .leading) {
            if isActive { Rectangle().fill(accent).frame(width: 3).padding(.vertical, 2) }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            ws.focusedRootURL = root.url
            ws.treeSelection = root.url
        }
        .help(root.url.path)
        .contextMenu {
            Button("New File…") { ws.promptNewFile(in: root.url) }
            Button("New Folder…") { ws.promptNewFolder(in: root.url) }
            Divider()
            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([root.url]) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(root.url.path, forType: .string)
            }
            Divider()
            Button("Remove Folder from Project") { ws.removeFolder(root.url) }
        }
    }
}

/// One file or folder, recursing into folders with expansion we control (so the tree
/// can reveal the active file).
private struct TreeNodeView: View {
    let node: FileNode
    @Binding var expanded: Set<String>
    let badges: [String: String]
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        if node.isDirectory {
            DisclosureGroup(isExpanded: isExpanded) {
                ForEach(node.children ?? []) { child in
                    TreeNodeView(node: child, expanded: $expanded, badges: badges)
                }
            } label: {
                FileRow(node: node, gitBadge: nil)
                    .background(
                        // A clicked folder is where New File / New Folder put things.
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(hex: ws.theme.ui.accent).opacity(ws.treeSelection == node.url ? 0.16 : 0))
                            .padding(.horizontal, -4)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        ws.treeSelection = node.url
                        let binding = isExpanded
                        binding.wrappedValue.toggle()
                    }
                    .contextMenu { FileContextMenu(url: node.url) }
            }
        } else {
            FileRow(node: node, gitBadge: badges[node.url.standardizedFileURL.path])
                .tag(node.url)
                .id(node.url)
                .contextMenu { FileContextMenu(url: node.url) }
        }
    }

    private var isExpanded: Binding<Bool> {
        let path = node.url.standardizedFileURL.path
        return Binding(
            get: { expanded.contains(path) },
            set: { if $0 { expanded.insert(path) } else { expanded.remove(path) } }
        )
    }
}

private struct FileContextMenu: View {
    let url: URL
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        Button("New File…") { ws.promptNewFile(in: url) }
        Button("New Folder…") { ws.promptNewFolder(in: url) }
        Divider()
        Button("Rename…") { ws.promptRename(url) }
        Button("Move to Trash…") { ws.confirmMoveToTrash(url) }
        Divider()
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        Button("Copy Path") { copy(url.path) }
        if let root = ws.rootURL(containing: url), url.path.hasPrefix(root.path + "/") {
            Button("Copy Relative Path") { copy(String(url.path.dropFirst(root.path.count + 1))) }
        }
    }

    private func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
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
