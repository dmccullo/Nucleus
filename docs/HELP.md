# Nucleus Help

Nucleus is a native, hackable text editor for macOS. This guide covers everyday use: opening projects, keyboard shortcuts, themes, settings, and using Git and GitHub. Open it any time from **Help → Nucleus Help** (⇧⌘/).

## Install

1. Download the latest **Nucleus-x.y.z.dmg** from the [Releases page](https://github.com/dmccullo/Nucleus/releases/latest).
2. Open it and drag **Nucleus** onto **Applications**.
3. Open Nucleus from Applications.

Nucleus needs a Mac with Apple silicon and macOS 14 Sonoma or later.

**Updates:** Nucleus checks for a new version once a day and offers to install it. To check now, choose **Nucleus → Check for Updates…**. Your settings, themes and packages in `~/.nucleus` are kept across updates.

## Getting started

1. **Open a project.** Press **⌘O** and choose a folder. It appears in the tree on the left. Press ⌘O again to add more folders; each one gets its own group.
2. **Open files.** Click a file in the tree, or use the search bar.
3. **The search bar** sits at the top of the window. Click it or press **⌘P**, and a list drops down over your work: before you type, your **recent files** and **common tasks**; as you type, matching **files** and **commands**, with whichever matches better listed first (so `new folder` leads with the command and `readme` with the file). Use ↑ ↓ and Return to pick one, Esc to close. Start with **>** for commands only (**⇧⌘P** does this for you) or **:** to go to a line (**⌃G**, e.g. `:42`).
4. **New tabs:** click **+** after the last tab, or press **⌘T**. To name a tab, click the
   name of the tab you're on (or double-click any tab, or right-click → **Rename…**). For a
   saved file this renames the file on disk and saves any changes; for an untitled tab it
   asks where to save it, with your name filled in (starting in the folder selected in the
   tree, or the project folder). The language follows the extension, so `notes.md`
   highlights as Markdown straight away.

Nucleus remembers your folders between launches. The folder holding the file you're editing is highlighted in the tree, and that file is revealed and selected. To remove a folder from the tree, hover over its name and click **✕**. This only removes it from the tree; nothing is deleted.

## Keyboard shortcuts

### Files and tabs

| Action | Shortcut |
| --- | --- |
| New file (untitled tab) | ⌘N |
| New tab | ⌘T |
| Open folder or file | ⌘O |
| Save | ⌘S |
| Save as | ⇧⌘S |
| Close tab | ⌘W |
| Close window | ⇧⌘W |
| Next / previous tab | ⌃⇥ / ⌃⇧⇥ |

### Navigation

| Action | Shortcut |
| --- | --- |
| Search files and commands | ⌘P |
| Search commands only | ⇧⌘P |
| Go to line | ⌃G |
| Toggle tree view | ⌘\ |
| Toggle git panel | ⌃9 |

### Managing files

These act on the item you last clicked in the tree, or on the current file. New items go into the selected folder (or the selected file's folder).

| Action | Shortcut |
| --- | --- |
| New file in folder | ⌥⌘N |
| New folder | ⇧⌘N |
| Rename (the selected item in the tree, or the current tab) | ⇧⌘R |
| Move to Trash | ⌥⌘⌫ |

They're also in the **File** menu and when you right-click a file or folder in the tree. When naming a new file, use `/` to create folders at the same time, e.g. `src/main.rs`. Renaming a file or folder keeps its open tabs pointing at the new name. Moving to the Trash asks first, and you can restore items from the Trash.

### Editing

| Action | Shortcut |
| --- | --- |
| Toggle line comments | ⌘/ |
| Duplicate lines | ⇧⌘D |
| Undo / redo | ⌘Z / ⇧⌘Z |
| Font size: bigger / smaller / reset | ⌘= / ⌘- / ⌘0 |

### Find and replace

| Action | Shortcut |
| --- | --- |
| Find | ⌘F |
| Find and replace | ⌥⌘F |
| Find next / previous | ⌘G / ⇧⌘G (or Return in the find field) |
| Use selection for find | ⌘E |
| Close the find bar | Esc |

### Terminal

| Action | Shortcut |
| --- | --- |
| Show / hide the terminal | ⌃\` |
| Run the current file | ⌘R |

### Git panel

| Action | Shortcut |
| --- | --- |
| Commit | ⌘↩ |
| Commit and push | ⇧⌘↩ |

### Settings and help

| Action | Shortcut |
| --- | --- |
| Settings | ⌘, |
| Open config.json | ⌥⌘, |
| Nucleus Help | ⇧⌘/ |

## Terminal

Press **⌃\`** (Control + backtick, the key above Tab) to open a terminal. It starts your usual shell, with your prompt and settings, in the **folder of the file you're editing**.

- **Where it opens:** at the bottom or on the left. Change it in **Settings → General → Terminal**, or with the button at the top right of the panel. Drag the panel's edge to resize it.
- **Back to the file's folder:** after switching files, click the **folder** button (or **Terminal → Go to Current File's Folder**) to `cd` to the new file's folder.
- **New terminal:** the **+** button ends the current shell and starts a fresh one in the current file's folder.
- **Hiding keeps it running:** ⌃\` or **✕** hides the panel; the shell and anything running in it carry on.

### Run a file (⌘R)

Press **⌘R** (or the **▶** button on the terminal) to save the current file and run it in the terminal, from its folder:

| File | Runs |
| --- | --- |
| Python `.py` | `python3 file.py` |
| Rust `.rs` in a Cargo project | `cargo run` in the project folder |
| Rust `.rs` on its own | `rustc file.rs`, then the program |
| Swift `.swift` in a Swift package | `swift run` in the package folder |
| Swift `.swift` on its own | `swift file.swift` |
| Go `.go` | `go run file.go` |
| JavaScript `.js` | `node file.js` |
| Ruby `.rb` | `ruby file.rb` |
| Shell `.sh` / `.zsh` | `bash` / `zsh` |
| C / C++ | `cc` / `c++`, then the program |

The tools need to be installed: for example Python from python.org or Homebrew, and Rust from rustup.rs.

## Themes

### Change the theme

- **Settings → Themes:** press **⌘,**, open the **Themes** tab, and click any theme. Each card is a live preview of that theme.
- **Command palette:** press **⇧⌘P**, type `theme`, and pick one, such as **Theme: Desert Night**.
- **config.json:** set `"theme": "Desert Night"` and save.

Built-in themes: **One Dark**, **One Light**, **Midnight**, **Desert Motel** (teal and orange on sand) **Desert Night** (its dark version) and **Groovy Cool** (ocean teal with tangerine, from the community).

### Make your own theme

1. In **Settings → Themes**, click **Duplicate** on a theme you like, or **New Theme…**.
2. Give it a name, then change any colour with its colour picker or by typing a hex value such as `#F4924A`. The preview updates as you go.
3. Click **Save**. Your theme is stored in `~/.nucleus/themes/` and switched on.

To change it later, click **Edit** on its card. To remove it, click the trash button on its card (or right-click → **Delete…**). Deleted themes go to the macOS Trash, so you can restore them.

### Share a theme with the project

In the theme editor, click **Submit to Nucleus…**. Nucleus saves the theme, then opens a new GitHub issue with the theme already filled in. Add a screenshot if you like, then click **Submit** on GitHub. You need a GitHub account for this step.

## Settings

Press **⌘,** for the Settings window. Everything there is also stored in `~/.nucleus/config.json` (open it with **⌥⌘,**). Changes to config.json apply as soon as you save it in Nucleus. You only need the keys you want to change.

| Key | What it does | Default |
| --- | --- | --- |
| `theme` | Theme name | `"One Dark"` |
| `fontName` | Editor font (`"SF Mono"` = system monospaced) | `"SF Mono"` |
| `fontSize` | Font size in points | `13` |
| `tabWidth` | Spaces per indent level | `4` |
| `insertSpaces` | Tab key inserts spaces instead of a tab | `true` |
| `showLineNumbers` | Show the line-number gutter | `true` |
| `showGitGutter` | Show git change markers beside line numbers | `true` |
| `highlightCurrentLine` | Shade the line the cursor is on | `true` |
| `wrapLines` | Wrap long lines instead of scrolling sideways | `false` |
| `ignoredNames` | Files and folders hidden from the tree | `[".git", ".DS_Store", "node_modules", ".build", "DerivedData"]` |

Example:

```json
{
  "theme": "Desert Night",
  "fontSize": 14,
  "wrapLines": true
}
```

## Git and GitHub

Nucleus uses the `git` already on your Mac. Any folder that's a Git repository shows its branch next to the folder name and in the status bar.

### Connect your GitHub account

Nucleus doesn't ask for passwords itself, so set up Git and GitHub once in Terminal. After that, committing and pushing from Nucleus just works.

1. **Install Git** if you haven't: run `xcode-select --install`, or install Xcode.
2. **Tell Git who you are.** These details are attached to your commits:

   ```bash
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```

3. **Sign in to GitHub.** The easiest way is the GitHub CLI:

   ```bash
   brew install gh
   gh auth login        # choose GitHub.com, HTTPS, and log in with your browser
   gh auth setup-git    # lets git use that login when pushing
   ```

   Without Homebrew: create a personal access token at github.com → Settings → Developer settings → Personal access tokens. Run `git push` once in Terminal and paste the token when asked for a password. macOS saves it in your Keychain for next time.

   Or use SSH: run `ssh-keygen -t ed25519`, add the contents of `~/.ssh/id_ed25519.pub` at github.com → Settings → SSH and GPG keys, and use `git@github.com:…` addresses for your repositories.

4. **Check it works:** in a repository, run `git push` in Terminal. If it pushes without asking for anything, Nucleus can push too.

To put a new project on GitHub: `gh repo create` in its folder, or create an empty repository on github.com and follow the commands it shows.

### The git panel

Press **⌃9** to open it. It works on the folder of the file you're editing.

- **Changes** lists modified and new files. Click **+** to stage one, or **Stage All**.
- **Staged Changes** lists what will be committed. Click **−** to unstage.
- Type a message, then click **Commit** (⌘↩) or **Commit & Push** (⇧⌘↩).
- If your branch has commits that aren't on GitHub yet, a **Push** button shows how many. A branch that has never been pushed shows **Publish branch to origin**.

### Change markers

Next to the line numbers, while you type, before you save:

- **Green bar:** added lines
- **Amber bar:** changed lines
- **Red wedge:** lines removed here

File names in the tree are coloured the same way, with a letter: **M** modified, **A** added, **U** untracked, **D** deleted.

## Editing tips

- **Find and replace:** in the find bar, **Aa** matches case, **\b** matches whole words, and **.\*** turns on regular expressions. With `.*` on, `$1`, `$2` and so on in the replace text insert the matching groups. **Replace All** is a single undo.
- **Markdown lists:** in a `.md` file, Return continues a list (`-`, `*`, `+`, `1.`, `- [ ]`). Return on an empty item ends the list.
- **Auto-indent:** new lines keep the current indentation, plus one level after `{`, `[` or `(`.
- **Tabs remember their place:** switching tabs keeps each file's scroll position, cursor and undo history.

## Packages

Packages add commands, languages and themes. They live in `~/.nucleus/packages/`. After adding or changing one, run **Packages: Reload All** from the command palette. See [PACKAGES.md](PACKAGES.md) for how to write one.

## Troubleshooting

- **Push fails with an authentication error.** Git isn't signed in to GitHub yet. Follow [Connect your GitHub account](#connect-your-github-account), then try again.
- **The Dock shows an old or blank icon after an update.** Quit Nucleus and open it again.
- **A setting didn't apply.** Make sure config.json is valid JSON. Run **Settings View: Reload** from the command palette.
- **Nucleus won't open on my Mac.** Nucleus needs a Mac with Apple silicon and macOS 14 Sonoma or later.

Found a bug or have an idea? Choose **Help → Report an Issue…**.
