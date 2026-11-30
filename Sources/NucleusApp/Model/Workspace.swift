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

enum PaletteMode: Equatable {
    case commands, files, goToLine
}

/// The window's state: project folder, open tabs, settings, git and commands.
@MainActor
final class Workspace: ObservableObject {
    @Published var rootURL: URL? = nil
    @Published var tree: [FileNode] = []
    @Published var documents: [EditorDocument] = []
    @Published var activeID: UUID? = nil
    @Published var settings: EditorSettings
    @Published var themes: [Theme]
    @Published var showSidebar = true
    @Published var showGitPanel = false
    @Published var palette: PaletteMode? = nil
    @Published var gitFiles: [GitFileStatus] = []
    @Published var branch: String? = nil
    @Published var notices: [Notice] = []
    @Published var commitMessage = ""

    let status = EditorStatus()
    let commands = CommandRegistry()
    private(set) var repo: GitRepository?
    private(set) lazy var packages = PackageManager(workspace: self)
    private var started = false

    init() {
        SettingsStore.bootstrapIfNeeded()
        settings = SettingsStore.load()
        themes = ThemeStore.all()
        registerBuiltInCommands()
    }

    /// Called once the window is on screen.
    func start() {
        guard !started else { return }
        started = true
        packages.loadAll()
        openLaunchArguments()
    }

    var theme: Theme { ThemeStore.named(settings.theme, in: themes) }
    var activeDocument: EditorDocument? { documents.first { $0.id == activeID } }
    var activeController: EditorController? { activeDocument?.controller }
    var allFiles: [FileNode] { FileNode.flattenFiles(tree) }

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
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            if isDir.boolValue { openFolder(url) } else { openFile(url) }
        }
    }

    func openFolder(_ url: URL) {
        rootURL = url
        NSDocumentController.shared.noteNewRecentDocumentURL(url)
        refreshTree()
        refreshGit()
    }

    func refreshTree() {
        guard let root = rootURL else { tree = []; return }
        let ignored = Set(settings.ignoredNames)
        Task.detached(priority: .userInitiated) { [weak self] in
            let nodes = FileNode.load(root, ignored: ignored)
            await self?.setTree(nodes, for: root)
        }
    }

    private func setTree(_ nodes: [FileNode], for root: URL) {
        if rootURL == root { tree = nodes }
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
        activeID = doc.id
        // Focus after SwiftUI has swapped the editor in.
        Task { @MainActor in
            let c = self.controller(for: doc)
            c.didBecomeActive()
            c.focus()
        }
    }

    func save(_ doc: EditorDocument? = nil) {
        guard let doc = doc ?? activeDocument else { return }
        guard doc.url != nil else { return saveAs(doc) }
        write(doc, to: nil)
    }

    func saveAs(_ doc: EditorDocument? = nil) {
        guard let doc = doc ?? activeDocument else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = doc.displayName
        if let root = rootURL { panel.directoryURL = root }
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

    // MARK: Git

    func refreshGit() {
        guard let root = rootURL else {
            repo = nil; gitFiles = []; branch = nil
            return
        }
        Task.detached(priority: .utility) { [weak self] in
            let repo = GitRepository.find(containing: root)
            let files = repo?.status() ?? []
            let branch = repo?.currentBranch()
            await self?.setGit(repo: repo, files: files, branch: branch)
        }
    }

    private func setGit(repo: GitRepository?, files: [GitFileStatus], branch: String?) {
        self.repo = repo
        self.gitFiles = files
        self.branch = branch
        activeController?.didBecomeActive()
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
