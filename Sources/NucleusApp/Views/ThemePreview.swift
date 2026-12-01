// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import SwiftUI
import NucleusCore

/// A miniature Nucleus window drawn in a theme's colours — the "picture" of a theme
/// in the gallery and the live preview in the theme editor. Rendered, not a
/// screenshot, so it always matches the theme exactly.
struct ThemePreview: View {
    let theme: Theme
    var fontSize: CGFloat = 10

    private typealias Line = [(text: String, scope: String?)]

    private static let sample: [Line] = [
        [("// A small sample", "comment")],
        [("import", "keyword"), (" SwiftUI", "type")],
        [],
        [("struct", "keyword"), (" ", nil), ("Greeter", "type"), (" {", "punctuation")],
        [("    let", "keyword"), (" name = ", nil), ("\"Nucleus\"", "string")],
        [("    func", "keyword"), (" ", nil), ("greet", "function"), ("(", "punctuation"),
         ("times", "variable"), (": ", "punctuation"), ("Int", "type"), (") -> ", "operator"),
         ("String", "type"), (" {", "punctuation")],
        [("        return", "keyword"), (" ", nil), ("\"Hi \"", "string"), (" + ", "operator"),
         ("String", "type"), ("(", "punctuation"), ("42", "number"), (")", "punctuation")],
        [("    }", "punctuation")],
        [("}", "punctuation")]
    ]

    var body: some View {
        let ui = theme.ui
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                sidebar
                VStack(spacing: 0) {
                    tabBar
                    code
                }
            }
            statusBar
        }
        .background(Color(hex: ui.background))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: ui.border)))
        .environment(\.colorScheme, theme.isDark ? .dark : .light)
    }

    private var sidebar: some View {
        let ui = theme.ui
        return VStack(alignment: .leading, spacing: 5) {
            ForEach(0..<6, id: \.self) { i in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: i == 0 ? ui.accent : ui.foreground).opacity(i == 0 ? 0.9 : 0.35))
                        .frame(width: 7, height: 6)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: i == 2 ? ui.gitModified : ui.foreground).opacity(i == 2 ? 0.9 : 0.3))
                        .frame(width: CGFloat([34, 26, 38, 22, 30, 28][i]), height: 5)
                }
                .padding(.leading, i == 0 ? 0 : 6)
            }
            Spacer(minLength: 0)
        }
        .padding(7)
        .frame(width: 66)
        .frame(maxHeight: .infinity)
        .background(Color(hex: ui.sidebar))
    }

    private var tabBar: some View {
        let ui = theme.ui
        return HStack(spacing: 0) {
            Text("Greeter.swift")
                .font(.system(size: fontSize - 1))
                .foregroundStyle(Color(hex: ui.foreground))
                .padding(.horizontal, 8)
                .frame(maxHeight: .infinity)
                .background(Color(hex: ui.tabActive))
                .overlay(alignment: .top) { Rectangle().fill(Color(hex: ui.accent)).frame(height: 2) }
            Text("README.md")
                .font(.system(size: fontSize - 1))
                .foregroundStyle(Color(hex: ui.foreground).opacity(0.55))
                .padding(.horizontal, 8)
            Spacer(minLength: 0)
        }
        .frame(height: fontSize * 2)
        .background(Color(hex: ui.tabInactive))
    }

    private var code: some View {
        let ui = theme.ui
        return HStack(alignment: .top, spacing: 0) {
            // Gutter with a git marker on the edited line, like the real editor.
            VStack(alignment: .trailing, spacing: 1) {
                ForEach(Self.sample.indices, id: \.self) { i in
                    Text("\(i + 1)")
                        .font(.system(size: fontSize, design: .monospaced))
                        .foregroundStyle(Color(hex: i == 5 ? ui.foreground : ui.gutterText))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .overlay(alignment: .trailing) {
                            if i == 4 || i == 5 {
                                Rectangle().fill(Color(hex: i == 4 ? ui.gitAdded : ui.gitModified))
                                    .frame(width: 2).offset(x: 5)
                            }
                        }
                }
            }
            .frame(width: fontSize * 2)
            .padding(.trailing, 9)
            .padding(.vertical, 5)
            .background(Color(hex: ui.gutter))

            VStack(alignment: .leading, spacing: 1) {
                ForEach(Self.sample.indices, id: \.self) { i in
                    line(Self.sample[i])
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(i == 5 ? Color(hex: ui.currentLine) : .clear)
                }
            }
            .padding(.vertical, 5)
            .padding(.leading, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
    }

    private var statusBar: some View {
        let ui = theme.ui
        return HStack {
            Text("Ln 6, Col 9")
            Spacer()
            Text(theme.name)
        }
        .font(.system(size: fontSize - 2))
        .foregroundStyle(Color(hex: ui.foreground).opacity(0.7))
        .padding(.horizontal, 6)
        .frame(height: fontSize * 1.6)
        .background(Color(hex: ui.sidebar))
    }

    private func line(_ tokens: Line) -> Text {
        tokens.reduce(Text(" ")) { result, token in
            let hex = token.scope.map { theme.color(forScope: $0) } ?? theme.ui.foreground
            return result + Text(token.text).foregroundStyle(Color(hex: hex))
        }
        .font(.system(size: fontSize, design: .monospaced))
    }
}
