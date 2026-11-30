// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// A coloured span. Ranges are UTF-16 (`NSRange`) so they map straight onto
/// `NSTextStorage` / `NSAttributedString` on macOS and iOS.
public struct Token: Equatable, Sendable {
    public var range: NSRange
    public var scope: String

    public init(range: NSRange, scope: String) {
        self.range = range
        self.scope = scope
    }
}

/// Turns text into tokens using a `Grammar`. Regexes are compiled once and cached.
public final class Highlighter: @unchecked Sendable {
    public let grammar: Grammar
    private let compiled: [(rule: Grammar.Rule, regex: NSRegularExpression)]

    /// Documents larger than this (in UTF-16 units) are not highlighted, to keep typing snappy.
    public static let maxLength = 2_000_000

    public init(grammar: Grammar) {
        self.grammar = grammar
        self.compiled = grammar.rules.compactMap { rule in
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: []) else {
                // A bad pattern in a third-party grammar must not crash the editor.
                return nil
            }
            return (rule, regex)
        }
    }

    public func tokens(in text: String) -> [Token] {
        let ns = text as NSString
        guard ns.length <= Self.maxLength else { return [] }
        let full = NSRange(location: 0, length: ns.length)
        var claimed = IndexSet()
        var tokens: [Token] = []

        for (rule, regex) in compiled {
            regex.enumerateMatches(in: text, options: [], range: full) { match, _, _ in
                guard let match, rule.group < match.numberOfRanges else { return }
                let r = match.range(at: rule.group)
                guard r.location != NSNotFound, r.length > 0 else { return }
                let span = r.location..<(r.location + r.length)
                guard !claimed.intersects(integersIn: span) else { return }
                claimed.insert(integersIn: span)
                tokens.append(Token(range: r, scope: rule.scope))
            }
        }
        return tokens.sorted { $0.range.location < $1.range.location }
    }
}
