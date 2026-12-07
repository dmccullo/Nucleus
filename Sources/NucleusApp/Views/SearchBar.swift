// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

/// The search field in the window's title bar. Clicking it, ⌘P, ⇧⌘P or ⌃G opens the
/// drop-down (`SearchResultsPanel`) over the editor.
struct SearchBarField: View {
    @EnvironmentObject private var ws: Workspace
    @ObservedObject var search: SearchState
    @State private var focused = false

    var body: some View {
        let theme = ws.theme
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            ToolbarSearchTextField(
                text: $search.query,
                focusRequest: ws.searchFocusRequest,
                onFocus: {
                    focused = true
                    if ws.palette == nil { ws.openSearch(.files) }
                },
                onBlur: { focused = false },
                onMove: { ws.moveSearchSelection($0) },
                onSubmit: { ws.runSearchSelection() },
                onEscape: { ws.closeSearch() }
            )
            if !focused && search.query.isEmpty {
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
        .onChange(of: search.query) { _, query in
            if focused && ws.palette == nil { ws.openSearch(query.hasPrefix(">") ? .commands : .files) }
        }
        .help("Search files and commands (⌘P) · commands (⇧⌘P) · go to line (⌃G)")
    }
}

/// An AppKit text field for the title bar. SwiftUI's `@FocusState` isn't reliable for
/// toolbar items on macOS, so a click into a SwiftUI field never opened the drop-down;
/// this field reports focus itself and handles ↑ ↓ Return and Esc.
struct ToolbarSearchTextField: NSViewRepresentable {
    @Binding var text: String
    var focusRequest: Int
    var onFocus: () -> Void
    var onBlur: () -> Void
    var onMove: (Int) -> Void
    var onSubmit: () -> Void
    var onEscape: () -> Void

    final class Field: NSTextField {
        var onFocus: (() -> Void)?
        override func becomeFirstResponder() -> Bool {
            let became = super.becomeFirstResponder()
            if became { onFocus?() }
            return became
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ToolbarSearchTextField
        var lastFocusRequest: Int
        init(_ parent: ToolbarSearchTextField) {
            self.parent = parent
            self.lastFocusRequest = parent.focusRequest
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            if parent.text != field.stringValue { parent.text = field.stringValue }
        }

        func controlTextDidEndEditing(_ note: Notification) { parent.onBlur() }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)): parent.onMove(1); return true
            case #selector(NSResponder.moveUp(_:)): parent.onMove(-1); return true
            case #selector(NSResponder.insertNewline(_:)): parent.onSubmit(); return true
            case #selector(NSResponder.cancelOperation(_:)): parent.onEscape(); return true
            default: return false
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.placeholderString = "Search files and commands"
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = context.coordinator
        field.onFocus = { [weak coordinator = context.coordinator] in coordinator?.parent.onFocus() }
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
            // Keep the caret after a ">" or ":" that ⇧⌘P / ⌃G typed in.
            if let editor = field.currentEditor() {
                editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
            }
        }
        if context.coordinator.lastFocusRequest != focusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            DispatchQueue.main.async {
                guard let window = field.window else { return }
                if field.currentEditor() == nil { window.makeFirstResponder(field) }
                if let editor = field.currentEditor() {
                    editor.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)
                }
            }
        }
    }
}

/// The drop-down under the search field: sections of files and commands, or recent
/// files and common tasks before anything is typed.
struct SearchResultsPanel: View {
    @EnvironmentObject private var ws: Workspace
    @ObservedObject var search: SearchState

    var body: some View {
        let theme = ws.theme
        let sections = search.sections
        let offsets = sectionOffsets(sections)
        let matchText = search.matchText
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(sections.enumerated()), id: \.element.id) { sectionIndex, section in
                            Text(section.title.uppercased())
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.top, 8)
                                .padding(.bottom, 3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if section.items.isEmpty {
                                Text(emptyMessage)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                            }
                            ForEach(Array(section.items.enumerated()), id: \.element.id) { i, item in
                                let index = offsets[sectionIndex] + i
                                row(item, matchText: matchText, isSelected: index == search.selection, theme: theme)
                                    .id(index)
                                    .onTapGesture { ws.run(item) }
                                    .onHover { if $0 { search.selection = index } }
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
                .onChange(of: search.selection) { _, index in proxy.scrollTo(index) }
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
        if search.query.hasPrefix(":") {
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

    /// The title with the letters that match the query in the accent colour.
    private func highlighted(_ title: String, matchText: String, theme: Theme) -> Text {
        guard !matchText.isEmpty, let indices = FuzzyMatch.matchedIndices(matchText, in: title) else {
            return Text(title)
        }
        let hits = Set(indices)
        var result = AttributedString()
        for (i, ch) in title.enumerated() {
            var piece = AttributedString(String(ch))
            if hits.contains(i) {
                piece.foregroundColor = Color(hex: theme.ui.accent)
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            result += piece
        }
        return Text(result)
    }

    private func row(_ item: SearchItem, matchText: String, isSelected: Bool, theme: Theme) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.icon)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                highlighted(item.title, matchText: matchText, theme: theme).lineLimit(1)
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
