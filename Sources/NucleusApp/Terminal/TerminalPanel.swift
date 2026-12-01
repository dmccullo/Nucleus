// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

/// The terminal panel: a header with the shell's folder and controls, then the terminal.
struct TerminalPanel: View {
    @EnvironmentObject private var ws: Workspace
    @ObservedObject var session: TerminalSession

    var body: some View {
        let theme = ws.theme
        VStack(spacing: 0) {
            header
            TerminalHostView(session: session, theme: theme, settings: ws.settings)
                .padding(.leading, 6)
                .clipped()
        }
        .background(Color(hex: theme.ui.background))
    }

    private var header: some View {
        let theme = ws.theme
        let isLeft = ws.settings.terminalPosition == "left"
        return HStack(spacing: 10) {
            Image(systemName: "terminal")
            Text((session.directory as NSString).abbreviatingWithTildeInPath)
                .lineLimit(1)
                .truncationMode(.head)
                .help(session.directory)
            if !session.isRunning {
                Text("exited").foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button { ws.runActiveFile() } label: { Image(systemName: "play.fill") }
                .help("Run the current file (⌘R)")
                .disabled(ws.activeDocument?.url == nil)
            Button { ws.terminalGoToFileFolder() } label: { Image(systemName: "folder") }
                .help("Change to the current file's folder")
            Button { ws.startNewTerminal() } label: { Image(systemName: "plus") }
                .help("New terminal in the current file's folder")
            Button { ws.toggleTerminalPosition() } label: {
                Image(systemName: isLeft ? "rectangle.bottomthird.inset.filled" : "rectangle.leftthird.inset.filled")
            }
            .help(isLeft ? "Move the terminal to the bottom" : "Move the terminal to the left")
            Button { ws.hideTerminal() } label: { Image(systemName: "xmark") }
                .help("Hide the terminal (⌃`)")
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .foregroundStyle(Color(hex: theme.ui.foreground).opacity(0.8))
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Color(hex: theme.ui.sidebar))
        .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: theme.ui.border)).frame(height: 1) }
    }
}

/// Hosts the session's SwiftTerm view. The same view moves between the bottom and
/// left positions, so the shell keeps running.
struct TerminalHostView: NSViewRepresentable {
    let session: TerminalSession
    let theme: Theme
    let settings: EditorSettings

    func makeNSView(context: Context) -> NSView {
        session.apply(theme: theme, settings: settings)
        return session.view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        session.apply(theme: theme, settings: settings)
    }
}

/// A thin draggable divider for resizing a panel's height (dragging up makes it taller).
struct HeightResizeHandle: View {
    @Binding var height: CGFloat
    let range: ClosedRange<CGFloat>
    @EnvironmentObject private var ws: Workspace
    @State private var startHeight: CGFloat?

    var body: some View {
        Rectangle()
            .fill(Color(hex: ws.theme.ui.border))
            .frame(height: 1)
            .overlay(
                Color.clear
                    .frame(height: 7)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { value in
                                let start = startHeight ?? height
                                startHeight = start
                                height = min(range.upperBound, max(range.lowerBound, start - value.translation.height))
                            }
                            .onEnded { _ in startHeight = nil }
                    )
            )
    }
}
