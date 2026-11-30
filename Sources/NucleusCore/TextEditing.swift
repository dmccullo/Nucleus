// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// Pure text transformations behind editor commands. Kept free of AppKit so they're
/// unit-testable and reusable on iPad.
public enum TextEditing {
    /// Toggles a line comment on every line touched by `range`.
    /// Returns the replacement text and the range of lines it replaces.
    public static func toggleLineComment(in text: String, range: NSRange,
                                         token: String) -> (replacement: String, linesRange: NSRange) {
        let ns = text as NSString
        let linesRange = ns.lineRange(for: range)
        let block = ns.substring(with: linesRange)
        var lines = block.components(separatedBy: "\n")
        let trailingNewline = block.hasSuffix("\n")
        if trailingNewline { lines.removeLast() }

        let nonBlank = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let allCommented = !nonBlank.isEmpty && nonBlank.allSatisfy {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix(token)
        }
        // Comment at the smallest indentation so the block stays aligned.
        let indent = nonBlank.map { $0.prefix(while: { $0 == " " || $0 == "\t" }).count }.min() ?? 0

        let out = lines.map { line -> String in
            if line.trimmingCharacters(in: .whitespaces).isEmpty { return line }
            if allCommented {
                guard let r = line.range(of: token) else { return line }
                let offset = line.distance(from: line.startIndex, to: r.lowerBound)
                var s = line
                s.removeSubrange(r)
                let i = s.index(s.startIndex, offsetBy: offset)
                if i < s.endIndex && s[i] == " " { s.remove(at: i) }
                return s
            } else {
                let idx = line.index(line.startIndex, offsetBy: min(indent, line.count))
                return String(line[..<idx]) + token + " " + String(line[idx...])
            }
        }
        return (out.joined(separator: "\n") + (trailingNewline ? "\n" : ""), linesRange)
    }

    /// Duplicates the lines touched by `range`, placing the copy below.
    public static func duplicateLines(in text: String, range: NSRange) -> (replacement: String, linesRange: NSRange) {
        let ns = text as NSString
        let linesRange = ns.lineRange(for: range)
        let block = ns.substring(with: linesRange)
        // The last line of a file has no trailing newline, so add one between the copies.
        let replacement = block.hasSuffix("\n") ? block + block : block + "\n" + block
        return (replacement, linesRange)
    }

    /// UTF-16 offsets where each line starts. Always begins with 0; a trailing newline
    /// produces a final entry equal to the text length (the empty last line).
    public static func lineStarts(of text: String) -> [Int] {
        let ns = text as NSString
        let length = ns.length
        var starts = [0]
        guard length > 0 else { return starts }
        var buffer = [unichar](repeating: 0, count: length)
        ns.getCharacters(&buffer, range: NSRange(location: 0, length: length))
        for i in 0..<length where buffer[i] == 10 { starts.append(i + 1) }
        return starts
    }

    /// Index into `lineStarts` of the line containing `location` (binary search).
    public static func lineIndex(for location: Int, lineStarts: [Int]) -> Int {
        var lo = 0, hi = lineStarts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if lineStarts[mid] <= location { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// 1-based line number containing UTF-16 offset `location`.
    public static func lineNumber(at location: Int, in text: String) -> Int {
        let ns = text as NSString
        let end = min(max(0, location), ns.length)
        var line = 1
        var i = 0
        while i < end {
            if ns.character(at: i) == 10 { line += 1 }
            i += 1
        }
        return line
    }
}
