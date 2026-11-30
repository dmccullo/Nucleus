// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// A colour theme. Colours are hex strings ("#RRGGBB" or "#RRGGBBAA") so themes are
/// plain JSON files that anyone can write. Drop one into `~/.nucleus/themes/`.
public struct Theme: Codable, Equatable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var isDark: Bool
    public var ui: UIColors
    /// Syntax scope → hex colour. Scopes: keyword, string, comment, number, type,
    /// function, constant, operator, tag, attribute, variable, punctuation.
    public var syntax: [String: String]

    public struct UIColors: Codable, Equatable, Sendable {
        public var background: String
        public var foreground: String
        public var sidebar: String
        public var gutter: String
        public var gutterText: String
        public var selection: String
        public var currentLine: String
        public var cursor: String
        public var tabActive: String
        public var tabInactive: String
        public var border: String
        public var accent: String
        public var gitAdded: String
        public var gitModified: String
        public var gitDeleted: String
    }

    public init(name: String, isDark: Bool, ui: UIColors, syntax: [String: String]) {
        self.name = name
        self.isDark = isDark
        self.ui = ui
        self.syntax = syntax
    }

    /// Colour for a scope, falling back from "keyword.control" → "keyword" → foreground.
    public func color(forScope scope: String) -> String {
        var s = scope
        while true {
            if let c = syntax[s] { return c }
            guard let dot = s.lastIndex(of: ".") else { return ui.foreground }
            s = String(s[..<dot])
        }
    }
}

public extension Theme {
    /// Inspired by Atom's classic One Dark.
    static let oneDark = Theme(
        name: "One Dark",
        isDark: true,
        ui: .init(
            background: "#282C34", foreground: "#ABB2BF", sidebar: "#21252B",
            gutter: "#282C34", gutterText: "#4B5263", selection: "#3E4451",
            currentLine: "#2C313C", cursor: "#528BFF", tabActive: "#282C34",
            tabInactive: "#21252B", border: "#181A1F", accent: "#528BFF",
            gitAdded: "#73C991", gitModified: "#E2C08D", gitDeleted: "#E06C75"
        ),
        syntax: [
            "keyword": "#C678DD", "string": "#98C379", "comment": "#5C6370",
            "number": "#D19A66", "type": "#E5C07B", "function": "#61AFEF",
            "constant": "#D19A66", "operator": "#56B6C2", "tag": "#E06C75",
            "attribute": "#D19A66", "variable": "#E06C75", "punctuation": "#ABB2BF"
        ]
    )

    /// Inspired by Atom's classic One Light.
    static let oneLight = Theme(
        name: "One Light",
        isDark: false,
        ui: .init(
            background: "#FAFAFA", foreground: "#383A42", sidebar: "#EAEAEB",
            gutter: "#FAFAFA", gutterText: "#9D9D9F", selection: "#E5E5E6",
            currentLine: "#F2F2F2", cursor: "#526FFF", tabActive: "#FAFAFA",
            tabInactive: "#EAEAEB", border: "#DBDBDC", accent: "#526FFF",
            gitAdded: "#50A14F", gitModified: "#C18401", gitDeleted: "#E45649"
        ),
        syntax: [
            "keyword": "#A626A4", "string": "#50A14F", "comment": "#A0A1A7",
            "number": "#986801", "type": "#C18401", "function": "#4078F2",
            "constant": "#986801", "operator": "#0184BC", "tag": "#E45649",
            "attribute": "#986801", "variable": "#E45649", "punctuation": "#383A42"
        ]
    )

    static let builtIn: [Theme] = [.oneDark, .oneLight]
}

public enum ThemeStore {
    /// Built-in themes plus any valid JSON themes in the user's themes folder.
    public static func all(userThemesDirectory: URL = NucleusPaths.themes) -> [Theme] {
        var themes = Theme.builtIn
        let files = (try? FileManager.default.contentsOfDirectory(
            at: userThemesDirectory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            if let data = try? Data(contentsOf: file),
               let theme = try? JSONDecoder().decode(Theme.self, from: data) {
                themes.removeAll { $0.name == theme.name }
                themes.append(theme)
            }
        }
        return themes
    }

    public static func named(_ name: String, in themes: [Theme]) -> Theme {
        themes.first { $0.name == name } ?? .oneDark
    }
}
