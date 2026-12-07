// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

struct TabBarView: View {
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(ws.documents) { doc in
                    TabItem(document: doc, isActive: doc.id == ws.activeID)
                }
                NewTabButton()
            }
        }
        .frame(height: 34)
        .background(Color(hex: ws.theme.ui.tabInactive))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(hex: ws.theme.ui.border)).frame(height: 1)
        }
    }
}

private struct TabItem: View {
    @ObservedObject var document: EditorDocument
    let isActive: Bool
    @EnvironmentObject private var ws: Workspace
    @State private var hovering = false
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        let theme = ws.theme
        HStack(spacing: 6) {
            Image(systemName: FileIcons.symbol(for: editing ? draft : document.displayName))
                .font(.caption)
                .foregroundStyle(.secondary)
            if editing {
                TextField("Name", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($nameFocused)
                    .onSubmit(commitRename)
                    .onKeyPress(.escape) { editing = false; return .handled }
                    .onChange(of: nameFocused) { _, focused in if !focused && editing { commitRename() } }
            } else {
                Text(document.displayName)
                    .lineLimit(1)
                    .foregroundStyle(Color(hex: theme.ui.foreground).opacity(isActive ? 1 : 0.65))
                    // Like Finder: click the name of the tab you're on to rename it.
                    .onTapGesture { if isActive { startRename() } else { ws.activate(document) } }
            }
            closeButton
        }
        .font(.callout)
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(minWidth: 110, maxWidth: 220, maxHeight: .infinity)
        .background(Color(hex: isActive ? theme.ui.tabActive : theme.ui.tabInactive))
        .overlay(alignment: .top) {
            if isActive { Rectangle().fill(Color(hex: theme.ui.accent)).frame(height: 2) }
        }
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color(hex: theme.ui.border)).frame(width: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { ws.activate(document) }
        .onHover { hovering = $0 }
        .help(document.url?.path ?? "Unsaved file")
        .onChange(of: ws.renameTabRequest) { _, request in if request?.tab == document.id { startRename() } }
        .contextMenu {
            Button("Rename…") { ws.activate(document); startRename() }
            Divider()
            Button("Close Tab") { ws.close(document) }
            Button("Close Other Tabs") {
                for other in ws.documents where other.id != document.id { ws.close(other) }
            }
            if let url = document.url {
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
        }
    }

    private func startRename() {
        draft = document.displayName
        editing = true
        DispatchQueue.main.async {
            nameFocused = true
            // Select the name without its extension, like Finder.
            if let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
                let stem = (draft as NSString).deletingPathExtension
                editor.setSelectedRange(NSRange(location: 0, length: (stem as NSString).length))
            }
        }
    }

    private func commitRename() {
        guard editing else { return }
        editing = false
        if let problem = ws.renameTab(document, to: draft) {
            ws.notify(problem, .error)
        }
        ws.activeController?.focus()
    }

    /// Shows a dot for unsaved changes, turning into an ✕ on hover — Atom's behaviour.
    private var closeButton: some View {
        Button { ws.close(document) } label: {
            Group {
                if document.isDirty && !hovering {
                    Circle().frame(width: 7, height: 7)
                } else {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                }
            }
            .frame(width: 16, height: 16)
            .foregroundStyle(.secondary)
            .opacity(hovering || isActive || document.isDirty ? 1 : 0)
        }
        .buttonStyle(.plain)
    }
}

/// "+" after the last tab: a new, untitled tab (⌘T).
private struct NewTabButton: View {
    @EnvironmentObject private var ws: Workspace
    @State private var hovering = false

    var body: some View {
        Button { ws.newFile() } label: {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 30, height: 26)
                .foregroundStyle(Color(hex: ws.theme.ui.foreground).opacity(hovering ? 0.95 : 0.6))
                .background(Color(hex: ws.theme.ui.foreground).opacity(hovering ? 0.08 : 0),
                            in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .onHover { hovering = $0 }
        .help("New Tab (⌘T)")
    }
}
