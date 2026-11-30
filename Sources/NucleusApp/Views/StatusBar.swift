// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import SwiftUI
import NucleusCore

struct StatusBar: View {
    @EnvironmentObject private var ws: Workspace
    @ObservedObject var status: EditorStatus

    var body: some View {
        let theme = ws.theme
        HStack(spacing: 14) {
            Text(activePath)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer()
            if ws.activeDocument != nil {
                Button { ws.togglePalette(.goToLine) } label: {
                    Text(status.selectionLength > 0
                         ? "Ln \(status.line), Col \(status.column) (\(status.selectionLength) selected)"
                         : "Ln \(status.line), Col \(status.column)")
                }
                Text(ws.settings.insertSpaces ? "Spaces: \(ws.settings.tabWidth)" : "Tabs")
                Text("UTF-8")
                Text(ws.activeDocument?.languageName ?? "")
            }
            if let branch = ws.branch {
                Button { ws.showGitPanel.toggle() } label: {
                    Label {
                        Text(ws.gitFiles.isEmpty ? branch : "\(branch) · \(ws.gitFiles.count)")
                    } icon: {
                        Image(systemName: "arrow.triangle.branch")
                    }
                }
                .help("Toggle Git Panel (⌃9)")
            }
        }
        .buttonStyle(.plain)
        .font(.caption)
        .foregroundStyle(Color(hex: theme.ui.foreground).opacity(0.75))
        .padding(.horizontal, 12)
        .frame(height: 24)
        .background(Color(hex: theme.ui.sidebar))
        .overlay(alignment: .top) { Rectangle().fill(Color(hex: theme.ui.border)).frame(height: 1) }
    }

    private var activePath: String {
        guard let url = ws.activeDocument?.url else { return ws.activeDocument == nil ? "" : "untitled" }
        if let root = ws.rootURL, url.path.hasPrefix(root.path + "/") {
            return String(url.path.dropFirst(root.path.count + 1))
        }
        return (url.path as NSString).abbreviatingWithTildeInPath
    }
}
