# Writing Nucleus packages

A package is a folder in `~/.nucleus/packages/`:

```
~/.nucleus/packages/my-package/
├── package.json
├── index.js          (optional: commands and behaviour)
├── grammars/*.json   (optional: languages)
└── themes/*.json     (optional: colour themes)
```

After you make changes, run **Packages: Reload All** from the command palette (⇧⌘P).

## package.json

```json
{
  "name": "my-package",
  "version": "1.0.0",
  "description": "What it does",
  "main": "index.js",
  "grammars": ["grammars/toml.json"],
  "themes": ["themes/my-theme.json"]
}
```

Only `name` is required.

## index.js

Packages use CommonJS, the same as Atom packages:

```js
module.exports = {
  activate() {
    nucleus.commands.add("my-package:shout", () => {
      const text = nucleus.editor.getSelectedText();
      nucleus.editor.insertText(text.toUpperCase());
    });
  },
  deactivate() {}
};
```

Commands appear in the palette with a title generated from the id: `my-package:shout` becomes **My Package: Shout**.

## API reference

| Call | Description |
|---|---|
| `nucleus.commands.add(id, fn)` | Register a palette command |
| `nucleus.commands.run(id)` | Run any command, including built-ins (returns `true` if found) |
| `nucleus.editor.getText()` | Full text of the active editor |
| `nucleus.editor.getSelectedText()` | Current selection, or `""` |
| `nucleus.editor.insertText(str)` | Replace the selection with `str`, or insert at the caret (undoable) |
| `nucleus.editor.getPath()` | Absolute path of the active file, or `null` |
| `nucleus.editor.getLanguage()` | Grammar name, e.g. `"Swift"` |
| `nucleus.editor.goToLine(n)` | Move the caret to line `n` (1-based) |
| `nucleus.workspace.open(path)` | Open a file (absolute, or relative to the project) |
| `nucleus.workspace.getProjectPath()` | Project folder path, or `null` |
| `nucleus.notifications.addInfo(msg)` / `addSuccess` / `addError` | Show a toast notification |
| `nucleus.config.get(key)` | Read a setting, e.g. `"tabWidth"` |
| `console.log(...)` | Print to the Xcode or terminal console |

Packages run on the main thread inside JavaScriptCore, so keep work short. JavaScriptCore isn't Node: `require`, `fs` and `fetch` aren't available.

## Grammars

```json
{
  "name": "TOML",
  "fileExtensions": ["toml"],
  "fileNames": ["Cargo.lock"],
  "lineComment": "#",
  "rules": [
    { "scope": "comment", "pattern": "#[^\\n]*" },
    { "scope": "attribute", "pattern": "(?m)^\\s*([A-Za-z0-9_.-]+)\\s*=", "group": 1 }
  ]
}
```

- Rules are tried in order. Put comments and strings first so they "claim" their text before keywords are matched.
- `group` colours a single capture group. The default is `0`, the whole match.
- Patterns use ICU regular expressions, the same syntax as `NSRegularExpression`.
- Scopes: `keyword`, `string`, `comment`, `number`, `type`, `function`, `constant`, `operator`, `tag`, `attribute`, `variable`, `punctuation`. Dotted sub-scopes such as `keyword.control` fall back to their parent scope.

## Themes

Copy `examples/themes/solarized-dark.json` and change the colours. Every key under `ui` is required. Missing syntax scopes fall back to the foreground colour. Themes can live in `~/.nucleus/themes/` or be shipped inside a package.
