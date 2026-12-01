// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import NucleusCore

/// Owns the AppKit text stack for one document: scroll view, text view, gutter,
/// syntax highlighting and the live git diff. One per open tab.
@MainActor
final class EditorController: NSObject, NSTextViewDelegate {
    let scrollView: NSScrollView
    let textView: CodeTextView
    let ruler: LineNumberRuler
    /// In a hand-built TextKit 1 stack nothing else retains the storage, so we must.
    private let storage: NSTextStorage

    private weak var document: EditorDocument?
    private weak var workspace: Workspace?
    private var highlighter: Highlighter?
    private var scopeColors: [String: NSColor] = [:]
    private var appliedTheme: Theme?
    private var appliedSettings: EditorSettings?
    /// Each tab gets its own undo stack (NSTextView would otherwise share the window's).
    private let undoStack = UndoManager()
    private var highlightVersion = 0
    /// Whether the editor has been scrolled to its top-left after first getting a size.
    private var hasSetInitialScroll = false
    /// Where this tab was scrolled to when the user last left it.
    private var savedScrollOrigin: NSPoint = .zero
    private var searchQuery = ""
    private var searchOptions = FindOptions()
    private var searchMatches: [NSRange] = []
    private(set) var currentMatch: Int?
    private var matchColor: NSColor = .systemYellow.withAlphaComponent(0.25)
    private var currentMatchColor: NSColor = .systemYellow.withAlphaComponent(0.55)
    private var gitTask: Task<Void, Never>?
    private(set) var lineStarts: [Int] = [0]

    init(document: EditorDocument, workspace: Workspace) {
        self.document = document
        self.workspace = workspace

        // Explicit TextKit 1 stack: predictable glyph APIs for the gutter.
        // (Roadmap: migrate to TextKit 2 once the gutter is ported.)
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        storage = textStorage
        let container = NSTextContainer(size: NSSize(width: CGFloat.greatestFiniteMagnitude,
                                                     height: CGFloat.greatestFiniteMagnitude))
        layoutManager.addTextContainer(container)
        let scroll = NSScrollView()
        let text = CodeTextView(frame: .zero, textContainer: container)
        scrollView = scroll
        textView = text
        ruler = LineNumberRuler(scrollView: scroll, textView: text)

        super.init()

        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        // Find & replace is Nucleus's own bar (FindBarView); the system one is off.
        textView.usesFindBar = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.isVerticallyResizable = true
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 6, height: 8)
        textView.drawsBackground = true
        textView.string = document.text
        textView.delegate = self

        scrollView.documentView = textView
        // Inside SwiftUI the scroll view must not invent insets or draw past its frame.
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsetsZero
        scrollView.clipsToBounds = true
        textView.clipsToBounds = true
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true

        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(viewportChanged(_:)),
            name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        NotificationCenter.default.addObserver(
            self, selector: #selector(viewportResized(_:)),
            name: NSView.frameDidChangeNotification, object: scrollView.contentView)

        setGrammar(document.grammar)
        refreshLineStarts()
    }

    var currentText: String { textView.string }

    // MARK: Appearance

    func apply(theme: Theme, settings: EditorSettings) {
        guard theme != appliedTheme || settings != appliedSettings else { return }
        let wrapChanged = settings.wrapLines != appliedSettings?.wrapLines
        appliedTheme = theme
        appliedSettings = settings

        let font = EditorFont.resolve(name: settings.fontName, size: settings.fontSize)
        let fg = NSColor(hex: theme.ui.foreground)
        let bg = NSColor(hex: theme.ui.background)

        let paragraph = NSMutableParagraphStyle()
        let charWidth = (" " as NSString).size(withAttributes: [.font: font]).width
        paragraph.tabStops = []
        paragraph.defaultTabInterval = charWidth * CGFloat(max(1, settings.tabWidth))

        textView.font = font
        textView.textColor = fg
        textView.backgroundColor = bg
        textView.insertionPointColor = NSColor(hex: theme.ui.cursor)
        textView.selectedTextAttributes = [.backgroundColor: NSColor(hex: theme.ui.selection)]
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = [.font: font, .foregroundColor: fg, .paragraphStyle: paragraph]
        textView.currentLineColor = settings.highlightCurrentLine ? NSColor(hex: theme.ui.currentLine) : nil
        textView.tabWidth = settings.tabWidth
        textView.insertSpaces = settings.insertSpaces
        textView.enclosingScrollView?.scrollerKnobStyle = theme.isDark ? .light : .dark
        scrollView.backgroundColor = bg

        if let storage = textView.textStorage, storage.length > 0 {
            let full = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.addAttributes([.font: font, .foregroundColor: fg, .paragraphStyle: paragraph], range: full)
            storage.endEditing()
        }

        ruler.labelFont = .monospacedDigitSystemFont(ofSize: max(9, font.pointSize - 2), weight: .regular)
        ruler.labelColor = NSColor(hex: theme.ui.gutterText)
        ruler.currentLabelColor = fg
        ruler.fillColor = NSColor(hex: theme.ui.gutter)
        ruler.addedColor = NSColor(hex: theme.ui.gitAdded)
        ruler.modifiedColor = NSColor(hex: theme.ui.gitModified)
        ruler.deletedColor = NSColor(hex: theme.ui.gitDeleted)
        ruler.showGitMarkers = settings.showGitGutter
        matchColor = NSColor(hex: theme.ui.accent).withAlphaComponent(0.22)
        currentMatchColor = NSColor(hex: theme.ui.accent).withAlphaComponent(0.55)
        highlightMatches()
        let rulersChanged = scrollView.rulersVisible != settings.showLineNumbers
        scrollView.rulersVisible = settings.showLineNumbers
        ruler.updateThickness()
        if rulersChanged { undoGutterShift() }

        scopeColors = [:]
        for scope in ["keyword", "string", "comment", "number", "type", "function",
                      "constant", "operator", "tag", "attribute", "variable", "punctuation"] {
            scopeColors[scope] = NSColor(hex: theme.color(forScope: scope))
        }

        if wrapChanged { applyWrap(settings.wrapLines) }
        ruler.needsDisplay = true
        textView.needsDisplay = true
        scheduleHighlight()
    }

    private func applyWrap(_ wrap: Bool) {
        guard let container = textView.textContainer else { return }
        let huge = CGFloat.greatestFiniteMagnitude
        if wrap {
            scrollView.hasHorizontalScroller = false
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            container.widthTracksTextView = true
            container.containerSize = NSSize(width: scrollView.contentSize.width, height: huge)
        } else {
            scrollView.hasHorizontalScroller = true
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            container.widthTracksTextView = false
            container.containerSize = NSSize(width: huge, height: huge)
        }
        fitToViewport()
    }

    /// The text view starts at zero size (the scroll view has no frame until SwiftUI lays
    /// it out). Keep it at least as large as the visible area so text is visible, clicks
    /// anywhere land in it, and the first line sits at the top.
    private func fitToViewport() {
        // The clip view's size is the visible text area. `scrollView.contentSize` also
        // counts the gutter, which made every document a gutter-width too wide and so
        // scrollable sideways — hiding the start of each line.
        let size = scrollView.contentView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let wrap = appliedSettings?.wrapLines ?? false
        textView.minSize = NSSize(width: wrap ? 0 : size.width, height: size.height)
        // sizeToFit sizes to the content but never below minSize (the visible area),
        // and shrinks a document that was too wide (without resetting the scroll).
        if wrap, let container = textView.textContainer {
            container.containerSize = NSSize(width: size.width, height: .greatestFiniteMagnitude)
        }
        textView.sizeToFit()
        // When the gutter is tiled in, the clip view can end up scrolled sideways by
        // the gutter's width, hiding the start of every line. Start at the left edge.
        if !hasSetInitialScroll {
            hasSetInitialScroll = true
            scrollToLeftEdge()
        }
        ruler.needsDisplay = true
    }

    private func scrollToLeftEdge() {
        let clip = scrollView.contentView
        guard clip.bounds.origin.x != 0 else { return }
        clip.scroll(to: NSPoint(x: 0, y: clip.bounds.origin.y))
        scrollView.reflectScrolledClipView(clip)
    }

    /// When AppKit tiles the gutter in, it shifts the clip view by the gutter's width so
    /// the content doesn't appear to move — which hides the start of every line. Undo
    /// exactly that shift (a larger offset is a real horizontal scroll and is kept).
    /// Runs on the next turn of the run loop, after AppKit has finished tiling.
    private func undoGutterShift() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let x = self.scrollView.contentView.bounds.origin.x
            let gutter = self.scrollView.rulersVisible ? self.ruler.ruleThickness : 0
            if x > 0 && x <= gutter + 2 { self.scrollToLeftEdge() }
        }
    }

    func setGrammar(_ grammar: Grammar?) {
        highlighter = grammar.map(Highlighter.init(grammar:))
        textView.continuesMarkdownLists = grammar?.name == "Markdown"
        scheduleHighlight()
    }

    // MARK: NSTextViewDelegate

    func undoManager(for view: NSTextView) -> UndoManager? { undoStack }

    func textDidChange(_ notification: Notification) {
        document?.isDirty = true
        refreshLineStarts()
        scheduleHighlight()
        scheduleGitDiff()
        refreshSearch()
        ruler.needsDisplay = true
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        reportCursor()
        ruler.needsDisplay = true
    }

    @objc private func viewportChanged(_ note: Notification) {
        ruler.needsDisplay = true
    }

    @objc private func viewportResized(_ note: Notification) {
        fitToViewport()
        undoGutterShift()
    }

    /// Called just before another tab becomes active.
    func saveScrollPosition() {
        savedScrollOrigin = scrollView.contentView.bounds.origin
    }

    /// Re-attaching the editor makes AppKit scroll to the caret (so a caret at the end
    /// of a long line shifts everything sideways). Put the tab back where it was —
    /// top-left for a newly opened file — once SwiftUI and AppKit finish laying out.
    private func restoreScrollPosition() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard let self else { return }
            let clip = self.scrollView.contentView
            let target = clip.constrainBoundsRect(NSRect(origin: self.savedScrollOrigin, size: clip.bounds.size))
            if target.origin != clip.bounds.origin {
                clip.scroll(to: target.origin)
                self.scrollView.reflectScrolledClipView(clip)
            }
            self.ruler.needsDisplay = true
        }
    }

    /// Re-diffs the gutter against HEAD (after a save, commit or git refresh).
    func refreshGitGutter() {
        scheduleGitDiff(immediately: true)
    }

    func didBecomeActive() {
        fitToViewport()
        restoreScrollPosition()
        reportCursor()
        scheduleGitDiff(immediately: true)
    }

    private func reportCursor() {
        let loc = textView.selectedRange().location
        let index = TextEditing.lineIndex(for: loc, lineStarts: lineStarts)
        workspace?.status.line = index + 1
        workspace?.status.column = loc - lineStarts[index] + 1
        workspace?.status.selectionLength = textView.selectedRange().length
    }

    private func refreshLineStarts() {
        lineStarts = TextEditing.lineStarts(of: textView.string)
        ruler.lineStarts = lineStarts
        ruler.updateThickness()
    }

    // MARK: Syntax highlighting

    private func scheduleHighlight() {
        highlightVersion += 1
        let version = highlightVersion
        guard let highlighter else {
            if let lm = textView.layoutManager, let len = textView.textStorage?.length {
                lm.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: len))
            }
            return
        }
        let text = textView.string
        Task.detached(priority: .userInitiated) { [weak self] in
            let tokens = highlighter.tokens(in: text)
            await self?.applyTokens(tokens, version: version)
        }
    }

    private func applyTokens(_ tokens: [Token], version: Int) {
        // Stale result (user kept typing) or IME composition in progress: skip.
        guard version == highlightVersion, !textView.hasMarkedText(),
              let lm = textView.layoutManager, let storage = textView.textStorage else { return }
        let length = storage.length
        // Temporary attributes: no re-layout, no undo entries, never saved.
        lm.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: length))
        for token in tokens where NSMaxRange(token.range) <= length {
            let base = token.scope.split(separator: ".").first.map(String.init) ?? token.scope
            if let color = scopeColors[token.scope] ?? scopeColors[base] {
                lm.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: token.range)
            }
        }
    }

    // MARK: Git gutter

    private func scheduleGitDiff(immediately: Bool = false) {
        gitTask?.cancel()
        guard let url = document?.url, let repo = workspace?.repo(for: url) else {
            ruler.lineChanges = []
            return
        }
        let text = textView.string
        gitTask = Task { [weak self] in
            if !immediately { try? await Task.sleep(nanoseconds: 400_000_000) }
            if Task.isCancelled { return }
            let changes = await Task.detached(priority: .utility) {
                repo.lineChanges(for: url, bufferText: text)
            }.value
            guard let self, !Task.isCancelled else { return }
            self.document?.lineChanges = changes
            self.ruler.lineChanges = changes
            self.ruler.needsDisplay = true
        }
    }

    // MARK: Find & replace

    var matchCount: Int { searchMatches.count }

    /// Runs a search, highlights every match and selects the first one at or after the
    /// caret. Returns nil for an invalid regular expression.
    @discardableResult
    func search(_ query: String, options: FindOptions, select: Bool = true) -> Int? {
        searchQuery = query
        searchOptions = options
        guard let matches = TextSearch.matches(of: query, in: textView.string, options: options) else {
            searchMatches = []
            currentMatch = nil
            highlightMatches()
            return nil
        }
        searchMatches = matches
        let caret = textView.selectedRange().location
        currentMatch = matches.isEmpty ? nil : (matches.firstIndex { $0.location >= caret } ?? 0)
        highlightMatches()
        if select { selectCurrentMatch() }
        return matches.count
    }

    /// Steps to the next (+1) or previous (-1) match, wrapping around.
    func selectMatch(step: Int) {
        guard !searchMatches.isEmpty else { NSSound.beep(); return }
        let count = searchMatches.count
        if let current = currentMatch, searchMatches[current] == textView.selectedRange() {
            currentMatch = (current + step + count) % count
        } else {
            // The caret moved since the last search: go to the nearest match from here.
            let caret = textView.selectedRange().location
            currentMatch = step > 0
                ? (searchMatches.firstIndex { $0.location >= caret } ?? 0)
                : (searchMatches.lastIndex { $0.location < caret } ?? count - 1)
        }
        highlightMatches()
        selectCurrentMatch()
    }

    /// Replaces the current match, then moves on to the next one.
    func replaceCurrentMatch(with replacement: String) {
        guard let index = currentMatch, searchMatches.indices.contains(index) else { NSSound.beep(); return }
        let range = searchMatches[index]
        let text = TextSearch.replacement(forMatchAt: range, in: textView.string, query: searchQuery,
                                          replacement: replacement, options: searchOptions)
        textView.insertText(text, replacementRange: range)
        // Continue from just after the replacement.
        textView.setSelectedRange(NSRange(location: range.location + (text as NSString).length, length: 0))
        search(searchQuery, options: searchOptions, select: true)
    }

    /// Replaces every match as one undoable change. Returns how many were replaced.
    func replaceAllMatches(with replacement: String) -> Int {
        let original = textView.string
        let (result, count) = TextSearch.replaceAll(in: original, query: searchQuery,
                                                    replacement: replacement, options: searchOptions)
        guard count > 0 else { return 0 }
        let full = NSRange(location: 0, length: (original as NSString).length)
        if textView.shouldChangeText(in: full, replacementString: result) {
            textView.textStorage?.replaceCharacters(in: full, with: result)
            textView.didChangeText()
        }
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        search(searchQuery, options: searchOptions, select: false)
        return count
    }

    func clearSearch() {
        searchQuery = ""
        searchMatches = []
        currentMatch = nil
        highlightMatches()
    }

    /// Keeps highlights in step with edits while a search is active.
    private func refreshSearch() {
        guard !searchQuery.isEmpty else { return }
        searchMatches = TextSearch.matches(of: searchQuery, in: textView.string, options: searchOptions) ?? []
        if let current = currentMatch, current >= searchMatches.count {
            currentMatch = searchMatches.isEmpty ? nil : searchMatches.count - 1
        }
        highlightMatches()
        workspace?.searchDidChange(in: self)
    }

    private func selectCurrentMatch() {
        guard let index = currentMatch, searchMatches.indices.contains(index) else { return }
        let range = searchMatches[index]
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
        textView.showFindIndicator(for: range)
    }

    private func highlightMatches() {
        guard let lm = textView.layoutManager, let length = textView.textStorage?.length else { return }
        lm.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: length))
        for (i, range) in searchMatches.enumerated() where NSMaxRange(range) <= length {
            lm.addTemporaryAttribute(.backgroundColor, value: i == currentMatch ? currentMatchColor : matchColor,
                                     forCharacterRange: range)
        }
    }

    // MARK: Editing commands (used by the command palette and packages)

    func replace(_ range: NSRange, with text: String, select: NSRange? = nil) {
        textView.insertText(text, replacementRange: range)
        if let select { textView.setSelectedRange(select) }
    }

    func toggleLineComment() {
        guard let token = document?.grammar?.lineComment else { NSSound.beep(); return }
        let (replacement, range) = TextEditing.toggleLineComment(
            in: textView.string, range: textView.selectedRange(), token: token)
        replace(range, with: replacement,
                select: NSRange(location: range.location, length: (replacement as NSString).length))
    }

    func duplicateLines() {
        let (replacement, range) = TextEditing.duplicateLines(in: textView.string, range: textView.selectedRange())
        replace(range, with: replacement)
    }

    func goToLine(_ line: Int) {
        let index = max(0, min(line - 1, lineStarts.count - 1))
        let range = NSRange(location: lineStarts[index], length: 0)
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
        textView.window?.makeFirstResponder(textView)
    }

    var selectedText: String {
        (textView.string as NSString).substring(with: textView.selectedRange())
    }

    func insertAtCursor(_ text: String) { replace(textView.selectedRange(), with: text) }

    func focus() { textView.window?.makeFirstResponder(textView) }
}
