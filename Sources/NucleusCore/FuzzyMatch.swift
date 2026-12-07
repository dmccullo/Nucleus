// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// Subsequence fuzzy matcher used by the command palette and "Go to File".
/// "tgsb" matches "Toggle Sidebar"; consecutive and word-start hits score higher.
public enum FuzzyMatch {
    /// Returns a score (higher is better) or nil if `query` isn't a subsequence of `candidate`.
    public static func score(_ query: String, in candidate: String) -> Int? {
        let q = Array(query.lowercased().filter { !$0.isWhitespace })
        if q.isEmpty { return 0 }
        let c = Array(candidate)
        let lower = Array(candidate.lowercased())
        guard lower.count == c.count else {
            // Lower-casing changed the length (rare Unicode case); fall back to plain contains.
            return candidate.lowercased().contains(String(q)) ? 1 : nil
        }

        var score = 0
        var qi = 0
        var lastMatch = -2
        for (i, ch) in lower.enumerated() where qi < q.count {
            guard ch == q[qi] else { continue }
            var bonus = 1
            if i == lastMatch + 1 { bonus += 5 }                    // consecutive
            if i == 0 { bonus += 8 }                                // very start
            else {
                let prev = c[i - 1]
                if prev == " " || prev == "/" || prev == "_" || prev == "-" || prev == "." || prev == ":" {
                    bonus += 6                                      // word start
                } else if c[i].isUppercase && prev.isLowercase {
                    bonus += 4                                      // camelCase hump
                }
            }
            score += bonus
            lastMatch = i
            qi += 1
        }
        guard qi == q.count else { return nil }
        return score - max(0, c.count - q.count) / 8               // prefer shorter candidates
    }

    /// The character offsets in `candidate` that `query` matches (for highlighting),
    /// or nil if it doesn't match. Prefers a run of consecutive letters (a plain
    /// substring) and otherwise takes the first letter-by-letter match.
    public static func matchedIndices(_ query: String, in candidate: String) -> [Int]? {
        let q = Array(query.lowercased().filter { !$0.isWhitespace })
        if q.isEmpty { return [] }
        let lower = Array(candidate.lowercased())
        guard lower.count == candidate.count, q.count <= lower.count else { return nil }
        for start in 0...(lower.count - q.count) where Array(lower[start..<(start + q.count)]) == q {
            return Array(start..<(start + q.count))
        }
        var indices: [Int] = []
        var qi = 0
        for (i, ch) in lower.enumerated() where qi < q.count && ch == q[qi] {
            indices.append(i)
            qi += 1
        }
        return qi == q.count ? indices : nil
    }

    /// Filters and sorts `items` by fuzzy score against `query`.
    public static func filter<T>(_ items: [T], query: String, key: (T) -> String) -> [T] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { return items }
        return items
            .compactMap { item in score(query, in: key(item)).map { (item, $0) } }
            .sorted { $0.1 > $1.1 }
            .map { $0.0 }
    }
}
