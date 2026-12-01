// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// A Markdown list item recognised at the start of a line.
public struct MarkdownListItem: Equatable, Sendable {
    /// Leading whitespace.
    public var indent: String
    /// The marker as written: "-", "*", "+", "3." or "3)".
    public var marker: String
    /// True for task-list items ("- [ ] …" / "- [x] …").
    public var isTask: Bool
    /// True when nothing follows the marker (and checkbox).
    public var isEmpty: Bool

    /// What Enter should insert after a newline to continue the list.
    public var continuation: String {
        indent + MarkdownLists.nextMarker(after: marker) + " " + (isTask ? "[ ] " : "")
    }
}

public enum MarkdownLists {
    // indent, marker, then either end of text or whitespace, optional checkbox, rest.
    private static let pattern = try! NSRegularExpression(
        pattern: #"^([ \t]*)([-*+]|\d{1,9}[.)])(?:[ \t]+(\[[ xX]\][ \t]+)?(.*))?$"#)

    /// Parses the text of a line (or the part before the caret).
    public static func item(in line: String) -> MarkdownListItem? {
        let ns = line as NSString
        guard let m = pattern.firstMatch(in: line, range: NSRange(location: 0, length: ns.length))
        else { return nil }
        func group(_ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        let marker = group(2) ?? "-"
        let rest = group(4) ?? ""
        // A marker needs a following space to count ("-" alone, "2025." or "---" don't).
        let hasSpace = m.range(at: 4).location != NSNotFound
        guard hasSpace else { return nil }
        return MarkdownListItem(
            indent: group(1) ?? "",
            marker: marker,
            isTask: group(3) != nil,
            isEmpty: rest.trimmingCharacters(in: .whitespaces).isEmpty
        )
    }

    /// "-" stays "-"; "3." becomes "4."; "9)" becomes "10)".
    public static func nextMarker(after marker: String) -> String {
        guard let last = marker.last, last == "." || last == ")",
              let n = Int(marker.dropLast()) else { return marker }
        return "\(n + 1)\(last)"
    }
}
