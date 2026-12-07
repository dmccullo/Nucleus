// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

/// The search field in the window's title bar. Clicking it, ⌘P, ⇧⌘P or ⌃G opens the
/// drop-down (`SearchResultsPanel`) over the editor.
struct SearchBarField: View {
    @EnvironmentObject private var ws: Workspace
    @FocusState private var focused: Bool

    var body: some View {
        let theme = ws.theme
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search files and commands", text: $ws.searchQuery)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { ws.runSearchSelection() }
                .onKeyPress(.downArrow) { ws.moveSearchSelection(1); return .handled }
                .onKeyPress(.upArrow) { ws.moveSearchSelection(-1); return .handled }
                .onKeyPress(.escape) { ws.closeSearch(); focused = false; return .handled }
            if !focused && ws.searchQuery.isEmpty {
                Text("⌘P")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: 440, height: 26)
        .background(Color(hex: theme.ui.background).opacity(0.9), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7)
            .stroke(focused ? Color(hex: theme.ui.accent) : Color(hex: theme.ui.border), lineWidth: focused ? 1.5 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onChange(of: focused) { _, isFocused in
            if isFocused && ws.palette == nil { ws.openSearch(.files) }
        }
        .onChange(of: ws.searchQuery) { _, query in
            ws.searchSelection = 0
            if focused && ws.palette == nil { ws.openSearch(query.hasPrefix(">") ? .commands : .files) }
        }
        .onChange(of: ws.searchFocusRequest) { _, _ in focused = true }
        .onChange(of: ws.palette) { _, mode in if mode == nil { focused = false } }
        .help("Search files and commands (⌘P) · commands (⇧⌘P) · go to line (⌃G)")
    }
}

/// The drop-down under the search field: sections of files and commands, or recent
/// files and common tasks before anything is typed.
struct SearchResultsPanel: View {
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        let theme = ws.theme
        let sections = ws.searchSections
        let offsets = sectionOffsets(sections)
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(Array(sections.enumerated()), id: \.element.id) { sectionIndex, section in
                            Section {
                                if section.items.isEmpty {
                                    Text(emptyMessage)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                }
                                ForEach(Array(section.items.enumerated()), id: \.element.id) { i, item in
                                    let index = offsets[sectionIndex] + i
                                    row(item, isSelected: index == ws.searchSelection, theme: theme)
                                        .id(index)
                                        .onTapGesture { ws.run(item) }
                                        .onHover { if $0 { ws.searchSelection = index } }
                                }
                            } header: {
                                Text(section.title.uppercased())
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.top, 8)
                                    .padding(.bottom, 3)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.regularMaterial)
                            }
                        }
                        if sections.isEmpty {
                            Text(emptyMessage)
                                .foregroundStyle(.secondary)
                                .padding(12)
                        }
                    }
                    .padding(.bottom, 4)
                }
                .frame(maxHeight: 420)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: ws.searchSelection) { _, index in proxy.scrollTo(index) }
            }
            Divider()
            Text(ws.searchHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
        }
        .frame(width: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: theme.ui.border)))
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
    }

    private var emptyMessage: String {
        if ws.searchQuery.hasPrefix(":") {
            return ws.activeController == nil ? "Open a file first" : "Type a line number"
        }
        return "No matches"
    }

    private func sectionOffsets(_ sections: [SearchSection]) -> [Int] {
        var offsets: [Int] = []
        var total = 0
        for section in sections {
            offsets.append(total)
            total += section.items.count
        }
        return offsets
    }

    private func row(_ item: SearchItem, isSelected: Bool, theme: Theme) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.icon)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).lineLimit(1)
                if let subtitle = item.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            Spacer(minLength: 8)
            if let shortcut = item.shortcut {
                Text(shortcut)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(isSelected ? Color(hex: theme.ui.accent).opacity(0.25) : .clear)
        .contentShape(Rectangle())
    }
}

/// The sheet for typing a name: New File, New Folder, Rename.
struct NamePromptView: View {
    let prompt: NamePrompt
    @EnvironmentObject private var ws: Workspace
    @State private var name: String
    @State private var error: String?
    @FocusState private var focused: Bool

    init(prompt: NamePrompt) {
        self.prompt = prompt
        _name = State(initialValue: prompt.initialName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(prompt.title).font(.headline)
            Text(prompt.message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(confirm)
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Cancel") { ws.namePrompt = nil }
                    .keyboardShortcut(.cancelAction)
                Button(prompt.confirmTitle, action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            focused = true
            selectStem()
        }
        .onChange(of: name) { _, _ in error = nil }
    }

    private func confirm() {
        if let problem = prompt.onConfirm(name) {
            error = problem
        } else {
            ws.namePrompt = nil
        }
    }

    /// For a rename, select the name without its extension, like Finder.
    private func selectStem() {
        guard !prompt.initialName.isEmpty else { return }
        let stem = (prompt.initialName as NSString).deletingPathExtension
        DispatchQueue.main.async {
            if let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
                editor.setSelectedRange(NSRange(location: 0, length: (stem as NSString).length))
            }
        }
    }
}
