// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation
import NucleusCore

/// An open buffer. Its text lives in the `EditorController`'s text view while open;
/// `text` here is the last synced copy (used for saving and for packages).
@MainActor
final class EditorDocument: ObservableObject, Identifiable {
    let id = UUID()
    @Published var url: URL?
    @Published var isDirty = false
    @Published var lineChanges: [LineChange] = []
    @Published var grammar: Grammar?
    /// The name given to an unsaved tab (renamed from its tab); used when it's first saved.
    @Published var untitledName: String?
    var text: String

    /// Created lazily the first time the tab is shown; kept alive so undo history,
    /// selection and scroll position survive switching tabs.
    var controller: EditorController?

    init(url: URL?, text: String) {
        self.url = url
        self.text = text
        self.grammar = url.flatMap { GrammarRegistry.shared.grammar(forFileName: $0.lastPathComponent) }
    }

    var displayName: String { url?.lastPathComponent ?? untitledName ?? "untitled" }
    var languageName: String { grammar?.name ?? "Plain Text" }

    static func open(_ url: URL) throws -> EditorDocument {
        let data = try Data(contentsOf: url)
        // Prefer UTF-8; fall back to Latin-1 so odd files still open instead of failing.
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? String(decoding: data, as: UTF8.self)
        return EditorDocument(url: url, text: text)
    }

    func save(to url: URL? = nil) throws {
        if let controller { text = controller.currentText }
        guard let target = url ?? self.url else { return }
        try text.write(to: target, atomically: true, encoding: .utf8)
        if self.url != target {
            self.url = target
            grammar = GrammarRegistry.shared.grammar(forFileName: target.lastPathComponent)
            controller?.setGrammar(grammar)
        }
        isDirty = false
    }
}
