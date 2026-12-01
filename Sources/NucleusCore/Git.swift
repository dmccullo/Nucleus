// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

// MARK: - Models (platform-neutral)

public struct GitFileStatus: Equatable, Hashable, Identifiable, Sendable {
    public var id: String { path }
    /// Path relative to the repository root.
    public var path: String
    /// Index (staged) status letter from `git status --porcelain`, e.g. "M", "A", " ".
    public var indexStatus: Character
    /// Work-tree (unstaged) status letter, e.g. "M", "D", "?".
    public var workTreeStatus: Character

    public var isStaged: Bool { indexStatus != " " && indexStatus != "?" }
    public var isUnstaged: Bool { workTreeStatus != " " }
    public var isUntracked: Bool { indexStatus == "?" }

    /// A single-letter badge for the UI.
    public var badge: String {
        if isUntracked { return "U" }
        let c = workTreeStatus != " " ? workTreeStatus : indexStatus
        return String(c)
    }
}

public enum LineChangeKind: String, Equatable, Sendable {
    case added, modified, deleted
}

/// A change in the gutter. Lines are 1-based. For `.deleted`, `startLine` is the line
/// *after which* content was removed (0 means "before line 1"), and `lineCount` is 0.
public struct LineChange: Equatable, Sendable {
    public var kind: LineChangeKind
    public var startLine: Int
    public var lineCount: Int

    public init(kind: LineChangeKind, startLine: Int, lineCount: Int) {
        self.kind = kind
        self.startLine = startLine
        self.lineCount = lineCount
    }

    public func contains(line: Int) -> Bool {
        kind == .deleted ? false : (line >= startLine && line < startLine + lineCount)
    }
}

public enum GitParser {
    /// Parses `git status --porcelain=v1 -z`.
    public static func parseStatus(_ output: String) -> [GitFileStatus] {
        var result: [GitFileStatus] = []
        let entries = output.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)
        var i = 0
        while i < entries.count {
            let entry = entries[i]
            i += 1
            guard entry.count > 3 else { continue }
            let chars = Array(entry)
            let x = chars[0], y = chars[1]
            let path = String(chars[3...])
            // Renames/copies are followed by an extra entry holding the original path.
            if x == "R" || x == "C" { i += 1 }
            result.append(GitFileStatus(path: path, indexStatus: x, workTreeStatus: y))
        }
        return result
    }

    /// Parses unified-diff hunk headers from `git diff -U0` into gutter changes.
    public static func parseLineChanges(_ diff: String) -> [LineChange] {
        guard let regex = try? NSRegularExpression(
            pattern: #"(?m)^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@"#) else { return [] }
        let ns = diff as NSString
        var changes: [LineChange] = []
        regex.enumerateMatches(in: diff, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            guard let m else { return }
            func int(_ i: Int, default d: Int) -> Int {
                let r = m.range(at: i)
                return r.location == NSNotFound ? d : Int(ns.substring(with: r)) ?? d
            }
            let oldCount = int(2, default: 1)
            let newStart = int(3, default: 0)
            let newCount = int(4, default: 1)
            if oldCount == 0 {
                changes.append(LineChange(kind: .added, startLine: newStart, lineCount: newCount))
            } else if newCount == 0 {
                changes.append(LineChange(kind: .deleted, startLine: newStart, lineCount: 0))
            } else {
                changes.append(LineChange(kind: .modified, startLine: newStart, lineCount: newCount))
            }
        }
        return changes
    }
}

// MARK: - Running git (macOS only; iOS has no `Process`)

#if os(macOS)

public struct GitError: Error, LocalizedError, Sendable {
    public var message: String
    public var errorDescription: String? { message }
}

public struct GitRepository: Sendable {
    public let root: URL

    public init(root: URL) { self.root = root }

    /// Finds the repository that contains `url`, if any.
    public static func find(containing url: URL) -> GitRepository? {
        let r = GitRunner.run(["rev-parse", "--show-toplevel"], in: url)
        guard r.status == 0 else { return nil }
        let path = r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : GitRepository(root: URL(fileURLWithPath: path, isDirectory: true))
    }

    public func currentBranch() -> String? {
        let r = run(["rev-parse", "--abbrev-ref", "HEAD"])
        let b = r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return r.status == 0 && !b.isEmpty ? b : nil
    }

    public func status() -> [GitFileStatus] {
        let r = run(["status", "--porcelain=v1", "-z", "--untracked-files=all"])
        return r.status == 0 ? GitParser.parseStatus(r.stdout) : []
    }

    public func relativePath(of file: URL) -> String? {
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
        let filePath = file.standardizedFileURL.resolvingSymlinksInPath().path
        guard filePath.hasPrefix(rootPath + "/") else { return nil }
        return String(filePath.dropFirst(rootPath.count + 1))
    }

    /// Diffs the given (possibly unsaved) buffer text against the file at HEAD, so the
    /// gutter updates while you type — the way Atom's did.
    public func lineChanges(for file: URL, bufferText: String) -> [LineChange] {
        guard let rel = relativePath(of: file) else { return [] }
        let head = run(["show", "HEAD:\(rel)"])
        let lineCount = bufferText.isEmpty ? 0 : bufferText.split(separator: "\n", omittingEmptySubsequences: false).count
        guard head.status == 0 else {
            // Not in HEAD (new or untracked file): everything is added.
            return lineCount > 0 ? [LineChange(kind: .added, startLine: 1, lineCount: lineCount)] : []
        }
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("nucleus-diff-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        do {
            try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
            let a = tmp.appendingPathComponent("a"), b = tmp.appendingPathComponent("b")
            try head.stdout.write(to: a, atomically: true, encoding: .utf8)
            try bufferText.write(to: b, atomically: true, encoding: .utf8)
            // --no-index exits 1 when files differ; that's expected.
            let diff = GitRunner.run(["diff", "--no-index", "--no-color", "-U0", a.path, b.path], in: tmp)
            return GitParser.parseLineChanges(diff.stdout)
        } catch {
            return []
        }
    }

    /// Whether the branch has an upstream, and how many local commits it lacks.
    public func upstreamStatus() -> (hasUpstream: Bool, ahead: Int) {
        let r = run(["rev-list", "--count", "@{upstream}..HEAD"])
        guard r.status == 0 else { return (false, 0) }
        return (true, Int(r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0)
    }

    /// Pushes the current branch, creating the upstream on `origin` the first time.
    public func push() throws {
        if upstreamStatus().hasUpstream {
            try check(run(["push"]))
        } else {
            try check(run(["push", "-u", "origin", "HEAD"]))
        }
    }

    public func stage(_ path: String) throws { try check(run(["add", "--", path])) }
    public func unstage(_ path: String) throws { try check(run(["restore", "--staged", "--", path])) }
    public func stageAll() throws { try check(run(["add", "-A"])) }

    public func commit(message: String) throws {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GitError(message: "Commit message is empty.") }
        try check(run(["commit", "-m", trimmed]))
    }

    @discardableResult
    private func run(_ args: [String]) -> GitRunner.Result { GitRunner.run(args, in: root) }

    private func check(_ r: GitRunner.Result) throws {
        if r.status != 0 {
            let msg = r.stderr.isEmpty ? r.stdout : r.stderr
            throw GitError(message: msg.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

public enum GitRunner {
    public struct Result: Sendable {
        public var status: Int32
        public var stdout: String
        public var stderr: String
    }

    /// Runs `git` synchronously. Call from a background task, never the main thread.
    public static func run(_ args: [String], in directory: URL) -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git"] + args
        process.currentDirectoryURL = directory
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["LC_ALL"] = "C"
        process.environment = env

        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err

        do { try process.run() } catch {
            return Result(status: -1, stdout: "", stderr: "Could not run git: \(error.localizedDescription)")
        }

        // Drain both pipes concurrently so a chatty stderr can't deadlock us.
        final class Box: @unchecked Sendable { var data = Data() }
        let outBox = Box()
        let outHandle = out.fileHandleForReading
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            outBox.data = outHandle.readDataToEndOfFile()
            group.leave()
        }
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        let outData = outBox.data
        process.waitUntilExit()

        return Result(
            status: process.terminationStatus,
            stdout: String(decoding: outData, as: UTF8.self),
            stderr: String(decoding: errData, as: UTF8.self)
        )
    }
}

#endif
