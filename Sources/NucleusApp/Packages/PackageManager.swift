// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation
import JavaScriptCore
import NucleusCore

/// `package.json` for a Nucleus package (a deliberately small subset of Atom's format).
struct PackageManifest: Decodable {
    var name: String
    var version: String?
    var description: String?
    /// Entry script, relative to the package folder. Defaults to "index.js".
    var main: String?
    /// Grammar JSON files to register (relative paths).
    var grammars: [String]?
    /// Theme JSON files to register (relative paths).
    var themes: [String]?
}

struct LoadedPackage: Identifiable {
    var id: String { manifest.name }
    let manifest: PackageManifest
    let folder: URL
    let context: JSContext?
}

/// Loads packages from `~/.nucleus/packages/<name>/` and runs their JavaScript with
/// JavaScriptCore (built into macOS — no Node, no Electron).
///
/// A package's main script uses CommonJS style, like Atom packages did:
///
///     module.exports = {
///       activate() {
///         nucleus.commands.add("my-package:hello", () => nucleus.notifications.addSuccess("Hi!"))
///       }
///     }
///
/// See docs/PACKAGES.md for the full API.
@MainActor
final class PackageManager: ObservableObject {
    @Published private(set) var loaded: [LoadedPackage] = []
    private unowned let workspace: Workspace

    init(workspace: Workspace) {
        self.workspace = workspace
    }

    func loadAll() {
        deactivateAll()
        NucleusPaths.ensureExists()
        let folders = ((try? FileManager.default.contentsOfDirectory(
            at: NucleusPaths.packages, includingPropertiesForKeys: [.isDirectoryKey])) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var count = 0
        for folder in folders {
            if load(folder) { count += 1 }
        }
        if count > 0 { workspace.notify("Loaded \(count) package\(count == 1 ? "" : "s")", .info) }
    }

    private func deactivateAll() {
        for pkg in loaded {
            if let exports = pkg.context?.objectForKeyedSubscript("module")?.objectForKeyedSubscript("exports"),
               let deactivate = exports.objectForKeyedSubscript("deactivate"), !deactivate.isUndefined {
                deactivate.call(withArguments: [])
            }
            workspace.commands.unregisterAll(from: pkg.manifest.name)
        }
        loaded = []
    }

    @discardableResult
    private func load(_ folder: URL) -> Bool {
        let manifestURL = folder.appendingPathComponent("package.json")
        guard let data = try? Data(contentsOf: manifestURL) else { return false }
        let manifest: PackageManifest
        do {
            manifest = try JSONDecoder().decode(PackageManifest.self, from: data)
        } catch {
            workspace.notify("\(folder.lastPathComponent): invalid package.json (\(error.localizedDescription))", .error)
            return false
        }

        // Declarative contributions first: grammars and themes need no code at all.
        for path in manifest.grammars ?? [] {
            let url = folder.appendingPathComponent(path)
            if let d = try? Data(contentsOf: url), let grammar = try? JSONDecoder().decode(Grammar.self, from: d) {
                GrammarRegistry.shared.register(grammar)
            } else {
                workspace.notify("\(manifest.name): couldn't load grammar \(path)", .error)
            }
        }
        for path in manifest.themes ?? [] {
            let url = folder.appendingPathComponent(path)
            if let d = try? Data(contentsOf: url), let theme = try? JSONDecoder().decode(Theme.self, from: d) {
                workspace.themes.removeAll { $0.name == theme.name }
                workspace.themes.append(theme)
            } else {
                workspace.notify("\(manifest.name): couldn't load theme \(path)", .error)
            }
        }

        let scriptURL = folder.appendingPathComponent(manifest.main ?? "index.js")
        var context: JSContext?
        if let source = try? String(contentsOf: scriptURL, encoding: .utf8) {
            context = run(source, for: manifest, scriptURL: scriptURL)
        }
        loaded.append(LoadedPackage(manifest: manifest, folder: folder, context: context))
        return true
    }

    private func run(_ source: String, for manifest: PackageManifest, scriptURL: URL) -> JSContext? {
        guard let ctx = JSContext() else { return nil }
        ctx.name = "Nucleus package: \(manifest.name)"
        let packageName = manifest.name

        ctx.exceptionHandler = { [weak self] _, exception in
            let message = exception?.toString() ?? "unknown error"
            MainActor.assumeIsolated {
                self?.workspace.notify("\(packageName): \(message)", .error)
            }
        }

        installAPI(in: ctx, packageName: packageName)

        let module = JSValue(newObjectIn: ctx)!
        module.setObject(JSValue(newObjectIn: ctx), forKeyedSubscript: "exports" as NSString)
        ctx.setObject(module, forKeyedSubscript: "module" as NSString)
        ctx.setObject(module.objectForKeyedSubscript("exports"), forKeyedSubscript: "exports" as NSString)

        ctx.evaluateScript(source, withSourceURL: scriptURL)

        if let activate = module.objectForKeyedSubscript("exports")?.objectForKeyedSubscript("activate"),
           !activate.isUndefined {
            activate.call(withArguments: [])
        }
        return ctx
    }

    // MARK: - The `nucleus` API exposed to JavaScript

    private func installAPI(in ctx: JSContext, packageName: String) {
        let nucleus = JSValue(newObjectIn: ctx)!
        // JavaScriptCore calls these blocks synchronously on the thread running the
        // script, which is always the main thread here.
        let ref = WeakRef(workspace)

        // console.log
        let console = JSValue(newObjectIn: ctx)!
        let log: @convention(block) (String) -> Void = { message in
            print("[\(packageName)] \(message)")
        }
        console.setObject(log, forKeyedSubscript: "log" as NSString)
        console.setObject(log, forKeyedSubscript: "error" as NSString)
        ctx.setObject(console, forKeyedSubscript: "console" as NSString)

        // nucleus.commands
        let commands = JSValue(newObjectIn: ctx)!
        let addCommand: @convention(block) (String, JSValue) -> Void = { id, callback in
            MainActor.assumeIsolated {
                ref.value?.commands.register(EditorCommand(id: id, source: packageName) {
                    callback.call(withArguments: [])
                })
            }
        }
        let runCommand: @convention(block) (String) -> Bool = { id in
            MainActor.assumeIsolated { ref.value?.commands.run(id) ?? false }
        }
        commands.setObject(addCommand, forKeyedSubscript: "add" as NSString)
        commands.setObject(runCommand, forKeyedSubscript: "run" as NSString)
        nucleus.setObject(commands, forKeyedSubscript: "commands" as NSString)

        // nucleus.workspace / nucleus.editor
        let editor = JSValue(newObjectIn: ctx)!
        let getText: @convention(block) () -> String = {
            MainActor.assumeIsolated { ref.value?.activeController?.currentText ?? "" }
        }
        let getSelectedText: @convention(block) () -> String = {
            MainActor.assumeIsolated { ref.value?.activeController?.selectedText ?? "" }
        }
        let insertText: @convention(block) (String) -> Void = { text in
            MainActor.assumeIsolated { ref.value?.activeController?.insertAtCursor(text) }
        }
        let getPath: @convention(block) () -> String? = {
            MainActor.assumeIsolated { ref.value?.activeDocument?.url?.path }
        }
        let getLanguage: @convention(block) () -> String = {
            MainActor.assumeIsolated { ref.value?.activeDocument?.languageName ?? "" }
        }
        let goToLine: @convention(block) (Int) -> Void = { line in
            MainActor.assumeIsolated { ref.value?.activeController?.goToLine(line) }
        }
        editor.setObject(getText, forKeyedSubscript: "getText" as NSString)
        editor.setObject(getSelectedText, forKeyedSubscript: "getSelectedText" as NSString)
        editor.setObject(insertText, forKeyedSubscript: "insertText" as NSString)
        editor.setObject(getPath, forKeyedSubscript: "getPath" as NSString)
        editor.setObject(getLanguage, forKeyedSubscript: "getLanguage" as NSString)
        editor.setObject(goToLine, forKeyedSubscript: "goToLine" as NSString)
        nucleus.setObject(editor, forKeyedSubscript: "editor" as NSString)

        let workspaceAPI = JSValue(newObjectIn: ctx)!
        let openFile: @convention(block) (String) -> Void = { path in
            MainActor.assumeIsolated { ref.value?.openFile(atPath: path) }
        }
        let projectPath: @convention(block) () -> String? = {
            MainActor.assumeIsolated { ref.value?.rootURL?.path }
        }
        workspaceAPI.setObject(openFile, forKeyedSubscript: "open" as NSString)
        workspaceAPI.setObject(projectPath, forKeyedSubscript: "getProjectPath" as NSString)
        nucleus.setObject(workspaceAPI, forKeyedSubscript: "workspace" as NSString)

        // nucleus.notifications
        let notifications = JSValue(newObjectIn: ctx)!
        func notifier(_ kind: Notice.Kind) -> @convention(block) (String) -> Void {
            return { message in MainActor.assumeIsolated { ref.value?.notify(message, kind) } }
        }
        notifications.setObject(notifier(.info), forKeyedSubscript: "addInfo" as NSString)
        notifications.setObject(notifier(.success), forKeyedSubscript: "addSuccess" as NSString)
        notifications.setObject(notifier(.error), forKeyedSubscript: "addError" as NSString)
        nucleus.setObject(notifications, forKeyedSubscript: "notifications" as NSString)

        // nucleus.config (read-only)
        let config = JSValue(newObjectIn: ctx)!
        let getConfig: @convention(block) (String) -> Any? = { key in
            let settings: EditorSettings? = MainActor.assumeIsolated { ref.value?.settings }
            guard let settings,
                  let data = try? JSONEncoder().encode(settings),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return nil }
            return dict[key]
        }
        config.setObject(getConfig, forKeyedSubscript: "get" as NSString)
        nucleus.setObject(config, forKeyedSubscript: "config" as NSString)

        ctx.setObject(nucleus, forKeyedSubscript: "nucleus" as NSString)
    }
}

/// Lets the JavaScript bridge blocks hold the workspace weakly without a mutable
/// `weak var` capture (and without `weak let`, which needs Swift 6.2).
private final class WeakRef<T: AnyObject> {
    weak var value: T?
    init(_ value: T) { self.value = value }
}
