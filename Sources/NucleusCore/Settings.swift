// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// User configuration, stored as JSON at `~/.nucleus/config.json`.
/// Any key may be omitted; missing keys fall back to defaults so the file stays short.
public struct EditorSettings: Codable, Equatable, Sendable {
    public var theme: String = "One Dark"
    public var fontName: String = "SF Mono"
    public var fontSize: Double = 13
    public var tabWidth: Int = 4
    public var insertSpaces: Bool = true
    public var showLineNumbers: Bool = true
    public var showGitGutter: Bool = true
    public var wrapLines: Bool = false
    public var highlightCurrentLine: Bool = true
    public var autosave: Bool = false
    /// Where the terminal panel opens: "bottom" or "left".
    public var terminalPosition: String = "bottom"
    /// Glob-free name list hidden from the file tree.
    public var ignoredNames: [String] = [".git", ".DS_Store", "node_modules", ".build", "DerivedData"]

    public init() {}

    enum CodingKeys: String, CodingKey {
        case theme, fontName, fontSize, tabWidth, insertSpaces, showLineNumbers,
             showGitGutter, wrapLines, highlightCurrentLine, autosave, ignoredNames, terminalPosition
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = EditorSettings()
        theme = try c.decodeIfPresent(String.self, forKey: .theme) ?? d.theme
        fontName = try c.decodeIfPresent(String.self, forKey: .fontName) ?? d.fontName
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? d.fontSize
        tabWidth = try c.decodeIfPresent(Int.self, forKey: .tabWidth) ?? d.tabWidth
        insertSpaces = try c.decodeIfPresent(Bool.self, forKey: .insertSpaces) ?? d.insertSpaces
        showLineNumbers = try c.decodeIfPresent(Bool.self, forKey: .showLineNumbers) ?? d.showLineNumbers
        showGitGutter = try c.decodeIfPresent(Bool.self, forKey: .showGitGutter) ?? d.showGitGutter
        wrapLines = try c.decodeIfPresent(Bool.self, forKey: .wrapLines) ?? d.wrapLines
        highlightCurrentLine = try c.decodeIfPresent(Bool.self, forKey: .highlightCurrentLine) ?? d.highlightCurrentLine
        autosave = try c.decodeIfPresent(Bool.self, forKey: .autosave) ?? d.autosave
        ignoredNames = try c.decodeIfPresent([String].self, forKey: .ignoredNames) ?? d.ignoredNames
        terminalPosition = try c.decodeIfPresent(String.self, forKey: .terminalPosition) ?? d.terminalPosition
    }
}

/// Paths for everything Nucleus keeps in the user's home folder.
public enum NucleusPaths {
    public static var home: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".nucleus", isDirectory: true)
    }
    public static var config: URL { home.appendingPathComponent("config.json") }
    public static var themes: URL { home.appendingPathComponent("themes", isDirectory: true) }
    public static var packages: URL { home.appendingPathComponent("packages", isDirectory: true) }

    public static func ensureExists() {
        let fm = FileManager.default
        for dir in [home, themes, packages] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
}

public enum SettingsStore {
    public static func load(from url: URL = NucleusPaths.config) -> EditorSettings {
        guard let data = try? Data(contentsOf: url) else { return EditorSettings() }
        return (try? JSONDecoder().decode(EditorSettings.self, from: data)) ?? EditorSettings()
    }

    public static func save(_ settings: EditorSettings, to url: URL = NucleusPaths.config) throws {
        NucleusPaths.ensureExists()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: url, options: .atomic)
    }

    /// Writes a default config the first time Nucleus runs, so users can find and edit it.
    public static func bootstrapIfNeeded() {
        NucleusPaths.ensureExists()
        if !FileManager.default.fileExists(atPath: NucleusPaths.config.path) {
            try? save(EditorSettings())
        }
    }
}
