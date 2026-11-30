// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import SwiftUI
import NucleusCore

/// One overlay, three modes: command palette (⇧⌘P), file finder (⌘P), go to line (⌃G).
struct CommandPalette: View {
    let mode: PaletteMode
    @EnvironmentObject private var ws: Workspace
    @State private var query = ""
    @State private var selected = 0
    @FocusState private var focused: Bool

    private struct Item: Identifiable {
        let id: String
        let title: String
        let subtitle: String?
        let shortcut: String?
        let action: () -> Void
    }

    var body: some View {
        let theme = ws.theme
        let results = items
        VStack(spacing: 0) {
            TextField(placeholder, text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .padding(12)
                .focused($focused)
                .onSubmit { run(results) }
                .onKeyPress(.downArrow) { move(1, count: results.count); return .handled }
                .onKeyPress(.upArrow) { move(-1, count: results.count); return .handled }
                .onKeyPress(.escape) { ws.palette = nil; return .handled }

            if !results.isEmpty {
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                row(item, isSelected: index == selected, theme: theme)
                                    .id(index)
                                    .onTapGesture { selected = index; run(results) }
                            }
                        }
                    }
                    .frame(maxHeight: 340)
                    .onChange(of: selected) { _, index in proxy.scrollTo(index) }
                }
            } else if !query.isEmpty {
                Divider()
                Text(mode == .goToLine ? "Type a line number" : "No matches")
                    .foregroundStyle(.secondary)
                    .padding(12)
            }
        }
        .frame(width: 580)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: theme.ui.border)))
        .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
        .onAppear { focused = true }
        .onChange(of: query) { _, _ in selected = 0 }
    }

    private var placeholder: String {
        switch mode {
        case .commands: "Search commands…"
        case .files: ws.rootURL == nil ? "Open a folder to search its files" : "Go to file…"
        case .goToLine: "Line number (of \(ws.activeController?.lineStarts.count ?? 0))"
        }
    }

    private var items: [Item] {
        switch mode {
        case .commands:
            return ws.commands.search(query).prefix(200).map { cmd in
                Item(id: cmd.id, title: cmd.title,
                     subtitle: cmd.source == "core" ? nil : cmd.source,
                     shortcut: cmd.shortcut, action: cmd.action)
            }
        case .files:
            let root = ws.rootURL?.path ?? ""
            func relative(_ url: URL) -> String {
                url.path.hasPrefix(root + "/") ? String(url.path.dropFirst(root.count + 1)) : url.path
            }
            let files = FuzzyMatch.filter(ws.allFiles, query: query) { relative($0.url) }
            return files.prefix(200).map { node in
                Item(id: node.url.path, title: node.name, subtitle: relative(node.url),
                     shortcut: nil) { ws.openFile(node.url) }
            }
        case .goToLine:
            guard let line = Int(query.trimmingCharacters(in: .whitespaces)), line > 0 else { return [] }
            return [Item(id: "line", title: "Go to line \(line)", subtitle: nil, shortcut: nil) {
                ws.activeController?.goToLine(line)
            }]
        }
    }

    private func row(_ item: Item, isSelected: Bool, theme: Theme) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                if let subtitle = item.subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if let shortcut = item.shortcut {
                Text(shortcut)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(isSelected ? Color(hex: theme.ui.accent).opacity(0.25) : .clear)
        .contentShape(Rectangle())
    }

    private func move(_ delta: Int, count: Int) {
        guard count > 0 else { return }
        selected = (selected + delta + count) % count
    }

    private func run(_ results: [Item]) {
        guard results.indices.contains(selected) else { return }
        let action = results[selected].action
        ws.palette = nil
        // Let the overlay close first so commands that open panels or focus the editor work.
        Task { @MainActor in action() }
    }
}
