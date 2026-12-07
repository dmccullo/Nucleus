// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import XCTest
@testable import NucleusCore

final class HighlighterTests: XCTestCase {
    func testSwiftKeywordsStringsAndComments() {
        let code = "let name = \"let\" // let\nfunc greet() {}"
        let tokens = Highlighter(grammar: BuiltInGrammars.swift).tokens(in: code)
        let ns = code as NSString
        let pairs = tokens.map { (ns.substring(with: $0.range), $0.scope) }

        XCTAssertTrue(pairs.contains { $0 == ("let", "keyword") })
        XCTAssertTrue(pairs.contains { $0 == ("\"let\"", "string") })
        XCTAssertTrue(pairs.contains { $0 == ("// let", "comment") })
        XCTAssertTrue(pairs.contains { $0 == ("greet", "function") })
        // The `let` inside the string and comment must not become keywords.
        XCTAssertEqual(pairs.filter { $0 == ("let", "keyword") }.count, 1)
    }

    func testBadPatternDoesNotCrash() {
        let grammar = Grammar(name: "Broken", fileExtensions: ["x"], lineComment: nil,
                              rules: [.init("keyword", "(unclosed"), .init("number", #"\d+"#)])
        let tokens = Highlighter(grammar: grammar).tokens(in: "abc 42")
        XCTAssertEqual(tokens, [Token(range: NSRange(location: 4, length: 2), scope: "number")])
    }

    func testAllBuiltInPatternsCompile() {
        for grammar in BuiltInGrammars.all {
            for rule in grammar.rules {
                XCTAssertNoThrow(try NSRegularExpression(pattern: rule.pattern),
                                 "\(grammar.name): \(rule.pattern)")
            }
        }
    }

    func testGrammarLookup() {
        let registry = GrammarRegistry()
        XCTAssertEqual(registry.grammar(forFileName: "main.swift")?.name, "Swift")
        XCTAssertEqual(registry.grammar(forFileName: "Gemfile")?.name, "Ruby")
        XCTAssertEqual(registry.grammar(forFileName: "README.MD")?.name, "Markdown")
        XCTAssertNil(registry.grammar(forFileName: "LICENSE"))
    }
}

final class GitParserTests: XCTestCase {
    func testStatusParsing() {
        let output = " M Sources/a.swift\0A  new.txt\0?? untracked.md\0R  renamed.swift\0old.swift\0"
        let files = GitParser.parseStatus(output)
        XCTAssertEqual(files.map(\.path), ["Sources/a.swift", "new.txt", "untracked.md", "renamed.swift"])
        XCTAssertTrue(files[0].isUnstaged && !files[0].isStaged)
        XCTAssertTrue(files[1].isStaged)
        XCTAssertTrue(files[2].isUntracked)
        XCTAssertEqual(files[2].badge, "U")
    }

    func testHunkParsing() {
        let diff = """
        --- a/a
        +++ b/b
        @@ -3,0 +4,2 @@
        +x
        +y
        @@ -10,2 +12,2 @@
        @@ -20 +21,0 @@
        """
        XCTAssertEqual(GitParser.parseLineChanges(diff), [
            LineChange(kind: .added, startLine: 4, lineCount: 2),
            LineChange(kind: .modified, startLine: 12, lineCount: 2),
            LineChange(kind: .deleted, startLine: 21, lineCount: 0)
        ])
    }
}

final class FuzzyMatchTests: XCTestCase {
    func testMatchedIndicesPrefersSubstring() {
        XCTAssertEqual(FuzzyMatch.matchedIndices("file", in: "File: New File"), [0, 1, 2, 3])
        XCTAssertEqual(FuzzyMatch.matchedIndices("ts", in: "test.sh"), [0, 2])
        XCTAssertEqual(FuzzyMatch.matchedIndices("sh", in: "test.sh"), [5, 6])
        XCTAssertNil(FuzzyMatch.matchedIndices("xyz", in: "test.sh"))
        XCTAssertEqual(FuzzyMatch.matchedIndices("", in: "test.sh"), [])
    }

    func testSubsequenceAndRanking() {
        XCTAssertNotNil(FuzzyMatch.score("tgsb", in: "Tree View: Toggle Sidebar"))
        XCTAssertNil(FuzzyMatch.score("xyz", in: "Toggle Sidebar"))
        let ranked = FuzzyMatch.filter(["Sources/Other/main.swift", "Workspace.swift", "README.md"],
                                       query: "ws", key: { $0 })
        XCTAssertEqual(ranked.first, "Workspace.swift")
    }

    func testHumanizedCommandTitles() {
        XCTAssertEqual(EditorCommand.humanize("editor:toggle-line-comments"), "Editor: Toggle Line Comments")
    }
}

final class TextEditingTests: XCTestCase {
    func testToggleCommentRoundTrip() {
        let text = "func a() {\n    one()\n    two()\n}\n"
        let range = NSRange(location: 11, length: 20) // inside lines 2–3
        let (commented, r1) = TextEditing.toggleLineComment(in: text, range: range, token: "//")
        XCTAssertEqual(commented, "    // one()\n    // two()\n")
        let applied = (text as NSString).replacingCharacters(in: r1, with: commented)
        let (uncommented, _) = TextEditing.toggleLineComment(in: applied, range: range, token: "//")
        XCTAssertEqual(uncommented, "    one()\n    two()\n")
    }

    func testDuplicateLastLine() {
        let (out, range) = TextEditing.duplicateLines(in: "a\nb", range: NSRange(location: 2, length: 0))
        XCTAssertEqual(range, NSRange(location: 2, length: 1))
        XCTAssertEqual(out, "b\nb")
    }

    func testLineStarts() {
        let starts = TextEditing.lineStarts(of: "ab\ncd\n")
        XCTAssertEqual(starts, [0, 3, 6])
        XCTAssertEqual(TextEditing.lineIndex(for: 4, lineStarts: starts), 1)
        XCTAssertEqual(TextEditing.lineIndex(for: 6, lineStarts: starts), 2)
        XCTAssertEqual(TextEditing.lineNumber(at: 4, in: "ab\ncd\n"), 2)
    }
}

final class EditorSettingsTests: XCTestCase {
    func testPartialConfigFallsBackToDefaults() throws {
        let json = #"{ "fontSize": 16, "theme": "One Light" }"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(EditorSettings.self, from: json)
        XCTAssertEqual(s.fontSize, 16)
        XCTAssertEqual(s.theme, "One Light")
        XCTAssertEqual(s.tabWidth, EditorSettings().tabWidth)
    }

    func testThemeScopeFallback() {
        XCTAssertEqual(Theme.oneDark.color(forScope: "keyword.control"), Theme.oneDark.syntax["keyword"])
        XCTAssertEqual(Theme.oneDark.color(forScope: "unknown"), Theme.oneDark.ui.foreground)
    }
}

final class MarkdownListTests: XCTestCase {
    func testBulletsContinue() {
        XCTAssertEqual(MarkdownLists.item(in: "- milk")?.continuation, "- ")
        XCTAssertEqual(MarkdownLists.item(in: "  * nested")?.continuation, "  * ")
        XCTAssertEqual(MarkdownLists.item(in: "+ plus")?.continuation, "+ ")
    }

    func testNumberedListsCountUp() {
        XCTAssertEqual(MarkdownLists.item(in: "1. first")?.continuation, "2. ")
        XCTAssertEqual(MarkdownLists.item(in: "9) ninth")?.continuation, "10) ")
    }

    func testTaskItemsStartUnchecked() {
        XCTAssertEqual(MarkdownLists.item(in: "- [x] done")?.continuation, "- [ ] ")
        XCTAssertEqual(MarkdownLists.item(in: "- [ ] todo")?.isTask, true)
    }

    func testEmptyItemsAreDetected() {
        XCTAssertEqual(MarkdownLists.item(in: "- ")?.isEmpty, true)
        XCTAssertEqual(MarkdownLists.item(in: "3. ")?.isEmpty, true)
        XCTAssertEqual(MarkdownLists.item(in: "- [ ] ")?.isEmpty, true)
        XCTAssertEqual(MarkdownLists.item(in: "- text")?.isEmpty, false)
    }

    func testNonListsAreIgnored() {
        XCTAssertNil(MarkdownLists.item(in: "plain text"))
        XCTAssertNil(MarkdownLists.item(in: "---"))
        XCTAssertNil(MarkdownLists.item(in: "2025."))
        XCTAssertNil(MarkdownLists.item(in: "-not a list"))
        XCTAssertNil(MarkdownLists.item(in: "-"))
    }
}

final class TextSearchTests: XCTestCase {
    func testLiteralFindAndReplaceAll() {
        let csv = "a,,b,,c\nd,,e"
        XCTAssertEqual(TextSearch.matches(of: ",,", in: csv, options: FindOptions())?.count, 3)
        let (out, n) = TextSearch.replaceAll(in: csv, query: ",,", replacement: ",", options: FindOptions())
        XCTAssertEqual(n, 3)
        XCTAssertEqual(out, "a,b,c\nd,e")
    }

    func testLiteralQueryIsNotARegex() {
        XCTAssertEqual(TextSearch.matches(of: ".", in: "a.b", options: FindOptions()),
                       [NSRange(location: 1, length: 1)])
        let (out, _) = TextSearch.replaceAll(in: "x", query: "x", replacement: "$1", options: FindOptions())
        XCTAssertEqual(out, "$1")
    }

    func testCaseAndWholeWord() {
        XCTAssertEqual(TextSearch.matches(of: "Cat", in: "cat CAT cats", options: FindOptions())?.count, 3)
        XCTAssertEqual(TextSearch.matches(of: "Cat", in: "cat CAT cats",
                                          options: FindOptions(caseSensitive: true))?.count, 0)
        XCTAssertEqual(TextSearch.matches(of: "cat", in: "cat CAT cats",
                                          options: FindOptions(wholeWord: true))?.count, 2)
    }

    func testRegexWithCaptureGroups() {
        let opts = FindOptions(useRegex: true)
        let (out, n) = TextSearch.replaceAll(in: "Evik, Leena", query: #"(\w+), (\w+)"#,
                                             replacement: "$2 $1", options: opts)
        XCTAssertEqual(n, 1)
        XCTAssertEqual(out, "Leena Evik")
        XCTAssertEqual(TextSearch.replacement(forMatchAt: NSRange(location: 0, length: 11), in: "Evik, Leena",
                                              query: #"(\w+), (\w+)"#, replacement: "$2 $1", options: opts),
                       "Leena Evik")
    }

    func testInvalidRegexReturnsNil() {
        XCTAssertNil(TextSearch.matches(of: "(oops", in: "text", options: FindOptions(useRegex: true)))
        XCTAssertEqual(TextSearch.matches(of: "", in: "text", options: FindOptions()), [])
    }
}

final class ThemeTests: XCTestCase {
    func testBuiltInThemesAreComplete() {
        XCTAssertEqual(Set(Theme.builtIn.map(\.name)).count, Theme.builtIn.count, "theme names must be unique")
        for theme in Theme.builtIn {
            for hex in theme.allColors {
                XCTAssertTrue(Theme.isValidHex(hex), "\(theme.name): \(hex)")
            }
            for scope in Theme.scopes {
                XCTAssertNotNil(theme.syntax[scope], "\(theme.name) is missing \(scope)")
            }
        }
    }

    func testThemeRoundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(Theme.desertNight)
        XCTAssertEqual(try JSONDecoder().decode(Theme.self, from: data), Theme.desertNight)
    }

    func testFileSlug() {
        XCTAssertEqual(Theme.desertMotel.fileSlug, "desert-motel")
        var t = Theme.oneDark
        t.name = "My  Theme! 2"
        XCTAssertEqual(t.fileSlug, "my-theme-2")
    }

    func testHexValidation() {
        XCTAssertTrue(Theme.isValidHex("#A1B2C3"))
        XCTAssertTrue(Theme.isValidHex("#A1B2C3FF"))
        XCTAssertFalse(Theme.isValidHex("#GGG000"))
        XCTAssertFalse(Theme.isValidHex("#123"))
    }
}

final class RunCommandTests: XCTestCase {
    func testPython() {
        let cmd = RunCommand.command(for: URL(fileURLWithPath: "/work/demo/hello world.py"), fileExists: { _ in false })
        XCTAssertEqual(cmd, "cd -- '/work/demo' && python3 'hello world.py'")
    }

    func testRustInsideCargoProjectUsesCargoRun() {
        let cmd = RunCommand.command(for: URL(fileURLWithPath: "/work/app/src/main.rs"),
                                     fileExists: { $0.path == "/work/app/Cargo.toml" })
        XCTAssertEqual(cmd, "cd -- '/work/app' && cargo run")
    }

    func testStandaloneRustCompilesThenRuns() {
        let cmd = RunCommand.command(for: URL(fileURLWithPath: "/work/scratch/sum.rs"), fileExists: { _ in false })
        XCTAssertEqual(cmd, "cd -- '/work/scratch' && rustc 'sum.rs' -o '/tmp/nucleus-run-sum' && '/tmp/nucleus-run-sum'")
    }

    func testUnknownTypeReturnsNil() {
        XCTAssertNil(RunCommand.command(for: URL(fileURLWithPath: "/work/notes.md"), fileExists: { _ in false }))
    }

    func testQuotingApostrophes() {
        XCTAssertEqual(ShellQuote.quote("it's"), "'it'\\''s'")
    }
}
