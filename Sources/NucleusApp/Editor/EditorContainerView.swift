// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit

/// Lays out the line-number gutter beside the scrolling text — gutter on the left at
/// its own width, scroll view filling the rest — so the two never overlap.
final class EditorContainerView: NSView {
    let gutter: LineNumberRuler
    let scrollView: NSScrollView

    var showsGutter = true {
        didSet {
            gutter.isHidden = !showsGutter
            needsLayout = true
        }
    }

    init(gutter: LineNumberRuler, scrollView: NSScrollView) {
        self.gutter = gutter
        self.scrollView = scrollView
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(scrollView)
        addSubview(gutter)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let width = showsGutter ? gutter.ruleThickness : 0
        gutter.frame = NSRect(x: 0, y: 0, width: width, height: bounds.height)
        scrollView.frame = NSRect(x: width, y: 0, width: max(0, bounds.width - width), height: bounds.height)
        gutter.needsDisplay = true
    }
}
