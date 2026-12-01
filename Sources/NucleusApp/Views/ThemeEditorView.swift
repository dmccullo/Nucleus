// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import SwiftUI
import NucleusCore

/// Make or edit a theme: colour pickers on the left, a live preview on the right.
/// Save writes `~/.nucleus/themes/<name>.json`; Submit also opens a pre-filled GitHub
/// issue so the theme can be added to Nucleus.
struct ThemeEditorView: View {
    @EnvironmentObject private var ws: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var theme: Theme
    @State private var confirmingDelete = false
    private let originalName: String?

    init(draft: ThemeDraft) {
        _theme = State(initialValue: draft.theme)
        originalName = draft.originalName
    }

    private struct UIField: Identifiable {
        let id: String
        let keyPath: WritableKeyPath<Theme.UIColors, String>
    }

    private static let uiFields: [UIField] = [
        .init(id: "Background", keyPath: \.background),
        .init(id: "Text", keyPath: \.foreground),
        .init(id: "Accent", keyPath: \.accent),
        .init(id: "Cursor", keyPath: \.cursor),
        .init(id: "Selection", keyPath: \.selection),
        .init(id: "Current line", keyPath: \.currentLine),
        .init(id: "Sidebar & status bar", keyPath: \.sidebar),
        .init(id: "Gutter", keyPath: \.gutter),
        .init(id: "Line numbers", keyPath: \.gutterText),
        .init(id: "Active tab", keyPath: \.tabActive),
        .init(id: "Inactive tabs", keyPath: \.tabInactive),
        .init(id: "Borders", keyPath: \.border),
        .init(id: "Git added", keyPath: \.gitAdded),
        .init(id: "Git modified", keyPath: \.gitModified),
        .init(id: "Git deleted", keyPath: \.gitDeleted)
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Form {
                Section("Theme") {
                    TextField("Name", text: $theme.name)
                    Toggle("Dark theme", isOn: $theme.isDark)
                }
                Section("Window & editor") {
                    ForEach(Self.uiFields) { field in
                        ColorRow(label: field.id, hex: uiBinding(field.keyPath))
                    }
                }
                Section("Syntax") {
                    ForEach(Theme.scopes, id: \.self) { scope in
                        ColorRow(label: scope.capitalized, hex: syntaxBinding(scope))
                    }
                }
            }
            .formStyle(.grouped)
            .frame(width: 330)

            VStack(alignment: .leading, spacing: 12) {
                Text("Preview").font(.headline)
                ThemePreview(theme: theme, fontSize: 12)
                    .frame(height: 290)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.callout)
                }
                Text("Submitting saves the theme, then opens a pre-filled GitHub issue with its JSON so it can be added to Nucleus.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                HStack {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    if originalName != nil {
                        Button("Delete…", role: .destructive) { confirmingDelete = true }
                    }
                    Spacer()
                    Button("Submit to Nucleus…") {
                        if ws.saveTheme(theme, replacing: originalName) {
                            ws.submitTheme(theme)
                            dismiss()
                        }
                    }
                    .disabled(problem != nil)
                    Button("Save") {
                        if ws.saveTheme(theme, replacing: originalName) { dismiss() }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(problem != nil)
                }
            }
            .padding(20)
        }
        .frame(width: 860, height: 620)
        .confirmationDialog("Delete “\(originalName ?? theme.name)”?", isPresented: $confirmingDelete) {
            Button("Move to Trash", role: .destructive) {
                if let saved = ws.themes.first(where: { $0.name == originalName }) {
                    ws.deleteTheme(saved)
                }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The theme file goes to the Trash, so you can restore it from there.")
        }
    }

    /// Why the theme can't be saved yet, if anything.
    private var problem: String? {
        let name = theme.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return "Give the theme a name." }
        if Theme.builtIn.contains(where: { $0.name == name }) {
            return "“\(name)” is a built-in theme. Choose another name."
        }
        if name != originalName, ws.themes.contains(where: { $0.name == name }) {
            return "A theme called “\(name)” already exists."
        }
        if let bad = theme.allColors.first(where: { !Theme.isValidHex($0) }) {
            return "“\(bad)” isn't a colour. Use #RRGGBB."
        }
        return nil
    }

    private func uiBinding(_ keyPath: WritableKeyPath<Theme.UIColors, String>) -> Binding<String> {
        Binding(get: { theme.ui[keyPath: keyPath] }, set: { theme.ui[keyPath: keyPath] = $0 })
    }

    private func syntaxBinding(_ scope: String) -> Binding<String> {
        Binding(get: { theme.syntax[scope] ?? theme.ui.foreground }, set: { theme.syntax[scope] = $0 })
    }
}

/// A colour as an editable hex field plus a system colour picker.
private struct ColorRow: View {
    let label: String
    @Binding var hex: String

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField("", text: $hex)
                .labelsHidden()
                .font(.system(.body, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .frame(width: 84)
                .foregroundStyle(Theme.isValidHex(hex) ? Color.primary : Color.red)
            ColorPicker("", selection: Binding(
                get: { Color(hex: hex) },
                set: { hex = $0.hexString }
            ), supportsOpacity: false)
            .labelsHidden()
        }
    }
}
