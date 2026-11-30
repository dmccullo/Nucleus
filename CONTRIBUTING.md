# Contributing to Nucleus

Thanks for helping. Bug reports, packages, themes, docs and code are all welcome.

## Development setup

```bash
git clone https://github.com/<you>/nucleus.git && cd nucleus
open Package.swift          # Xcode: choose the "Nucleus" scheme, then ⌘R
swift test                  # run the unit tests
```

## Guidelines

- **Keep `NucleusCore` free of AppKit and SwiftUI.** Anything that can be pure Swift (parsing, text transforms, models) belongs there, with tests. That code is shared with a future iPad app.
- **Don't block the main thread.** File-system walks, git calls and highlighting run in background tasks.
- **Commands get ids.** New user-facing actions should be registered as `EditorCommand`s so they appear in the palette and can be called by packages.
- **Keep each PR small and focused,** and include a screenshot for UI changes.
- Format the code the way the surrounding code is formatted: 4-space indent, and lines under about 120 columns.

## Good first issues

- More built-in grammars (Kotlin, Java, Lua, SQL, …)
- A keymap file at `~/.nucleus/keymap.json`
- "New File" and "New Folder" in the tree view's context menu
- Bracket matching and auto-closing pairs

## License

Nucleus is licensed under GPL-3.0-or-later. By contributing, you agree that your contributions are released under the same license. Please add this header to new source files:

```swift
// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.
```
