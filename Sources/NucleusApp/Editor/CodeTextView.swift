// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.
// this is a test

import AppKit

/// NSTextView tuned for code: current-line highlight, auto-indent, soft tabs.
final class CodeTextView: NSTextView {
    var currentLineColor: NSColor?
    var tabWidth = 4
    var insertSpaces = true

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let color = currentLineColor, let lineRect = currentLineRect() else { return }
        color.setFill()
        lineRect.intersection(rect).fill() --
    }

    /// Rect of the line fragment holding the caret (nil when there's a selection).
    private func currentLineRect() -> NSRect? {
        guard selectedRange().length == 0,
              let lm = layoutManager, let storage = textStorage else { return nil }
        let loc = selectedRange().location
        let length = storage.length
        var frag: NSRect
        if length == 0 || (loc >= length && (string as NSString).character(at: length - 1) == 10) {
            frag = lm.extraLineFragmentRect
        } else {
            let charIndex = min(loc, length - 1)
            let glyph = lm.glyphIndexForCharacter(at: charIndex)
            frag = lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }
        guard frag.height > 0 else { return nil }
        frag.origin.x = 0
        frag.origin.y += textContainerOrigin.y
        frag.size.width = bounds.width
        return frag
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        // Repaint so the current-line highlight follows the caret.
        if currentLineColor != nil { setNeedsDisplay(visibleRect) }
    }

    // MARK: Auto-indent

    override func insertNewline(_ sender: Any?) {
        let ns = string as NSString
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let beforeCaret = ns.substring(with: NSRange(location: lineRange.location,
                                                     length: sel.location - lineRange.location))
        var indent = String(beforeCaret.prefix { $0 == " " || $0 == "\t" })
        let trimmed = beforeCaret.trimmingCharacters(in: .whitespaces)
        if let last = trimmed.last, "{[(".contains(last) {
            indent += indentUnit
        }
        insertText("\n" + indent, replacementRange: sel)
    }

    override func insertTab(_ sender: Any?) {
        guard insertSpaces else { return super.insertTab(sender) }
        let ns = string as NSString
        let sel = selectedRange()
        let lineStart = ns.lineRange(for: NSRange(location: sel.location, length: 0)).location
        let column = sel.location - lineStart
        let count = tabWidth - (column % max(1, tabWidth))
        insertText(String(repeating: " ", count: count), replacementRange: sel)
    }

    private var indentUnit: String {
        insertSpaces ? String(repeating: " ", count: tabWidth) : "\t"
    }
}
