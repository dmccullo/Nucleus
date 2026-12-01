// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import SwiftUI
import NucleusCore

/// ⌘, — a friendly front-end to `~/.nucleus/config.json` plus the theme gallery.
/// Everything here is also editable as JSON, Atom-style.
struct SettingsView: View {
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            ThemeGalleryView()
                .tabItem { Label("Themes", systemImage: "paintpalette") }
                .frame(minWidth: 820, minHeight: 560)
        }
    }
}

private struct GeneralSettingsView: View {
    @EnvironmentObject private var ws: Workspace

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: binding(\.theme)) {
                    ForEach(ws.themes) { Text($0.name).tag($0.name) }
                }
                TextField("Font", text: binding(\.fontName), prompt: Text("SF Mono"))
                Stepper("Font size: \(Int(ws.settings.fontSize)) pt",
                        value: binding(\.fontSize), in: 8...36, step: 1)
                Toggle("Show line numbers", isOn: binding(\.showLineNumbers))
                Toggle("Highlight current line", isOn: binding(\.highlightCurrentLine))
                Toggle("Show git changes in gutter", isOn: binding(\.showGitGutter))
            }
            Section("Editing") {
                Stepper("Tab width: \(ws.settings.tabWidth)", value: binding(\.tabWidth), in: 1...8)
                Toggle("Insert spaces instead of tabs", isOn: binding(\.insertSpaces))
                Toggle("Soft wrap long lines", isOn: binding(\.wrapLines))
            }
            Section("Terminal") {
                Picker("Open the terminal at the", selection: binding(\.terminalPosition)) {
                    Text("Bottom").tag("bottom")
                    Text("Left").tag("left")
                }
                .pickerStyle(.segmented)
            }
            Section("Files") {
                LabeledContent("Config file") {
                    Button("Open config.json") { ws.openConfigFile() }
                }
                LabeledContent("Themes & packages") {
                    HStack {
                        Button("Themes Folder") { ws.commands.run("settings-view:open-themes-folder") }
                        Button("Packages Folder") { ws.commands.run("settings-view:open-packages-folder") }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<EditorSettings, T>) -> Binding<T> {
        Binding(
            get: { ws.settings[keyPath: keyPath] },
            set: { value in ws.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}
