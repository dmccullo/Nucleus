// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import SwiftUI
import NucleusCore

/// Caret position for the status bar. Kept separate from `Workspace` so moving the
/// caret only re-renders the status bar, not the whole window.
@MainActor
final class EditorStatus: ObservableObject {
    @Published var line = 1
    @Published var column = 1
    @Published var selectionLength = 0
}

struct Notice: Identifiable, Equatable {
    enum Kind { case info, success, error }
    let id = UUID()
    let message: String
    let kind: Kind
}

/// A top-level folder in the project. A project can hold several.
struct ProjectRoot: Identifiable, Equatable {
    var id: URL { url }
    let url: URL
    var nodes: [FileNode] = []
    var name: String { url.lastPathComponent }
}

/// Git state for one project folder.
struct RootGit {
    let repo: GitRepository
    var files: [GitFileStatus]
    var branch: String?
    var hasUpstream: Bool
    var ahead: Int
}

enum FindBarMode: Equatable {
    case find, replace
}

enum PaletteMode: Equatable {
    case commands, files, goToLine
}

/// The window's state: project folders, open tabs, settings, git and commands.
@MainActor
final class Workspace: ObservableObject {
    /// Every folder open in the project tree, in the order they were added.
    @Published var roots: [ProjectRoot] = [] { didSet { searchFileIndex = nil } }
    /// The folder the user last picked in the tree; used when no file is active.
    @Published var focusedRootURL: URL? = nil
    /// Git state per project folder (keyed by the folder's URL).
    @Published private(set) var git: [URL: RootGit] = [:]
    @Published var documents: [EditorDocument] = []
    @Published var activeID: UUID? = nil
    @Published var settings: EditorSettings
    @Published var themes: [Theme]
    @Published var showSidebar = true
    @Published var showGitPanel = false
    /// The search bar's drop-down is open (and in which starting mode).
    @Published var palette: PaletteMode? = nil
    /// Typing in the search bar changes only this object, so a keystroke redraws the
    /// search field and its drop-down, not the whole window.
    let search = SearchState()
    var searchQuery: String {
        get { search.query }
        set { search.query = newValue }
    }
    var searchSelection: Int {
        get { search.selection }
        set { search.selection = newValue }
    }
    /// Every file in the project folders, flattened once for the search bar
    /// (rebuilt when the folders or the tree change).
    var searchFileIndex: [SearchFileEntry]?
    var searchTask: Task<Void, Never>?
    /// Bumped to ask the search field to take keyboard focus.
    @Published var searchFocusRequest = 0
    /// Set to a tab's id to start renaming it in place (an unsaved tab with ⇧⌘R).
    @Published var renameTabRequest: TabRenameRequest?
    struct TabRenameRequest: Equatable {
        let tab: UUID
        let token = UUID()
    }
    /// Most recently opened files, newest first (remembered between launches).
    @Published private(set) var recentFiles: [URL] = []
    /// The file or folder last selected in the tree (file commands act on it).
    @Published var treeSelection: URL? = nil
    /// The "type a name" sheet for new file / new folder / rename.
    @Published var namePrompt: NamePrompt? = nil
    @Published var notices: [Notice] = []
    @Published var commitMessage = ""

    // Terminal
    @Published var showTerminal = false
    @Published private(set) var terminalSession: TerminalSession?

    // Find & replace
    @Published var findBarMode: FindBarMode? = nil
    @Published var findQuery = ""
    @Published var replaceText = ""
    @Published var findOptions = FindOptions()
    @Published var findTotal = 0
    @Published var findCurrent: Int? = nil
    @Published var findInvalidRegex = false
    /// Bumped to ask the find bar to focus (and select) its search field.
    @Published var findFocusRequest = 0
    private weak var searchedController: EditorController?

    let status = EditorStatus()
    let commands = CommandRegistry()
    private(set) lazy var packages = PackageManager(workspace: self)
    private var started = false

    init() {
        SettingsStore.bootstrapIfNeeded()
        settings = SettingsStore.load()
        themes = ThemeStore.all()
        registerBuiltInCommands()
        search.onQueryChange = { [weak self] in self?.updateSearchResults() }
    }

    /// Called once the window is on screen.
    func start() {
        guard !started else { return }
        started = true
        packages.loadAll()
        restoreFolders()
        restoreRecentFiles()
        openLaunchArguments()
    }

    var theme: Theme { ThemeStore.named(settings.theme, in: themes) }
    var activeDocument: EditorDocument? { documents.first { $0.id == activeID } }
    var activeController: EditorController? { activeDocument?.controller }
    var allFiles: [FileNode] { roots.flatMap { FileNode.flattenFiles($0.nodes) } }

    // MARK: Project folders

    /// The folder holding the active tab's file, else the last folder picked in the
    /// tree, else the first folder. The tree highlights it; git acts on it.
    var activeRootURL: URL? {
        if let url = activeDocument?.url, let root = rootURL(containing: url) { return root }
        if let focused = focusedRootURL, roots.contains(where: { $0.url == focused }) { return focused }
        return roots.first?.url
    }

    /// Kept for code that thinks in terms of "the" project folder.
    var rootURL: URL? { activeRootURL }

    /// The deepest project folder containing `url`.
    func rootURL(containing url: URL) -> URL? {
        let path = url.standardizedFileURL.path
        return roots
            .filter { path == $0.url.path || path.hasPrefix($0.url.path + "/") }
            .max { $0.url.path.count < $1.url.path.count }?.url
    }

    var activeGit: RootGit? { activeRootURL.flatMap { git[$0] } }
    var repo: GitRepository? { activeGit?.repo }
    var gitFiles: [GitFileStatus] { activeGit?.files ?? [] }
    var branch: String? { activeGit?.branch }

    /// The repository for a file, so the gutter works in every open folder.
    func repo(for fileURL: URL) -> GitRepository? {
        rootURL(containing: fileURL).flatMap { git[$0]?.repo }
    }

    /// "folder › path/inside" for display, or nil when the file is outside the project.
    func projectRelativePath(of url: URL) -> String? {
        guard let root = rootURL(containing: url) else { return nil }
        let rel = String(url.standardizedFileURL.path.dropFirst(root.path.count)).trimmingCharacters(in: ["/"])
        return roots.count > 1 ? "\(root.lastPathComponent) › \(rel)" : rel
    }

    func removeFolder(_ url: URL) {
        roots.removeAll { $0.url == url }
        git[url] = nil
        if focusedRootURL == url { focusedRootURL = nil }
        rememberFolders()
    }

    private static let foldersKey = "NucleusOpenFolders"
    private static let recentFilesKey = "NucleusRecentFiles"

    private func noteRecent(_ url: URL) {
        let url = url.standardizedFileURL
        recentFiles.removeAll { $0 == url }
        recentFiles.insert(url, at: 0)
        if recentFiles.count > 12 { recentFiles.removeLast(recentFiles.count - 12) }
        UserDefaults.standard.set(recentFiles.map(\.path), forKey: Self.recentFilesKey)
    }

    private func restoreRecentFiles() {
        let paths = UserDefaults.standard.stringArray(forKey: Self.recentFilesKey) ?? []
        recentFiles = paths.filter { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    func rememberFolders() {
        UserDefaults.standard.set(roots.map(\.url.path), forKey: Self.foldersKey)
    }

    private func restoreFolders() {
        let paths = UserDefaults.standard.stringArray(forKey: Self.foldersKey) ?? []
        for path in paths where FileManager.default.fileExists(atPath: path) {
            addFolder(URL(fileURLWithPath: path, isDirectory: true), remember: false)
        }
    }

    func controller(for document: EditorDocument) -> EditorController {
        if let c = document.controller { return c }
        let c = EditorController(document: document, workspace: self)
        document.controller = c
        return c
    }

    // MARK: Files & folders

    func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Open"
        panel.message = "Folders are added to the project; files open in a tab."
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            if isDir.boolValue { openFolder(url) } else { openFile(url) }
        }
    }

    /// Adds a folder to the project (or focuses it if it's already there).
    func openFolder(_ url: URL) {
        addFolder(url, remember: true)
    }

    private func addFolder(_ url: URL, remember: Bool) {
        let url = url.standardizedFileURL
        focusedRootURL = url
        guard !roots.contains(where: { $0.url == url }) else { return }
        roots.append(ProjectRoot(url: url))
        if remember {
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            rememberFolders()
        }
        loadTree(for: url)
        refreshGit()
    }

    func refreshTree() {
        for root in roots { loadTree(for: root.url) }
    }

    private func loadTree(for root: URL) {
        let ignored = Set(settings.ignoredNames)
        Task.detached(priority: .userInitiated) { [weak self] in
            let nodes = FileNode.load(root, ignored: ignored)
            await self?.setNodes(nodes, for: root)
        }
    }

    private func setNodes(_ nodes: [FileNode], for root: URL) {
        if let i = roots.firstIndex(where: { $0.url == root }) { roots[i].nodes = nodes }
    }

    func openFile(_ url: URL) {
        if let existing = documents.first(where: { $0.url?.standardizedFileURL == url.standardizedFileURL }) {
            activate(existing)
            return
        }
        do {
            let doc = try EditorDocument.open(url)
            // Replace a pristine untitled tab instead of piling up empties.
            if let active = activeDocument, active.url == nil, !active.isDirty,
               (active.controller?.currentText ?? active.text).isEmpty,
               let index = documents.firstIndex(where: { $0.id == active.id }) {
                documents[index] = doc
            } else {
                documents.append(doc)
            }
            activate(doc)
            noteRecent(url)
        } catch {
            notify("Couldn't open \(url.lastPathComponent): \(error.localizedDescription)", .error)
        }
    }

    func openFile(atPath path: String) {
        let url = path.hasPrefix("/") ? URL(fileURLWithPath: path)
            : (rootURL ?? FileManager.default.homeDirectoryForCurrentUser).appendingPathComponent(path)
        openFile(url)
    }

    func newFile() {
        let doc = EditorDocument(url: nil, text: "")
        documents.append(doc)
        activate(doc)
    }

    func activate(_ doc: EditorDocument) {
        if activeID != doc.id { activeController?.saveScrollPosition() }
        activeID = doc.id
        // Focus after SwiftUI has swapped the editor in.
        Task { @MainActor in
            let c = self.controller(for: doc)
            c.didBecomeActive()
            if self.findBarMode != nil {
                self.runSearch(select: false)
            } else {
                c.focus()
            }
        }
    }

    // MARK: Find & replace

    func showFind(replace: Bool) {
        guard activeController != nil else { return }
        findBarMode = replace ? .replace : .find
        // Like most editors: a single-line selection becomes the search text.
        if let selected = activeController?.selectedText, !selected.isEmpty, !selected.contains("\n") {
            findQuery = selected
        }
        findFocusRequest += 1
        runSearch(select: false)
    }

    func closeFind() {
        findBarMode = nil
        searchedController?.clearSearch()
        searchedController = nil
        activeController?.focus()
    }

    func runSearch(select: Bool = true) {
        guard let controller = activeController else { return }
        if searchedController !== controller { searchedController?.clearSearch() }
        searchedController = controller
        let total = controller.search(findQuery, options: findOptions, select: select)
        findInvalidRegex = total == nil
        updateFindStatus(from: controller)
    }

    func findNext() { step(1) }
    func findPrevious() { step(-1) }

    private func step(_ direction: Int) {
        if findBarMode == nil || findQuery.isEmpty { showFind(replace: false); return }
        guard let controller = activeController else { return }
        if searchedController !== controller { runSearch(select: false) }
        controller.selectMatch(step: direction)
        updateFindStatus(from: controller)
    }

    func useSelectionForFind() {
        guard let selected = activeController?.selectedText, !selected.isEmpty else { return }
        findQuery = selected
        if findBarMode == nil { findBarMode = .find }
        runSearch(select: false)
    }

    func replaceCurrent() {
        guard let controller = activeController, !findQuery.isEmpty else { return }
        if searchedController !== controller { runSearch(select: true) }
        controller.replaceCurrentMatch(with: replaceText)
        updateFindStatus(from: controller)
    }

    func replaceAll() {
        guard let controller = activeController, !findQuery.isEmpty else { return }
        if searchedController !== controller { runSearch(select: false) }
        let count = controller.replaceAllMatches(with: replaceText)
        updateFindStatus(from: controller)
        notify(count == 0 ? "No matches to replace" : "Replaced \(count) match\(count == 1 ? "" : "es")",
               count == 0 ? .info : .success)
    }

    /// Called by the editor when edits change the matches.
    func searchDidChange(in controller: EditorController) {
        if controller === searchedController { updateFindStatus(from: controller) }
    }

    private func updateFindStatus(from controller: EditorController) {
        findTotal = controller.matchCount
        findCurrent = controller.currentMatch
    }

    func save(_ doc: EditorDocument? = nil) {
        guard let doc = doc ?? activeDocument else { return }
        guard doc.url != nil else { return saveAs(doc) }
        write(doc, to: nil)
    }

    /// Asks where to save. `folder` is where the panel starts (else the project folder).
    func saveAs(_ doc: EditorDocument? = nil, in folder: URL? = nil) {
        guard let doc = doc ?? activeDocument else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = doc.displayName
        if let start = folder ?? rootURL { panel.directoryURL = start }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        write(doc, to: url)
        refreshTree()
    }

    private func write(_ doc: EditorDocument, to url: URL?) {
        do {
            try doc.save(to: url)
            didSave(doc)
        } catch {
            notify("Save failed: \(error.localizedDescription)", .error)
        }
    }

    private func didSave(_ doc: EditorDocument) {
        guard let url = doc.url?.standardizedFileURL else { return }
        if url == NucleusPaths.config.standardizedFileURL {
            reloadSettings()
            notify("Settings reloaded", .success)
        } else if url.deletingLastPathComponent() == NucleusPaths.themes.standardizedFileURL {
            reloadThemes()
        }
        refreshGit()
    }

    /// Returns false if the user cancelled.
    @discardableResult
    func close(_ doc: EditorDocument) -> Bool {
        if doc.isDirty {
            let alert = NSAlert()
            alert.messageText = "Save changes to \(doc.displayName)?"
            alert.informativeText = "Your changes will be lost if you don't save them."
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Don't Save")
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                save(doc)
                if doc.isDirty { return false } // save was cancelled or failed
            case .alertSecondButtonReturn:
                return false
            default:
                break
            }
        }
        guard let index = documents.firstIndex(where: { $0.id == doc.id }) else { return true }
        documents.remove(at: index)
        if activeID == doc.id {
            if documents.isEmpty {
                activeID = nil
            } else {
                activate(documents[min(index, documents.count - 1)])
            }
        }
        return true
    }

    func closeActive() {
        if let doc = activeDocument { close(doc) }
    }

    func cycleTab(by offset: Int) {
        guard !documents.isEmpty,
              let i = documents.firstIndex(where: { $0.id == activeID }) else { return }
        activate(documents[(i + offset + documents.count) % documents.count])
    }

    /// Asks about unsaved tabs before quitting. Returns false to cancel the quit.
    func confirmQuit() -> Bool {
        for doc in documents where doc.isDirty {
            if !close(doc) { return false }
        }
        return true
    }

    // MARK: Settings & themes

    func reloadSettings() {
        settings = SettingsStore.load()
        refreshTree()
    }

    func reloadThemes() {
        themes = ThemeStore.all()
    }

    func updateSettings(_ change: (inout EditorSettings) -> Void) {
        var s = settings
        change(&s)
        settings = s
        do { try SettingsStore.save(s) } catch {
            notify("Couldn't save settings: \(error.localizedDescription)", .error)
        }
    }

    func openConfigFile() { openFile(NucleusPaths.config) }

    // MARK: Terminal

    /// The folder of the file being edited — where the terminal starts and runs things.
    var currentFileDirectory: URL {
        activeDocument?.url?.deletingLastPathComponent()
            ?? activeRootURL
            ?? FileManager.default.homeDirectoryForCurrentUser
    }

    var isTerminalVisible: Bool { showTerminal && terminalSession != nil }

    func toggleTerminal() {
        isTerminalVisible ? hideTerminal() : openTerminal()
    }

    /// Shows the terminal, starting a shell in the current file's folder if needed.
    func openTerminal() {
        if terminalSession?.isRunning != true { startNewTerminal() }
        showTerminal = true
        focusTerminalSoon()
    }

    func hideTerminal() {
        showTerminal = false
        activeController?.focus()
    }

    /// Ends the current shell (if any) and starts a new one in the current file's folder.
    func startNewTerminal() {
        terminalSession?.terminate()
        let session = TerminalSession()
        terminalSession = session
        session.start(in: currentFileDirectory)
        showTerminal = true
        focusTerminalSoon()
    }

    func terminalGoToFileFolder() {
        guard let session = terminalSession, session.isRunning else { return startNewTerminal() }
        session.changeDirectory(to: currentFileDirectory)
        showTerminal = true
        focusTerminalSoon()
    }

    func toggleTerminalPosition() {
        updateSettings { $0.terminalPosition = $0.terminalPosition == "left" ? "bottom" : "left" }
        focusTerminalSoon()
    }

    /// Run File (⌘R): saves the file, then runs it in the terminal from its folder.
    func runActiveFile() {
        guard let doc = activeDocument, let url = doc.url else {
            notify("Save the file first, then run it.", .info)
            return
        }
        if doc.isDirty { save(doc) }
        guard let command = RunCommand.command(for: url) else {
            notify("Nucleus doesn't know how to run .\(url.pathExtension) files yet.", .info)
            return
        }
        if terminalSession?.isRunning != true { startNewTerminal() }
        showTerminal = true
        terminalSession?.run(command)
        focusTerminalSoon()
    }

    private func focusTerminalSoon() {
        // After SwiftUI has placed the terminal view in the window.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 80_000_000)
            self?.terminalSession?.focus()
        }
    }

    /// Opens the user guide in a tab. Uses the copy shipped inside Nucleus.app (copied
    /// to ~/.nucleus so the bundle is never edited); falls back to GitHub otherwise.
    func openHelp() {
        guard let bundled = Bundle.main.url(forResource: "HELP", withExtension: "md") else {
            NSWorkspace.shared.open(Self.projectRepository.appendingPathComponent("blob/main/docs/HELP.md"))
            return
        }
        NucleusPaths.ensureExists()
        let copy = NucleusPaths.home.appendingPathComponent("Nucleus Help.md")
        if let open = documents.first(where: { $0.url?.standardizedFileURL == copy.standardizedFileURL }) {
            activate(open)
            return
        }
        try? FileManager.default.removeItem(at: copy)
        do {
            try FileManager.default.copyItem(at: bundled, to: copy)
            openFile(copy)
        } catch {
            NSWorkspace.shared.open(bundled)
        }
    }

    /// Where theme submissions go.
    static let projectRepository = URL(string: "https://github.com/dmccullo/Nucleus")!

    /// Writes a custom theme to `~/.nucleus/themes/<slug>.json` and switches to it.
    /// `replacing` is the theme's previous name when editing, so a rename doesn't
    /// leave the old file behind. Returns false (with a notice) if it couldn't save.
    @discardableResult
    func saveTheme(_ theme: Theme, replacing originalName: String? = nil) -> Bool {
        var theme = theme
        theme.name = theme.name.trimmingCharacters(in: .whitespaces)
        guard !theme.name.isEmpty, !Theme.builtIn.contains(where: { $0.name == theme.name }) else {
            notify("Choose a name that isn't a built-in theme.", .error)
            return false
        }
        NucleusPaths.ensureExists()
        let url = NucleusPaths.themes.appendingPathComponent("\(theme.fileSlug).json")
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(theme).write(to: url, options: .atomic)
            if let originalName, originalName != theme.name,
               let old = themes.first(where: { $0.name == originalName }), !old.isBuiltIn {
                let oldURL = NucleusPaths.themes.appendingPathComponent("\(old.fileSlug).json")
                if oldURL != url { try? FileManager.default.removeItem(at: oldURL) }
            }
        } catch {
            notify("Couldn't save the theme: \(error.localizedDescription)", .error)
            return false
        }
        reloadThemes()
        updateSettings { $0.theme = theme.name }
        notify("Saved theme “\(theme.name)”", .success)
        return true
    }

    /// Moves a custom theme's file to the Trash. If it was in use, switches to the
    /// built-in theme of the same kind (dark or light).
    func deleteTheme(_ theme: Theme) {
        guard !theme.isBuiltIn else { return }
        let files = (try? FileManager.default.contentsOfDirectory(
            at: NucleusPaths.themes, includingPropertiesForKeys: nil)) ?? []
        var removed = false
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let saved = try? JSONDecoder().decode(Theme.self, from: data),
                  saved.name == theme.name else { continue }
            do {
                try FileManager.default.trashItem(at: file, resultingItemURL: nil)
                removed = true
            } catch {
                notify("Couldn't delete “\(theme.name)”: \(error.localizedDescription)", .error)
                return
            }
        }
        guard removed else {
            notify("“\(theme.name)” comes from a package, so remove it by removing the package.", .info)
            return
        }
        let wasActive = settings.theme == theme.name
        reloadThemes()
        if wasActive {
            updateSettings { $0.theme = theme.isDark ? Theme.oneDark.name : Theme.oneLight.name }
        }
        notify("Moved “\(theme.name)” to the Trash", .success)
    }

    /// Opens a pre-filled GitHub issue containing the theme's JSON.
    func submitTheme(_ theme: Theme) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = (try? encoder.encode(theme)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        let body = """
        I'd like to submit a theme for Nucleus.

        **Name:** \(theme.name)
        **Dark theme:** \(theme.isDark ? "yes" : "no")

        <!-- A screenshot of the theme in use helps reviewers. Drag one in here. -->

        ```json
        \(json)
        ```
        """
        var components = URLComponents(url: Self.projectRepository.appendingPathComponent("issues/new"),
                                       resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "title", value: "Theme submission: \(theme.name)"),
            URLQueryItem(name: "body", value: body)
        ]
        guard let url = components?.url else { return }
        NSWorkspace.shared.open(url)
        notify("Opened a GitHub issue for “\(theme.name)” — review it and click Submit.", .info)
    }

    // MARK: Git

    func refreshGit() {
        let folders = roots.map(\.url)
        Task.detached(priority: .utility) { [weak self] in
            var result: [URL: RootGit] = [:]
            for folder in folders {
                guard let repo = GitRepository.find(containing: folder) else { continue }
                let upstream = repo.upstreamStatus()
                result[folder] = RootGit(repo: repo, files: repo.status(), branch: repo.currentBranch(),
                                         hasUpstream: upstream.hasUpstream, ahead: upstream.ahead)
            }
            await self?.setGit(result)
        }
    }

    private func setGit(_ result: [URL: RootGit]) {
        // Drop results for folders removed while git was running.
        git = result.filter { url, _ in roots.contains { $0.url == url } }
        activeController?.refreshGitGutter()
    }

    func runGit(_ label: String, _ operation: @escaping @Sendable (GitRepository) throws -> Void,
                onSuccess: (() -> Void)? = nil) {
        guard let repo else { notify("This folder isn't a git repository.", .error); return }
        Task { [weak self] in
            let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                do { try operation(repo); return nil } catch { return error.localizedDescription }
            }.value
            self?.finishGit(label: label, failure: failure, onSuccess: onSuccess)
        }
    }

    private func finishGit(label: String, failure: String?, onSuccess: (() -> Void)?) {
        if let failure {
            notify("\(label) failed: \(failure)", .error)
        } else {
            onSuccess?()
        }
        refreshGit()
    }

    func stage(_ file: GitFileStatus) { runGit("Stage") { try $0.stage(file.path) } }
    func unstage(_ file: GitFileStatus) { runGit("Unstage") { try $0.unstage(file.path) } }
    func stageAll() { runGit("Stage all") { try $0.stageAll() } }

    func push() {
        runGit("Push", { try $0.push() }) { [weak self] in self?.notify("Pushed", .success) }
    }

    func commitAndPush() {
        let message = commitMessage
        runGit("Commit & push", { repo in
            try repo.commit(message: message)
            try repo.push()
        }) { [weak self] in
            self?.commitMessage = ""
            self?.notify("Committed and pushed", .success)
        }
    }

    func commit() {
        let message = commitMessage
        runGit("Commit", { try $0.commit(message: message) }) { [weak self] in
            self?.commitMessage = ""
            self?.notify("Committed", .success)
        }
    }

    // MARK: Notifications

    func notify(_ message: String, _ kind: Notice.Kind = .info) {
        let notice = Notice(message: message, kind: kind)
        notices.append(notice)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: kind == .error ? 7_000_000_000 : 4_000_000_000)
            self?.notices.removeAll { $0.id == notice.id }
        }
    }
}
