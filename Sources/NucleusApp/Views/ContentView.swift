// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NucleusCore

struct ContentView: View {
    @EnvironmentObject private var ws: Workspace
    @State private var sidebarWidth: CGFloat = 240
    @State private var gitPanelWidth: CGFloat = 290
    @State private var terminalHeight: CGFloat = 230
    @State private var terminalWidth: CGFloat = 440

    var body: some View {
        let theme = ws.theme
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if ws.showSidebar {
                    FileTreeView()
                        .frame(width: sidebarWidth)
                    ResizeHandle(width: $sidebarWidth, range: 160...480, edge: .leading)
                }
                if ws.isTerminalVisible, ws.settings.terminalPosition == "left", let session = ws.terminalSession {
                    TerminalPanel(session: session)
                        .frame(width: terminalWidth)
                    ResizeHandle(width: $terminalWidth, range: 260...900, edge: .leading)
                }
                VStack(spacing: 0) {
                    if !ws.documents.isEmpty { TabBarView() }
                    editorArea
                    if ws.isTerminalVisible, ws.settings.terminalPosition != "left", let session = ws.terminalSession {
                        HeightResizeHandle(height: $terminalHeight, range: 100...700)
                        TerminalPanel(session: session)
                            .frame(height: terminalHeight)
                    }
                }
                if ws.showGitPanel {
                    ResizeHandle(width: $gitPanelWidth, range: 220...520, edge: .trailing)
                    GitPanel()
                        .frame(width: gitPanelWidth)
                }
            }
            StatusBar(status: ws.status)
        }
        .background(Color(hex: theme.ui.background))
        .overlay { if ws.palette != nil { searchOverlay } }
        .toolbar {
            ToolbarItem(placement: .principal) { SearchBarField(search: ws.search) }
        }
        .sheet(item: $ws.namePrompt) { prompt in
            NamePromptView(prompt: prompt)
                .environmentObject(ws)
        }
        .overlay(alignment: .bottomTrailing) { NoticesView().padding(.bottom, 34).padding(.trailing, 12) }
        .preferredColorScheme(theme.isDark ? .dark : .light)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            let workspace = ws
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in workspace.open(url) }
                }
            }
            return true
        }
    }

    @ViewBuilder private var editorArea: some View {
        if let doc = ws.activeDocument {
            if ws.findBarMode != nil { FindBarView() }
            EditorView(controller: ws.controller(for: doc), theme: ws.theme, settings: ws.settings)
                .id(doc.id)
                .clipped()
        } else {
            WelcomeView()
        }
    }

    /// The search bar's drop-down, over a dimmed editor; click outside to close.
    private var searchOverlay: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.12)
                .contentShape(Rectangle())
                .onTapGesture { ws.closeSearch() }
            SearchResultsPanel(search: ws.search)
                .padding(.top, 6)
        }
    }
}

/// A thin draggable divider for resizing side panels.
struct ResizeHandle: View {
    @Binding var width: CGFloat
    let range: ClosedRange<CGFloat>
    let edge: HorizontalEdge
    @EnvironmentObject private var ws: Workspace
    @State private var startWidth: CGFloat?

    var body: some View {
        Rectangle()
            .fill(Color(hex: ws.theme.ui.border))
            .frame(width: 1)
            .overlay(
                Color.clear
                    .frame(width: 7)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                let start = startWidth ?? width
                                startWidth = start
                                let delta = edge == .leading ? value.translation.width : -value.translation.width
                                width = min(range.upperBound, max(range.lowerBound, start + delta))
                            }
                            .onEnded { _ in startWidth = nil }
                    )
            )
    }
}

struct EditorView: NSViewRepresentable {
    let controller: EditorController
    let theme: Theme
    let settings: EditorSettings

    func makeNSView(context: Context) -> NSView {
        controller.apply(theme: theme, settings: settings)
        return controller.container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        controller.apply(theme: theme, settings: settings)
    }
}

struct NoticesView: View {
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            ForEach(ws.notices) { notice in
                HStack(spacing: 8) {
                    Image(systemName: icon(notice.kind))
                        .foregroundStyle(color(notice.kind))
                    Text(notice.message)
                        .font(.callout)
                        .lineLimit(4)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: 380, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(color(notice.kind).opacity(0.5)))
                .onTapGesture { ws.notices.removeAll { $0.id == notice.id } }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: ws.notices)
    }

    private func icon(_ kind: Notice.Kind) -> String {
        switch kind {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .error: "exclamationmark.triangle.fill"
        }
    }

    private func color(_ kind: Notice.Kind) -> Color {
        switch kind {
        case .info: .blue
        case .success: .green
        case .error: .red
        }
    }
}

struct WelcomeView: View {
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        let theme = ws.theme
        VStack(spacing: 18) {
            // The real app icon when running as Nucleus.app; a symbol under `swift run`.
            if Bundle.main.bundleIdentifier != nil {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 112, height: 112)
            } else {
                Image(systemName: "curlybraces")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(Color(hex: theme.ui.accent))
            }
            Text("Nucleus")
                .font(.system(size: 34, weight: .semibold, design: .rounded))
            Text("A hackable, native text editor for macOS.")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                row("Open Folder or File…", "⌘O", "application:open")
                row("New File", "⌘N", "application:new-file")
                row("Search Files and Commands", "⌘P", "fuzzy-finder:toggle-file-finder")
                SettingsLink {
                    rowLabel("Settings", "⌘,")
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }
        .foregroundStyle(Color(hex: theme.ui.foreground))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: theme.ui.background))
    }

    private func row(_ title: String, _ shortcut: String, _ command: String) -> some View {
        Button { ws.commands.run(command) } label: { rowLabel(title, shortcut) }
            .buttonStyle(.plain)
    }

    private func rowLabel(_ title: String, _ shortcut: String) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 40)
            Text(shortcut).foregroundStyle(.secondary).monospaced()
        }
        .frame(width: 280)
        .contentShape(Rectangle())
    }
}
