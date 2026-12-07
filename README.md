<p align="center"><img src="Resources/AppIcon/icon_1024.png" width="160" alt="Nucleus app icon"></p>

# Nucleus

**A hackable, native text editor for macOS: the spirit of Atom, rebuilt in Swift.**

Atom showed that an editor could be friendly, good-looking and endlessly hackable. It was also built on Electron, and GitHub retired it in December 2022. Nucleus keeps what people loved about Atom (the command palette, the tree view, One Dark, the git gutter, JSON config and JavaScript packages) and drops the browser engine. It's SwiftUI and AppKit on top, with JavaScriptCore for packages. There's no Node and no Chromium.

> Nucleus is an independent project. It isn't affiliated with GitHub or the Atom project, and it contains none of Atom's code.

## Features (v0.1)

| | |
|---|---|
| **Editor** | Tabs that keep undo history and scroll position, syntax highlighting for 14 languages, auto-indent, Markdown lists that continue on Enter, soft tabs, current-line highlight, soft wrap, find & replace with match case, whole word and regex with `$1` groups (⌘F / ⌥⌘F) |
| **Navigation** | A search bar at the top (⌘P) for files and commands, with recent files and common tasks before you type; go to line (⌃G); new, rename and trash files and folders from the File menu or tree; resizable tree view (⌘\\) that holds several project folders, highlights the active tab's folder and reveals its file |
| **Git** | Live gutter markers that diff the *unsaved* buffer against HEAD, a changes panel (⌃9), stage/unstage, commit (⌘↩), commit & push (⇧⌘↩), branch shown in the status bar, coloured file badges in the tree — per project folder |
| **Themes** | One Dark, One Light, Midnight, Desert Motel, Desert Night and Groovy Cool built in; a gallery with live previews (Settings › Themes); a theme editor with colour pickers, delete (to the Trash) for your own themes, and *Submit to Nucleus* to share yours |
| **Terminal** | A terminal panel at the bottom or left (⌃\`) that starts in the current file's folder, and Run File (⌘R) for Python, Rust, Swift, Go, JavaScript and more |
| **Settings** | `~/.nucleus/config.json`, which reloads as soon as you save it from inside Nucleus, plus a Settings window (⌘,) |
| **Packages** | JavaScript packages in `~/.nucleus/packages/` with an Atom-style `module.exports = { activate() {} }` API. Packages can also add grammars or themes without writing any code |

## Download

**[Download the latest Nucleus](https://github.com/dmccullo/Nucleus/releases/latest)**: open the `.dmg` and drag Nucleus to Applications. Needs a Mac with Apple silicon and macOS 14 or later.

Releases are signed and notarized by Apple, and Nucleus keeps itself up to date: it checks for new versions daily, or use **Nucleus → Check for Updates…**. Maintainers: see [docs/RELEASING.md](docs/RELEASING.md).

## Build from source

Requirements: a Mac with Apple silicon, macOS 14 Sonoma or later, Xcode 15.3 or later (Swift 5.9+).

```bash
git clone https://github.com/<you>/nucleus.git
cd nucleus
swift run Nucleus .            # open the current folder
```

To work on it in Xcode, run `open Package.swift`, choose the **Nucleus** scheme and press ⌘R.

To build a standalone, ad-hoc-signed `Nucleus.app`:

```bash
scripts/bundle.sh 0.1.0        # → dist/Nucleus.app
```

## Try a package

```bash
mkdir -p ~/.nucleus/packages ~/.nucleus/themes
cp -R examples/packages/* ~/.nucleus/packages/
cp examples/themes/*.json ~/.nucleus/themes/
```

Restart Nucleus, or run **Packages: Reload All** from the palette. Then run **Word Count: Show**. The `toml-language` example adds TOML highlighting with no code at all.

See [docs/PACKAGES.md](docs/PACKAGES.md) for the full API.

## Help

The full user guide — shortcuts, themes, settings, and connecting Git to GitHub — is [docs/HELP.md](docs/HELP.md), and inside the app under **Help → Nucleus Help** (⇧⌘/).

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Search files and commands | ⌘P |
| Search commands only | ⇧⌘P |
| New tab | ⌘T |
| New file in folder / new folder | ⌥⌘N / ⇧⌘N |
| Rename / move to Trash | ⇧⌘R / ⌥⌘⌫ |
| Go to line | ⌃G |
| Toggle tree view | ⌘\\ |
| Toggle git panel | ⌃9 |
| Toggle line comments | ⌘/ |
| Duplicate lines | ⇧⌘D |
| Find / Replace | ⌘F / ⌥⌘F |
| Next / previous tab | ⌃⇥ / ⌃⇧⇥ |
| Font size | ⌘= / ⌘- / ⌘0 |
| Commit (git panel) | ⌘↩ |

## Roadmap

- [ ] **tree-sitter** highlighting (incremental, structural), replacing the regex engine behind the same `Grammar` API
- [ ] **TextKit 2** migration for very large files
- [ ] Split panes and multiple windows
- [ ] Multiple cursors
- [ ] Project-wide find and replace
- [ ] **LSP** client: autocomplete, go to definition, diagnostics
- [ ] Package registry and an in-app package browser
- [ ] Keymap file (`~/.nucleus/keymap.json`)
- [ ] **iPad** app reusing `NucleusCore`, which already builds for iOS

## Project layout

```
Sources/NucleusCore/   Platform-neutral engine: settings, themes, grammars, highlighter, git, commands
Sources/NucleusApp/    macOS app: SwiftUI shell, AppKit editor, JavaScriptCore packages
Tests/                 Unit tests for NucleusCore
examples/              Sample packages and themes
docs/                  Architecture and package API
```

There's more detail in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Contributing

Contributions are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Nucleus is free software, released under the [GNU General Public License v3.0 or later](LICENSE). You may use, study, share and modify it. If you distribute a modified version, you must release your changes under the same license.
