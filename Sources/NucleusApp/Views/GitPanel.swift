// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import SwiftUI
import NucleusCore

/// Stage, unstage and commit — the core of Atom's GitHub package, without the network.
struct GitPanel: View {
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        let theme = ws.theme
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if ws.repo == nil {
                notARepo
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        section("Staged Changes", files: staged, staged: true)
                        section("Changes", files: unstaged, staged: false)
                    }
                    .padding(12)
                }
                Divider()
                commitBox
            }
        }
        .background(Color(hex: theme.ui.sidebar))
        .foregroundStyle(Color(hex: theme.ui.foreground))
    }

    private var staged: [GitFileStatus] { ws.gitFiles.filter(\.isStaged) }
    private var cannotCommit: Bool {
        staged.isEmpty || ws.commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var unstaged: [GitFileStatus] { ws.gitFiles.filter { $0.isUnstaged } }

    private var header: some View {
        HStack {
            Label(ws.branch ?? "Git", systemImage: "arrow.triangle.branch")
                .font(.callout.weight(.semibold))
            if ws.roots.count > 1, let root = ws.activeRootURL {
                Text(root.lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .help("Git acts on the folder of the active tab")
            }
            Spacer()
            Button { ws.refreshGit() } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.borderless)
                .help("Refresh")
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
    }

    private var notARepo: some View {
        VStack(spacing: 12) {
            Text(ws.rootURL == nil ? "Open a folder to use Git." : "This folder isn't a Git repository.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let root = ws.rootURL {
                Button("Initialize Repository") {
                    let workspace = ws
                    Task {
                        _ = await Task.detached { GitRunner.run(["init"], in: root) }.value
                        workspace.refreshGit()
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func section(_ title: String, files: [GitFileStatus], staged: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(title) (\(files.count))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !staged && !files.isEmpty {
                    Button("Stage All") { ws.stageAll() }
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
            }
            if files.isEmpty {
                Text(staged ? "Nothing staged" : "No changes")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            ForEach(files) { file in
                HStack(spacing: 6) {
                    Text(staged ? String(file.indexStatus) : file.badge)
                        .font(.caption.monospaced().weight(.bold))
                        .foregroundStyle(color(for: staged ? String(file.indexStatus) : file.badge))
                        .frame(width: 14)
                    Text((file.path as NSString).lastPathComponent)
                        .lineLimit(1)
                    Text((file.path as NSString).deletingLastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                    Spacer(minLength: 4)
                    Button {
                        staged ? ws.unstage(file) : ws.stage(file)
                    } label: {
                        Image(systemName: staged ? "minus.circle" : "plus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help(staged ? "Unstage" : "Stage")
                }
                .font(.callout)
                .contentShape(Rectangle())
                .onTapGesture {
                    if let root = ws.repo?.root { ws.openFile(root.appendingPathComponent(file.path)) }
                }
            }
        }
    }

    private var commitBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $ws.commitMessage)
                    .font(.callout)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                if ws.commitMessage.isEmpty {
                    Text("Commit message")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 76)
            .background(Color(hex: ws.theme.ui.background), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: ws.theme.ui.border)))

            Button {
                ws.commit()
            } label: {
                Text(staged.isEmpty ? "Stage changes to commit" : "Commit to \(ws.branch ?? "HEAD")")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(cannotCommit)
            .keyboardShortcut(.return, modifiers: .command)

            Button {
                ws.commitAndPush()
            } label: {
                Text("Commit & Push").frame(maxWidth: .infinity)
            }
            .disabled(cannotCommit)
            .keyboardShortcut(.return, modifiers: [.command, .shift])
            .help("Commit, then push to the remote (⇧⌘↩)")

            if let state = ws.activeGit, state.ahead > 0 || !state.hasUpstream {
                Button {
                    ws.push()
                } label: {
                    Label(state.hasUpstream
                          ? "Push \(state.ahead) commit\(state.ahead == 1 ? "" : "s")"
                          : "Publish branch to origin",
                          systemImage: "arrow.up.circle")
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(12)
    }

    private func color(for badge: String) -> Color {
        switch badge {
        case "A", "U", "?": Color(hex: ws.theme.ui.gitAdded)
        case "D": Color(hex: ws.theme.ui.gitDeleted)
        default: Color(hex: ws.theme.ui.gitModified)
        }
    }
}
