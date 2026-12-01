// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

public enum ShellQuote {
    /// Single-quotes a string for POSIX shells: it's'fine → 'it'\''s'\''fine'.
    public static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// The shell command that runs a file — used by Run File (⌘R) in the terminal.
public enum RunCommand {
    /// Returns a command that changes to the file's folder and runs it, or nil when
    /// Nucleus doesn't know how to run that kind of file.
    /// `fileExists` is injectable for tests.
    public static func command(for file: URL,
                               fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> String? {
        let dir = file.deletingLastPathComponent()
        let name = ShellQuote.quote(file.lastPathComponent)
        let stem = file.deletingPathExtension().lastPathComponent
        let binary = ShellQuote.quote("/tmp/nucleus-run-\(stem)")
        let cdToFile = "cd -- \(ShellQuote.quote(dir.path))"

        let run: String
        switch file.pathExtension.lowercased() {
        case "py":
            run = "python3 \(name)"
        case "rs":
            // Inside a Cargo project, run the project; otherwise compile the single file.
            if let cargoDir = enclosingDirectory(containing: "Cargo.toml", from: dir, fileExists: fileExists) {
                return "cd -- \(ShellQuote.quote(cargoDir.path)) && cargo run"
            }
            run = "rustc \(name) -o \(binary) && \(binary)"
        case "swift":
            if let packageDir = enclosingDirectory(containing: "Package.swift", from: dir, fileExists: fileExists),
               file.lastPathComponent != "Package.swift" {
                return "cd -- \(ShellQuote.quote(packageDir.path)) && swift run"
            }
            run = "swift \(name)"
        case "go":
            run = "go run \(name)"
        case "js", "mjs", "cjs":
            run = "node \(name)"
        case "rb":
            run = "ruby \(name)"
        case "sh", "bash":
            run = "bash \(name)"
        case "zsh":
            run = "zsh \(name)"
        case "c":
            run = "cc \(name) -o \(binary) && \(binary)"
        case "cpp", "cc", "cxx":
            run = "c++ -std=c++17 \(name) -o \(binary) && \(binary)"
        default:
            return nil
        }
        return "\(cdToFile) && \(run)"
    }

    /// Walks up from `start` to the root looking for `marker` (e.g. Cargo.toml).
    static func enclosingDirectory(containing marker: String, from start: URL,
                                   fileExists: (URL) -> Bool) -> URL? {
        var dir = start.standardizedFileURL
        // Bounded walk: at most 64 levels, stopping at the root ("/").
        for _ in 0..<64 {
            if fileExists(dir.appendingPathComponent(marker)) { return dir }
            guard dir.pathComponents.count > 1 else { return nil }
            dir = dir.deletingLastPathComponent().standardizedFileURL
        }
        return nil
    }
}
