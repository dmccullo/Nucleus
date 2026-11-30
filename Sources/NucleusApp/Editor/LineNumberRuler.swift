// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import NucleusCore

/// Gutter with line numbers and git change markers (green added, amber modified,
/// red deleted) — the same visual language Atom used.
final class LineNumberRuler: NSRulerView {
    var lineStarts: [Int] = [0]
    var lineChanges: [LineChange] = []
    var showGitMarkers = true

    var labelFont: NSFont = .monospacedSystemFont(ofSize: 11, weight: .regular)
    var labelColor: NSColor = .secondaryLabelColor
    var currentLabelColor: NSColor = .labelColor
    var fillColor: NSColor = .textBackgroundColor
    var addedColor: NSColor = .systemGreen
    var modifiedColor: NSColor = .systemOrange
    var deletedColor: NSColor = .systemRed

    init(scrollView: NSScrollView, textView: NSTextView) {
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 44
        // Since macOS 14 views don't clip to their bounds by default; without this the
        // gutter's background fill paints over the text view (and neighbouring panels).
        clipsToBounds = true
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override var requiredThickness: CGFloat { ruleThickness }

    func updateThickness() {
        let digits = max(3, String(lineStarts.count).count)
        let charWidth = ("8" as NSString).size(withAttributes: [.font: labelFont]).width
        let width = ceil(CGFloat(digits) * charWidth + 24)
        if abs(ruleThickness - width) > 0.5 { ruleThickness = width }
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        fillColor.setFill()
        bounds.intersection(rect).fill()

        guard let tv = clientView as? NSTextView,
              let lm = tv.layoutManager, let tc = tv.textContainer else { return }

        let length = (tv.string as NSString).length
        let visibleGlyphs = lm.glyphRange(forBoundingRect: tv.visibleRect, in: tc)
        let visibleChars = lm.characterRange(forGlyphRange: visibleGlyphs, actualGlyphRange: nil)
        let caretLine = TextEditing.lineIndex(for: tv.selectedRange().location, lineStarts: lineStarts)

        var lineIndex = TextEditing.lineIndex(for: visibleChars.location, lineStarts: lineStarts)
        while lineIndex < lineStarts.count {
            let start = lineStarts[lineIndex]
            if start > NSMaxRange(visibleChars) { break }

            let fragment: NSRect
            if start >= length {
                fragment = lm.extraLineFragmentRect
                if fragment.height == 0 { break }
            } else {
                let glyph = lm.glyphIndexForCharacter(at: start)
                fragment = lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            let y = convert(NSPoint(x: 0, y: fragment.minY + tv.textContainerOrigin.y), from: tv).y
            let height = fragment.height
            let lineNumber = lineIndex + 1

            // Line number, right-aligned.
            let label = "\(lineNumber)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: labelFont,
                .foregroundColor: lineIndex == caretLine ? currentLabelColor : labelColor
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 12,
                                   y: y + (height - size.height) / 2),
                       withAttributes: attrs)

            if showGitMarkers { drawGitMarker(line: lineNumber, y: y, height: height) }
            lineIndex += 1
        }
    }

    private func drawGitMarker(line: Int, y: CGFloat, height: CGFloat) {
        for change in lineChanges {
            switch change.kind {
            case .added, .modified:
                if change.contains(line: line) {
                    (change.kind == .added ? addedColor : modifiedColor).setFill()
                    NSRect(x: ruleThickness - 5, y: y, width: 3, height: height).fill()
                }
            case .deleted:
                // Removed lines are shown as a small red wedge on the boundary.
                let atTop = change.startLine == 0 && line == 1
                if change.startLine == line || atTop {
                    deletedColor.setFill()
                    let edge = atTop ? y : y + height
                    let wedge = NSBezierPath()
                    wedge.move(to: NSPoint(x: ruleThickness - 7, y: edge - 3))
                    wedge.line(to: NSPoint(x: ruleThickness - 1, y: edge))
                    wedge.line(to: NSPoint(x: ruleThickness - 7, y: edge + 3))
                    wedge.close()
                    wedge.fill()
                }
            }
        }
    }
}
