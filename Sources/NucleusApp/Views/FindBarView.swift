// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import SwiftUI
import NucleusCore

/// Nucleus's find & replace bar (⌘F / ⌥⌘F), shown above the editor — Atom-style.
struct FindBarView: View {
    @EnvironmentObject private var ws: Workspace
    @FocusState private var focus: Field?

    private enum Field { case find, replace }

    var body: some View {
        let theme = ws.theme
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    ws.findBarMode = ws.findBarMode == .replace ? .find : .replace
                } label: {
                    Image(systemName: ws.findBarMode == .replace ? "chevron.down" : "chevron.right")
                        .frame(width: 12)
                }
                .help("Toggle Replace (⌥⌘F)")

                field("Find", text: $ws.findQuery, focused: .find)
                    .onSubmit { ws.findNext() }

                Text(status)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(ws.findInvalidRegex || (ws.findTotal == 0 && !ws.findQuery.isEmpty)
                                     ? Color(hex: theme.ui.gitDeleted) : .secondary)
                    .frame(minWidth: 74, alignment: .trailing)

                option("Aa", isOn: $ws.findOptions.caseSensitive, help: "Match Case")
                option(".*", isOn: $ws.findOptions.useRegex, help: "Use Regular Expression ($1 in Replace)")
                option("\\b", isOn: $ws.findOptions.wholeWord, help: "Whole Word")

                Button { ws.findPrevious() } label: { Image(systemName: "chevron.up") }
                    .help("Find Previous (⇧⌘G)")
                Button { ws.findNext() } label: { Image(systemName: "chevron.down") }
                    .help("Find Next (⌘G)")
                Button { ws.closeFind() } label: { Image(systemName: "xmark") }
                    .help("Close (Esc)")
            }

            if ws.findBarMode == .replace {
                HStack(spacing: 6) {
                    Spacer().frame(width: 12 + 6)
                    field("Replace", text: $ws.replaceText, focused: .replace)
                        .onSubmit { ws.replaceCurrent() }
                    Button("Replace") { ws.replaceCurrent() }
                        .disabled(ws.findTotal == 0)
                    Button("Replace All") { ws.replaceAll() }
                        .disabled(ws.findTotal == 0)
                }
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(hex: theme.ui.sidebar))
        .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: theme.ui.border)).frame(height: 1) }
        .onChange(of: ws.findQuery) { _, _ in ws.runSearch() }
        .onChange(of: ws.findOptions) { _, _ in ws.runSearch() }
        .onChange(of: ws.findFocusRequest) { _, _ in focus = .find }
        .onChange(of: ws.findBarMode) { _, mode in if mode == .replace { focus = .replace } }
        .onAppear { focus = .find }
        .onExitCommand { ws.closeFind() }
    }

    private var status: String {
        if ws.findInvalidRegex { return "Invalid regex" }
        if ws.findQuery.isEmpty { return "" }
        if ws.findTotal == 0 { return "No results" }
        if let current = ws.findCurrent { return "\(current + 1) of \(ws.findTotal)" }
        return "\(ws.findTotal) found"
    }

    private func field(_ placeholder: String, text: Binding<String>, focused: Field) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.system(.body, design: .monospaced))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(hex: ws.theme.ui.background), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5)
                .stroke(focus == focused ? Color(hex: ws.theme.ui.accent) : Color(hex: ws.theme.ui.border)))
            .focused($focus, equals: focused)
    }

    private func option(_ label: String, isOn: Binding<Bool>, help: String) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .frame(width: 24, height: 20)
                .background(isOn.wrappedValue ? Color(hex: ws.theme.ui.accent).opacity(0.35) : .clear,
                            in: RoundedRectangle(cornerRadius: 4))
        }
        .help(help)
    }
}
