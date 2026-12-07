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

    /// Teal and orange on sand — a sun-bleached, mid-century desert palette.
    static let desertMotel = Theme(
        name: "Desert Motel",
        isDark: false,
        ui: .init(
            background: "#F7EBD3", foreground: "#34484D", sidebar: "#A9DDD6",
            gutter: "#F7EBD3", gutterText: "#B59F7E", selection: "#F6C9A0",
            currentLine: "#F2E2C4", cursor: "#E5672F", tabActive: "#F7EBD3",
            tabInactive: "#EFDDBB", border: "#D9C49F", accent: "#E5672F",
            gitAdded: "#4E9F8C", gitModified: "#D9932F", gitDeleted: "#C8513F"
        ),
        syntax: [
            "keyword": "#D45A2A", "string": "#3E8F84", "comment": "#A69479",
            "number": "#C77D2E", "type": "#2F7E8C", "function": "#2B6E8A",
            "constant": "#C77D2E", "operator": "#8C6E4A", "tag": "#D45A2A",
            "attribute": "#B7792A", "variable": "#9C4F5A", "punctuation": "#5E6B66"
        ]
    )

    /// Desert Motel after sundown: deep teal with orange and sand.
    static let desertNight = Theme(
        name: "Desert Night",
        isDark: true,
        ui: .init(
            background: "#183236", foreground: "#F1E4CC", sidebar: "#13292C",
            gutter: "#183236", gutterText: "#4F7470", selection: "#2F5552",
            currentLine: "#1E3C40", cursor: "#F4924A", tabActive: "#183236",
            tabInactive: "#13292C", border: "#0E1F21", accent: "#F4924A",
            gitAdded: "#7FD1B9", gitModified: "#F2C46D", gitDeleted: "#F07B6B"
        ),
        syntax: [
            "keyword": "#F4924A", "string": "#8ED8C8", "comment": "#5F8884",
            "number": "#F6C177", "type": "#7FCFE0", "function": "#F2D6A2",
            "constant": "#F6C177", "operator": "#E8A87C", "tag": "#F4924A",
            "attribute": "#F6C177", "variable": "#F4A6A6", "punctuation": "#C9BBA4"
        ]
    )

    /// Groovy Cool, by dmccullo (issue #1): ocean teal and blues with tangerine accents.
    static let groovyCool = Theme(
        name: "Groovy Cool",
        isDark: true,
        ui: .init(
            background: "#21657D", foreground: "#DFD6CE", sidebar: "#007C99",
            gutter: "#318891", gutterText: "#F16122", selection: "#328893",
            currentLine: "#1A5870", cursor: "#F27A38", tabActive: "#F16122",
            tabInactive: "#105981", border: "#0E1F21", accent: "#F16122",
            gitAdded: "#7FD1B9", gitModified: "#F2C46D", gitDeleted: "#F07B6B"
        ),
        syntax: [
            "keyword": "#F4924A", "string": "#8ED8C8", "comment": "#A6D0C3",
            "number": "#F6C177", "type": "#7FCFE0", "function": "#F2D6A2",
            "constant": "#F6C177", "operator": "#E8A87C", "tag": "#F4924A",
            "attribute": "#F6C177", "variable": "#F4A6A6", "punctuation": "#C9BBA4"
        ]
    )

    /// A deep, near-black dark theme with bright, high-contrast syntax colours.
    static let midnight = Theme(
        name: "Midnight",
        isDark: true,
        ui: .init(
            background: "#0D1117", foreground: "#C9D1D9", sidebar: "#010409",
            gutter: "#0D1117", gutterText: "#3D444D", selection: "#264F78",
            currentLine: "#161B22", cursor: "#58A6FF", tabActive: "#0D1117",
            tabInactive: "#010409", border: "#21262D", accent: "#58A6FF",
            gitAdded: "#3FB950", gitModified: "#D29922", gitDeleted: "#F85149"
        ),
        syntax: [
            "keyword": "#FF7B72", "string": "#A5D6FF", "comment": "#8B949E",
            "number": "#79C0FF", "type": "#FFA657", "function": "#D2A8FF",
            "constant": "#79C0FF", "operator": "#FF7B72", "tag": "#7EE787",
            "attribute": "#79C0FF", "variable": "#FFA657", "punctuation": "#C9D1D9"
        ]
    )

    static let builtIn: [Theme] = [.oneDark, .oneLight, .midnight, .desertMotel, .desertNight, .groovyCool]

    /// Every syntax scope a theme can colour, in display order.
    static let scopes = ["keyword", "string", "comment", "number", "type", "function",
                         "constant", "operator", "tag", "attribute", "variable", "punctuation"]

    var isBuiltIn: Bool { Theme.builtIn.contains { $0.name == name } }

    /// "#RRGGBB" or "#RRGGBBAA".
    static func isValidHex(_ hex: String) -> Bool {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        return (digits.count == 6 || digits.count == 8) && digits.allSatisfy(\.isHexDigit)
    }

    /// Every colour in the theme, for validation.
    var allColors: [String] {
        let u = ui
        return [u.background, u.foreground, u.sidebar, u.gutter, u.gutterText, u.selection,
                u.currentLine, u.cursor, u.tabActive, u.tabInactive, u.border, u.accent,
                u.gitAdded, u.gitModified, u.gitDeleted] + Array(syntax.values)
    }

    /// A file-name-safe slug: "Desert Night" → "desert-night".
    var fileSlug: String {
        let allowed = name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let slug = String(allowed).split(separator: "-").joined(separator: "-")
        return slug.isEmpty ? "theme" : slug
    }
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
