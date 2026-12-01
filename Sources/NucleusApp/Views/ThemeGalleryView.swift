// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

/// Settings › Themes: every theme as a live preview card. Click one to use it;
/// duplicate or edit to make your own.
struct ThemeGalleryView: View {
    @EnvironmentObject private var ws: Workspace
    @State private var editing: ThemeDraft?
    @State private var pendingDelete: Theme?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Click a theme to use it. Duplicate one to make it your own.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Themes Folder") { ws.commands.run("settings-view:open-themes-folder") }
                Button("New Theme…") { editing = ThemeDraft(copyOf: ws.theme, in: ws.themes) }
                    .buttonStyle(.borderedProminent)
            }
            .padding([.horizontal, .top], 16)
            .padding(.bottom, 8)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], spacing: 16) {
                    ForEach(ws.themes) { theme in
                        ThemeCard(theme: theme, isActive: theme.name == ws.settings.theme) {
                            ws.updateSettings { $0.theme = theme.name }
                        } onEdit: {
                            editing = theme.isBuiltIn
                                ? ThemeDraft(copyOf: theme, in: ws.themes)
                                : ThemeDraft(editing: theme)
                        } onDelete: {
                            pendingDelete = theme
                        }
                    }
                }
                .padding(16)
            }
        }
        .sheet(item: $editing) { draft in
            ThemeEditorView(draft: draft)
                .environmentObject(ws)
        }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "")”?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { theme in
            Button("Move to Trash", role: .destructive) { ws.deleteTheme(theme) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The theme file goes to the Trash, so you can restore it from there.")
        }
    }
}

/// What the editor sheet is working on: a theme plus the name it had on disk.
struct ThemeDraft: Identifiable {
    let id = UUID()
    var theme: Theme
    /// The saved custom theme being edited (nil for a new or duplicated theme).
    var originalName: String?

    init(editing theme: Theme) {
        self.theme = theme
        self.originalName = theme.name
    }

    init(copyOf theme: Theme, in existing: [Theme]) {
        var copy = theme
        let base = theme.isBuiltIn ? "My \(theme.name)" : "\(theme.name) Copy"
        var name = base
        var n = 2
        while existing.contains(where: { $0.name == name }) {
            name = "\(base) \(n)"
            n += 1
        }
        copy.name = name
        self.theme = copy
        self.originalName = nil
    }
}

private struct ThemeCard: View {
    let theme: Theme
    let isActive: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ThemePreview(theme: theme)
                .frame(height: 150)
            HStack(spacing: 6) {
                Text(theme.name).font(.headline)
                if isActive {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                }
                Spacer()
                Text(theme.isBuiltIn ? "Built-in" : "Custom")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(theme.isBuiltIn ? "Duplicate" : "Edit", action: onEdit)
                    .controlSize(.small)
                if !theme.isBuiltIn {
                    Button(action: onDelete) { Image(systemName: "trash") }
                        .controlSize(.small)
                        .help("Delete \(theme.name)")
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(hovering ? 0.06 : 0.03)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(isActive ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: isActive ? 2 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture(perform: onSelect)
        .onHover { hovering = $0 }
        .help("Use \(theme.name)")
        .contextMenu {
            Button("Use \(theme.name)", action: onSelect)
            Button(theme.isBuiltIn ? "Duplicate…" : "Edit…", action: onEdit)
            if !theme.isBuiltIn {
                Divider()
                Button("Delete…", role: .destructive, action: onDelete)
            }
        }
    }
}
