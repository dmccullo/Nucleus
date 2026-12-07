// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import AppKit
import NucleusCore

/// A small "type a name" sheet: new file, new folder, rename.
struct NamePrompt: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let confirmTitle: String
    let initialName: String
    /// Returns an error to show, or nil when done (the sheet then closes).
    let onConfirm: (String) -> String?
}

/// File management for the project tree: new file, new folder, rename, move to Trash.
extension Workspace {
    /// What file commands act on: the item selected in the tree, else the active file.
    var fileCommandTarget: URL? { treeSelection ?? activeDocument?.url }

    /// The folder new items go into: the target itself if it's a folder, else its
    /// parent; failing that, the active project folder.
    func folder(for target: URL?) -> URL? {
        if let target {
            return isDirectory(target) ? target : target.deletingLastPathComponent()
        }
        return activeRootURL
    }

    func promptNewFile(in target: URL? = nil) {
        guard let folder = folder(for: target ?? fileCommandTarget) else {
            notify("Open a folder first (⌘O), then add files to it.", .info)
            return
        }
        namePrompt = NamePrompt(
            title: "New File",
            message: "In \(displayPath(folder)). Use “/” to create subfolders, e.g. src/main.rs.",
            confirmTitle: "Create",
            initialName: ""
        ) { [unowned self] name in
            self.createItem(named: name, in: folder, isFolder: false)
        }
    }

    func promptNewFolder(in target: URL? = nil) {
        guard let folder = folder(for: target ?? fileCommandTarget) else {
            notify("Open a folder first (⌘O), then add folders to it.", .info)
            return
        }
        namePrompt = NamePrompt(
            title: "New Folder",
            message: "In \(displayPath(folder)).",
            confirmTitle: "Create",
            initialName: ""
        ) { [unowned self] name in
            self.createItem(named: name, in: folder, isFolder: true)
        }
    }

    func promptRename(_ target: URL? = nil) {
        if target == nil, treeSelection == nil, let doc = activeDocument, doc.url == nil {
            renameTabRequest = TabRenameRequest(tab: doc.id)
            return
        }
        guard let url = (target ?? fileCommandTarget)?.standardizedFileURL else {
            notify("Select a file or folder in the tree to rename it.", .info)
            return
        }
        namePrompt = NamePrompt(
            title: "Rename",
            message: "Rename “\(url.lastPathComponent)” in \(displayPath(url.deletingLastPathComponent())).",
            confirmTitle: "Rename",
            initialName: url.lastPathComponent
        ) { [unowned self] name in
            self.rename(url, to: name)
        }
    }

    /// Asks, then moves a file or folder to the Trash (closing its open tabs first).
    func confirmMoveToTrash(_ target: URL? = nil) {
        guard let url = (target ?? fileCommandTarget)?.standardizedFileURL else {
            notify("Select a file or folder in the tree first.", .info)
            return
        }
        if roots.contains(where: { $0.url == url }) {
            notify("That's a project folder. Use “Remove Folder from Project” to take it out of the tree.", .info)
            return
        }
        let alert = NSAlert()
        alert.messageText = "Move “\(url.lastPathComponent)” to the Trash?"
        alert.informativeText = isDirectory(url)
            ? "The folder and everything in it go to the Trash. You can restore them from there."
            : "You can restore it from the Trash."
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        // Close tabs for anything inside; stop if the user cancels saving one.
        for doc in documents where doc.url.map({ isSameOrInside($0, url) }) == true {
            if !close(doc) { return }
        }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        } catch {
            notify("Couldn't move “\(url.lastPathComponent)” to the Trash: \(error.localizedDescription)", .error)
            return
        }
        if treeSelection.map({ isSameOrInside($0, url) }) == true { treeSelection = nil }
        refreshTree()
        refreshGit()
        notify("Moved “\(url.lastPathComponent)” to the Trash", .success)
    }

    // MARK: - Operations

    private func createItem(named rawName: String, in folder: URL, isFolder: Bool) -> String? {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        if let problem = validate(name, allowSubfolders: true) { return problem }
        let url = folder.appendingPathComponent(name).standardizedFileURL
        guard isSameOrInside(url, folder) else { return "Choose a name inside this folder." }
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) { return "“\(name)” already exists here." }
        do {
            if isFolder {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard fm.createFile(atPath: url.path, contents: Data()) else {
                    return "Couldn't create “\(name)”."
                }
            }
        } catch {
            return error.localizedDescription
        }
        treeSelection = url
        refreshTree()
        refreshGit()
        if !isFolder { openFile(url) }
        return nil
    }

    /// Renames a tab. A saved file is renamed on disk and its changes saved; an unsaved
    /// tab takes the name and asks where to save it. Returns a problem or nil.
    @discardableResult
    func renameTab(_ doc: EditorDocument, to rawName: String) -> String? {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return nil }
        if let url = doc.url {
            if name != doc.displayName, let problem = rename(url.standardizedFileURL, to: name) {
                return problem
            }
            if doc.isDirty { save(doc) }
            return nil
        }
        if let problem = validate(name, allowSubfolders: false) { return problem }
        doc.untitledName = name
        doc.grammar = GrammarRegistry.shared.grammar(forFileName: name)
        doc.controller?.setGrammar(doc.grammar)
        // Let the tab's text field finish editing before the save panel opens.
        DispatchQueue.main.async { [weak self, weak doc] in
            guard let self, let doc, doc.url == nil else { return }
            self.saveAs(doc, in: self.folder(for: self.treeSelection))
        }
        return nil
    }

    private func rename(_ url: URL, to rawName: String) -> String? {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        if name == url.lastPathComponent { return nil }
        if let problem = validate(name, allowSubfolders: false) { return problem }
        let newURL = url.deletingLastPathComponent().appendingPathComponent(name).standardizedFileURL
        let fm = FileManager.default
        let caseOnly = newURL.path.lowercased() == url.path.lowercased()
        if !caseOnly && fm.fileExists(atPath: newURL.path) { return "“\(name)” already exists here." }
        do {
            if caseOnly {
                // macOS volumes are usually case-insensitive: rename via a temporary name.
                let temp = url.deletingLastPathComponent().appendingPathComponent(".nucleus-rename-\(UUID().uuidString)")
                try fm.moveItem(at: url, to: temp)
                try fm.moveItem(at: temp, to: newURL)
            } else {
                try fm.moveItem(at: url, to: newURL)
            }
        } catch {
            return error.localizedDescription
        }
        // Keep open tabs, the tree selection and project folders pointing at the new path.
        for doc in documents {
            guard let docURL = doc.url, isSameOrInside(docURL, url) else { continue }
            let moved = URL(fileURLWithPath: newURL.path + docURL.standardizedFileURL.path.dropFirst(url.path.count))
            doc.url = moved
            doc.grammar = GrammarRegistry.shared.grammar(forFileName: moved.lastPathComponent)
            doc.controller?.setGrammar(doc.grammar)
        }
        if let selected = treeSelection, isSameOrInside(selected, url) {
            treeSelection = URL(fileURLWithPath: newURL.path + selected.standardizedFileURL.path.dropFirst(url.path.count))
        }
        if let i = roots.firstIndex(where: { $0.url == url }) {
            roots[i] = ProjectRoot(url: newURL)
            if focusedRootURL == url { focusedRootURL = newURL }
            rememberFolders()
        }
        refreshTree()
        refreshGit()
        notify("Renamed to “\(name)”", .success)
        return nil
    }

    private func validate(_ name: String, allowSubfolders: Bool) -> String? {
        if name.isEmpty { return "Enter a name." }
        if name.hasPrefix("/") { return "Use a name, not a full path." }
        let parts = name.split(separator: "/", omittingEmptySubsequences: false)
        if !allowSubfolders && parts.count > 1 { return "A name can't contain “/”." }
        if parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) { return "That name isn't valid." }
        if name.contains(":") { return "A name can't contain “:”." }
        return nil
    }

    func isSameOrInside(_ url: URL, _ folder: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let base = folder.standardizedFileURL.path
        return path == base || path.hasPrefix(base + "/")
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    private func displayPath(_ url: URL) -> String {
        projectRelativePath(of: url).map { $0.isEmpty ? url.lastPathComponent : $0 }
            ?? (url.path as NSString).abbreviatingWithTildeInPath
    }
}
