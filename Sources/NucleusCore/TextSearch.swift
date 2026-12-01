// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

public struct FindOptions: Equatable, Sendable {
    public var caseSensitive = false
    public var useRegex = false
    public var wholeWord = false

    public init(caseSensitive: Bool = false, useRegex: Bool = false, wholeWord: Bool = false) {
        self.caseSensitive = caseSensitive
        self.useRegex = useRegex
        self.wholeWord = wholeWord
    }
}

/// Find and replace over plain text. Ranges are UTF-16 (`NSRange`) to match TextKit.
public enum TextSearch {
    /// Builds the regex for a query; nil when the query is empty or an invalid regex.
    public static func regex(for query: String, options: FindOptions) -> NSRegularExpression? {
        guard !query.isEmpty else { return nil }
        var pattern = options.useRegex ? query : NSRegularExpression.escapedPattern(for: query)
        if options.wholeWord { pattern = "\\b(?:" + pattern + ")\\b" }
        var flags: NSRegularExpression.Options = []
        if !options.caseSensitive { flags.insert(.caseInsensitive) }
        return try? NSRegularExpression(pattern: pattern, options: flags)
    }

    /// All non-empty matches, or nil if the query is an invalid regular expression.
    public static func matches(of query: String, in text: String, options: FindOptions) -> [NSRange]? {
        guard !query.isEmpty else { return [] }
        guard let regex = regex(for: query, options: options) else { return nil }
        let full = NSRange(location: 0, length: (text as NSString).length)
        return regex.matches(in: text, range: full).map(\.range).filter { $0.length > 0 }
    }

    /// The text that replaces the match at `range`. With regex on, `$1` etc. refer to
    /// capture groups; otherwise `replacement` is used literally.
    public static func replacement(forMatchAt range: NSRange, in text: String, query: String,
                                   replacement: String, options: FindOptions) -> String {
        guard options.useRegex, let regex = regex(for: query, options: options),
              let match = regex.firstMatch(in: text, range: range), match.range == range
        else { return replacement }
        return regex.replacementString(for: match, in: text, offset: 0, template: replacement)
    }

    /// Replaces every match. Returns the new text and how many replacements were made.
    public static func replaceAll(in text: String, query: String, replacement: String,
                                  options: FindOptions) -> (text: String, count: Int) {
        guard let regex = regex(for: query, options: options) else { return (text, 0) }
        let full = NSRange(location: 0, length: (text as NSString).length)
        let count = regex.matches(in: text, range: full).filter { $0.range.length > 0 }.count
        guard count > 0 else { return (text, 0) }
        let template = options.useRegex ? replacement : NSRegularExpression.escapedTemplate(for: replacement)
        let result = regex.stringByReplacingMatches(in: text, range: full, withTemplate: template)
        return (result, count)
    }
}
