// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// A named action, like Atom's commands ("editor:toggle-line-comments").
/// Everything in the command palette — built-in or from a package — is one of these.
public struct EditorCommand: Identifiable {
    /// Unique id in `namespace:action-name` form.
    public let id: String
    /// Human title for the palette, e.g. "Editor: Toggle Line Comments".
    public let title: String
    /// Display-only shortcut hint, e.g. "⌘/".
    public let shortcut: String?
    /// Which package registered it ("core" for built-ins).
    public let source: String
    public let action: () -> Void

    public init(id: String, title: String? = nil, shortcut: String? = nil,
                source: String = "core", action: @escaping () -> Void) {
        self.id = id
        self.title = title ?? EditorCommand.humanize(id)
        self.shortcut = shortcut
        self.source = source
        self.action = action
    }

    /// "git:stage-all" → "Git: Stage All"
    public static func humanize(_ id: String) -> String {
        let parts = id.split(separator: ":", maxSplits: 1).map(String.init)
        func titleCase(_ s: String) -> String {
            s.split(whereSeparator: { $0 == "-" || $0 == "_" })
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                .joined(separator: " ")
        }
        return parts.count == 2 ? "\(titleCase(parts[0])): \(titleCase(parts[1]))" : titleCase(id)
    }
}

public final class CommandRegistry {
    public private(set) var commands: [String: EditorCommand] = [:]

    public init() {}

    public func register(_ command: EditorCommand) {
        commands[command.id] = command
    }

    public func unregisterAll(from source: String) {
        commands = commands.filter { $0.value.source != source }
    }

    @discardableResult
    public func run(_ id: String) -> Bool {
        guard let cmd = commands[id] else { return false }
        cmd.action()
        return true
    }

    public func search(_ query: String) -> [EditorCommand] {
        let sorted = commands.values.sorted { $0.title < $1.title }
        return FuzzyMatch.filter(sorted, query: query, key: \.title)
    }
}
