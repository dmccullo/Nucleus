# Architecture

Nucleus has two layers.

```
┌──────────────────────────────── NucleusApp (macOS) ────────────────────────────────┐
│  SwiftUI shell                AppKit editor               JavaScriptCore packages  │
│  ContentView, FileTreeView,   EditorController (1/tab)    PackageManager           │
│  TabBar, SearchBar,           CodeTextView (NSTextView)   `nucleus.*` JS API       │
│  GitPanel, StatusBar          LineNumberRuler (gutter)                             │
│                  ╲                    │                    ╱                        │
│                   ╲── Workspace (ObservableObject, @MainActor) ──╱                  │
└──────────────────────────────────────┬─────────────────────────────────────────────┘
                                       │
┌──────────────────────────── NucleusCore (macOS + iOS) ─────────────────────────────┐
│  Settings · Theme · Grammar/GrammarRegistry · Highlighter · GitParser/GitRepository │
│  CommandRegistry · FuzzyMatch · TextEditing                                         │
└────────────────────────────────────────────────────────────────────────────────────┘
```

## Why native?

Atom's main weakness was Electron: slow start-up, heavy memory use, and typing that lagged on big files. Nucleus uses `NSTextView` for text, so it gets native input methods, accessibility and smooth scrolling without extra work. Packages run in JavaScriptCore, which ships with macOS, so Nucleus keeps Atom's hackability without bundling a browser.

## NucleusCore

`NucleusCore` contains only Foundation code. It's unit-tested and also compiles for iOS, so an iPad editor can share it later.

- **Settings**: `Codable` with per-key defaults, so a config file can be as short as `{ "theme": "One Light" }`.
- **Theme**: hex colours for the UI chrome and syntax scopes. Scopes fall back from the most specific name to the least, e.g. `keyword.control` → `keyword` → foreground.
- **Grammar / Highlighter**: an ordered list of regex rules. Earlier rules claim their ranges, so the word `let` inside a string or comment is never coloured as a keyword. Patterns are compiled once per grammar, and a pattern that fails to compile is skipped rather than crashing the editor. Tokens use UTF-16 `NSRange`s so they map directly onto TextKit.
- **Git**: `GitRunner` shells out to the system `git`. `GitParser` handles `status --porcelain=v1 -z` output and `diff -U0` hunk headers. For the gutter, `GitRepository.lineChanges(for:bufferText:)` writes the HEAD version and the *unsaved* buffer to temporary files and runs `git diff --no-index`, so the markers update as you type.
- **Commands**: every action, built-in or from a package, is an `EditorCommand` with an Atom-style id such as `editor:toggle-line-comments`. The palette is a fuzzy search over the registry.

## NucleusApp

- **Workspace** is the single source of truth for the window: project folders, file trees, open documents, settings, themes, git state and notifications. It's `@MainActor`. Slow work (walking the file tree, running git) happens in `Task.detached`, and the results are published back on the main actor.
- **EditorController** owns one document's text stack: an explicit TextKit 1 stack (`NSTextStorage` → `NSLayoutManager` → `NSTextContainer` → `CodeTextView`) inside an `NSScrollView`, with the `LineNumberRuler` gutter laid out beside it by `EditorContainerView` (not an `NSRulerView`, whose floating placement hid the start of each line). Controllers are cached on their documents, so switching tabs keeps undo history, the selection and the scroll position.
- **Highlighting** runs off the main thread on every edit. A version counter drops stale results. Colours go in as *temporary attributes* on the layout manager, which means no re-layout, no undo entries, and nothing saved to disk. Highlighting is skipped while an input method is composing text.
- **Project folders**: `Workspace.roots` holds every open folder (remembered between launches). The *active folder* is the one containing the active tab's file, falling back to the folder last clicked in the tree. The tree highlights it, the git panel acts on it, and each folder keeps its own git state so gutters and badges work everywhere.
- **Themes**: built-in themes live in `Theme.builtIn`; custom ones are JSON in `~/.nucleus/themes/`. Settings › Themes (`ThemeGalleryView`) draws each theme as a live miniature window (`ThemePreview`), and `ThemeEditorView` edits one with a live preview. *Submit to Nucleus* opens a pre-filled GitHub issue with the theme's JSON.
- **Terminal**: `TerminalSession` runs the user's login shell in a SwiftTerm `LocalProcessTerminalView`, started in the active file's folder; `TerminalPanel` shows it at the bottom or left (`terminalPosition` setting). `RunCommand` (NucleusCore, tested) picks the command for Run File (⌘R): `python3`, `cargo run` inside a Cargo project, `rustc` for a lone `.rs`, and so on.
- **Releases and updates**: `scripts/release.sh` builds on the maintainer's Mac, signs with Developer ID (team TJTJGTN329), notarizes, and publishes a DMG/ZIP to GitHub Releases. `UpdateController` runs Sparkle, which reads `appcast.xml` from this repository; each entry is EdDSA-signed with a key kept in the maintainer's keychain.
- **EditorStatus** is a separate small `ObservableObject` for the caret position, so moving the cursor only re-renders the status bar.

## Packages

`PackageManager` scans `~/.nucleus/packages/*/package.json`. For each package it:

1. registers any `grammars` and `themes` JSON files the manifest lists,
2. evaluates `main` (default `index.js`) in a fresh `JSContext` that has `module`, `exports`, `console` and `nucleus` defined,
3. calls `module.exports.activate()`.

**Packages: Reload All** calls `deactivate()` on each package, removes that package's commands, and loads everything again. JavaScript exceptions appear as error notifications. See [PACKAGES.md](PACKAGES.md).

## Known limitations and next steps

- The regex highlighter re-scans the whole buffer on each edit. That's fine for typical source files. Files over 2 MB aren't highlighted. The plan is to move to tree-sitter for incremental parsing.
- The gutter uses TextKit 1 glyph APIs. A TextKit 2 port should come with the tree-sitter work.
- There's one window per app instance. Multi-window support means moving `Workspace` into a per-window `@StateObject`.

## Features and items to address
- [x] Folder view needs to have multiple sources opened with the title of the top folder for each group identified and Highlighted.
- [x] The highlight should switch to the source folder of each file as you click on the tab
- [x] When I hit Enter in Markdown in a list, it should automatically add a -
- [x] Push from the git panel (commits made in Nucleus stayed local)
- [x] Find & replace found nothing (macOS's find bar didn't work with this editor) — replaced with Nucleus's own find bar
- [x] Files open with the start of each line hidden behind the line numbers
- [x] Line numbers sit ~44px in from the left edge / sideways scroll back on short files — gutter rebuilt as a side-by-side view
- [x] I would like some themes
    - [x] maybe a dark theme and a teal and orange theme like Asteroid City style — added Midnight (dark), Desert Motel (teal & orange on sand) and Desert Night (its dark version)
    - [x] Maybe with a picture of how the theme looks added to each theme. and an editor if you want to make your own theme and a button in the editor to submit it to the project. — Settings › Themes shows a live preview of every theme; the theme editor has colour pickers, a live preview, Save, and Submit to Nucleus (opens a pre-filled GitHub issue)
    - [x] Delete a custom theme — trash button on its card, in its right-click menu and in the editor (moves the file to the Trash)
- [x] A logo for the app — icon drawn (`Resources/AppIcon/icon.svg`), built into Nucleus.app by `scripts/bundle.sh`
- [x] A help file (shortcuts, themes, connecting GitHub…) — docs/HELP.md, shipped in the app under Help → Nucleus Help (⇧⌘/)
- [x] A terminal that opens at the bottom or the left (your choice), running commands from the folder of the file being edited — SwiftTerm panel, ⌃`
- [x] A quick way to test a Python or Rust file — Run File (⌘R) saves and runs the file in the terminal
- [x] File management: add a directory, rename directories and files, add a file — in the File menu and the tree's right-click menu with shortcuts (⌥⌘N new file in folder, ⇧⌘N new folder, ⇧⌘R rename, ⌥⌘⌫ move to Trash)
- [x] The command palette as a small search field at the top that drops down results over your work, showing recent files and common tasks before you type — files matched in the background, matched letters highlighted, files or commands listed first by best match
- [x] A + to open new tabs (⌘T); click a tab's name to rename it (an unsaved tab asks where to save, a saved file is renamed and saved)
- [x] Groovy Cool theme added from issue #1
- [ ] I will keep thinking as I use this.
- [x] WE need to add a build for MacOS so people not comfortable with Downloadin and compiling can use! — Nucleus 0.1.0 is on GitHub Releases: signed with Developer ID, notarized, with Sparkle auto-updates (`scripts/release.sh`, docs/RELEASING.md)
