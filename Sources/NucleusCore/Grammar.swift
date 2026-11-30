// Copyright (C) 2026 The Nucleus Contributors. GPL-3.0-or-later.

import Foundation

/// A language definition. Rules are tried in order; once a range is claimed by an
/// earlier rule (e.g. a comment or string) later rules can't recolour inside it.
///
/// Grammars are plain JSON-compatible data so packages can add languages without
/// writing Swift. (Roadmap: swap the regex engine for tree-sitter, keeping this API.)
public struct Grammar: Codable, Equatable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var fileExtensions: [String]
    /// Exact file names, e.g. "Makefile", "Dockerfile".
    public var fileNames: [String]
    public var lineComment: String?
    public var rules: [Rule]

    public struct Rule: Codable, Equatable, Sendable {
        public var scope: String
        public var pattern: String
        /// Capture group to colour (0 = whole match).
        public var group: Int

        public init(_ scope: String, _ pattern: String, group: Int = 0) {
            self.scope = scope
            self.pattern = pattern
            self.group = group
        }

        enum CodingKeys: String, CodingKey { case scope, pattern, group }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            scope = try c.decode(String.self, forKey: .scope)
            pattern = try c.decode(String.self, forKey: .pattern)
            group = try c.decodeIfPresent(Int.self, forKey: .group) ?? 0
        }
    }

    public init(name: String, fileExtensions: [String], fileNames: [String] = [],
                lineComment: String?, rules: [Rule]) {
        self.name = name
        self.fileExtensions = fileExtensions
        self.fileNames = fileNames
        self.lineComment = lineComment
        self.rules = rules
    }

    enum CodingKeys: String, CodingKey { case name, fileExtensions, fileNames, lineComment, rules }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        fileExtensions = try c.decodeIfPresent([String].self, forKey: .fileExtensions) ?? []
        fileNames = try c.decodeIfPresent([String].self, forKey: .fileNames) ?? []
        lineComment = try c.decodeIfPresent(String.self, forKey: .lineComment)
        rules = try c.decode([Rule].self, forKey: .rules)
    }
}

/// Keeps every known grammar and picks one for a file.
public final class GrammarRegistry: @unchecked Sendable {
    public static let shared = GrammarRegistry()
    private let lock = NSLock()
    private var grammars: [Grammar] = BuiltInGrammars.all

    public init() {}

    public var all: [Grammar] {
        lock.lock(); defer { lock.unlock() }
        return grammars
    }

    /// Adds or replaces (by name) a grammar — used by packages.
    public func register(_ grammar: Grammar) {
        lock.lock(); defer { lock.unlock() }
        grammars.removeAll { $0.name == grammar.name }
        grammars.append(grammar)
    }

    public func grammar(forFileName fileName: String) -> Grammar? {
        let lower = fileName.lowercased()
        let ext = (lower as NSString).pathExtension
        lock.lock(); defer { lock.unlock() }
        return grammars.first { $0.fileNames.contains(fileName) }
            ?? grammars.first { !ext.isEmpty && $0.fileExtensions.contains(ext) }
    }

    public func grammar(named name: String) -> Grammar? {
        lock.lock(); defer { lock.unlock() }
        return grammars.first { $0.name == name }
    }
}

// MARK: - Shared rule fragments

enum Patterns {
    static let doubleQuoted = #""(?:[^"\\\n]|\\.)*""#
    static let singleQuoted = #"'(?:[^'\\\n]|\\.)*'"#
    static let backtick = #"`(?:[^`\\]|\\.)*`"#
    static let blockComment = #"/\*[\s\S]*?\*/"#
    static let slashComment = #"//[^\n]*"#
    static let hashComment = #"#[^\n]*"#
    static let number = #"\b(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?)\b"#
    static let functionCall = #"\b([a-zA-Z_]\w*)\s*(?=\()"#
    static let capitalizedType = #"\b[A-Z][A-Za-z0-9_]*\b"#
    static let operators = #"[+\-*/%=<>!&|^~?:]+"#

    static func words(_ list: String) -> String {
        let alternatives = list.split(separator: " ").joined(separator: "|")
        return #"\b(?:"# + alternatives + #")\b"#
    }
}

public enum BuiltInGrammars {
    public static let all: [Grammar] = [
        swift, javascript, typescript, python, json, markdown, html, css,
        rust, go, c, shell, yaml, ruby
    ]

    public static let swift = Grammar(
        name: "Swift", fileExtensions: ["swift"], lineComment: "//",
        rules: [
            .init("comment", Patterns.blockComment),
            .init("comment", Patterns.slashComment),
            .init("string", #""""[\s\S]*?""""#),
            .init("string", Patterns.doubleQuoted),
            .init("attribute", #"@\w+"#),
            .init("keyword", Patterns.words("actor any as associatedtype async await break case catch class continue default defer deinit do else enum extension fallthrough fileprivate final for func guard if import in indirect init inout internal is lazy let mutating nil nonisolated open operator override private protocol public repeat rethrows return self Self some static struct subscript super switch throw throws try typealias var weak where while")),
            .init("constant", Patterns.words("true false")),
            .init("number", Patterns.number),
            .init("function", Patterns.functionCall, group: 1),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )

    static let jsKeywords = "async await break case catch class const continue debugger default delete do else export extends finally for from function if import in instanceof let new of return static super switch this throw try typeof var void while with yield"

    public static let javascript = Grammar(
        name: "JavaScript", fileExtensions: ["js", "mjs", "cjs", "jsx"], lineComment: "//",
        rules: [
            .init("comment", Patterns.blockComment),
            .init("comment", Patterns.slashComment),
            .init("string", Patterns.backtick),
            .init("string", Patterns.doubleQuoted),
            .init("string", Patterns.singleQuoted),
            .init("keyword", Patterns.words(jsKeywords)),
            .init("constant", Patterns.words("true false null undefined NaN Infinity")),
            .init("number", Patterns.number),
            .init("function", Patterns.functionCall, group: 1),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )

    public static let typescript = Grammar(
        name: "TypeScript", fileExtensions: ["ts", "tsx", "mts", "cts"], lineComment: "//",
        rules: [
            .init("comment", Patterns.blockComment),
            .init("comment", Patterns.slashComment),
            .init("string", Patterns.backtick),
            .init("string", Patterns.doubleQuoted),
            .init("string", Patterns.singleQuoted),
            .init("attribute", #"@\w+"#),
            .init("keyword", Patterns.words(jsKeywords + " abstract as declare enum implements interface keyof namespace private protected public readonly satisfies type")),
            .init("type", Patterns.words("any boolean never number object string symbol unknown void bigint")),
            .init("constant", Patterns.words("true false null undefined")),
            .init("number", Patterns.number),
            .init("function", Patterns.functionCall, group: 1),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )

    public static let python = Grammar(
        name: "Python", fileExtensions: ["py", "pyw", "pyi"], lineComment: "#",
        rules: [
            .init("string", #"(?:[rRbBuUfF]{0,2})"""[\s\S]*?""""#),
            .init("string", #"(?:[rRbBuUfF]{0,2})'''[\s\S]*?'''"#),
            .init("comment", Patterns.hashComment),
            .init("string", #"(?:[rRbBuUfF]{0,2})"# + Patterns.doubleQuoted),
            .init("string", #"(?:[rRbBuUfF]{0,2})"# + Patterns.singleQuoted),
            .init("attribute", #"@[\w.]+"#),
            .init("keyword", Patterns.words("and as assert async await break class continue def del elif else except finally for from global if import in is lambda match case nonlocal not or pass raise return try while with yield")),
            .init("constant", Patterns.words("True False None self cls")),
            .init("number", Patterns.number),
            .init("function", Patterns.functionCall, group: 1),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )

    public static let json = Grammar(
        name: "JSON", fileExtensions: ["json", "jsonc", "geojson"], lineComment: "//",
        rules: [
            .init("comment", Patterns.slashComment),
            .init("attribute", #"("(?:[^"\\\n]|\\.)*")\s*:"#, group: 1),
            .init("string", Patterns.doubleQuoted),
            .init("constant", Patterns.words("true false null")),
            .init("number", #"-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b"#)
        ]
    )

    public static let markdown = Grammar(
        name: "Markdown", fileExtensions: ["md", "markdown", "mdown"], lineComment: nil,
        rules: [
            .init("string", #"```[\s\S]*?```"#),
            .init("string", #"`[^`\n]+`"#),
            .init("keyword", #"(?m)^#{1,6} [^\n]*"#),
            .init("type", #"\*\*[^*\n]+\*\*|__[^_\n]+__"#),
            .init("variable", #"(?<![*\w])\*[^*\n]+\*(?!\*)|(?<![_\w])_[^_\n]+_(?!_)"#),
            .init("function", #"\[[^\]\n]*\]\([^)\n]*\)"#),
            .init("operator", #"(?m)^\s*(?:[-*+]|\d+\.) "#),
            .init("comment", #"(?m)^>[^\n]*"#)
        ]
    )

    public static let html = Grammar(
        name: "HTML", fileExtensions: ["html", "htm", "xhtml", "xml", "svg", "plist"], lineComment: nil,
        rules: [
            .init("comment", #"<!--[\s\S]*?-->"#),
            .init("string", Patterns.doubleQuoted),
            .init("string", Patterns.singleQuoted),
            .init("tag", #"</?([a-zA-Z][\w:-]*)"#, group: 1),
            .init("attribute", #"\b([a-zA-Z_:][\w:.-]*)(?==)"#, group: 1),
            .init("constant", #"&[a-zA-Z0-9#]+;"#),
            .init("punctuation", #"</?|/?>"#)
        ]
    )

    public static let css = Grammar(
        name: "CSS", fileExtensions: ["css", "scss", "less"], lineComment: nil,
        rules: [
            .init("comment", Patterns.blockComment),
            .init("string", Patterns.doubleQuoted),
            .init("string", Patterns.singleQuoted),
            .init("keyword", #"@[\w-]+"#),
            .init("attribute", #"([a-zA-Z-]+)\s*(?=:[^;{}]*;)"#, group: 1),
            .init("number", #"-?\b\d+(?:\.\d+)?(?:px|em|rem|%|vh|vw|s|ms|deg|fr)?\b"#),
            .init("constant", #"#[0-9a-fA-F]{3,8}\b"#),
            .init("tag", #"[.#][a-zA-Z_-][\w-]*"#),
            .init("function", Patterns.functionCall, group: 1)
        ]
    )

    public static let rust = Grammar(
        name: "Rust", fileExtensions: ["rs"], lineComment: "//",
        rules: [
            .init("comment", Patterns.blockComment),
            .init("comment", Patterns.slashComment),
            .init("string", Patterns.doubleQuoted),
            .init("attribute", #"#!?\[[^\]\n]*\]"#),
            .init("keyword", Patterns.words("as async await break const continue crate dyn else enum extern fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait type unsafe use where while")),
            .init("constant", Patterns.words("true false None Some Ok Err")),
            .init("function", #"\b([a-z_]\w*!)"#, group: 1),
            .init("number", Patterns.number),
            .init("function", Patterns.functionCall, group: 1),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )

    public static let go = Grammar(
        name: "Go", fileExtensions: ["go"], lineComment: "//",
        rules: [
            .init("comment", Patterns.blockComment),
            .init("comment", Patterns.slashComment),
            .init("string", Patterns.backtick),
            .init("string", Patterns.doubleQuoted),
            .init("keyword", Patterns.words("break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var")),
            .init("type", Patterns.words("bool byte complex64 complex128 error float32 float64 int int8 int16 int32 int64 rune string uint uint8 uint16 uint32 uint64 uintptr any")),
            .init("constant", Patterns.words("true false nil iota")),
            .init("number", Patterns.number),
            .init("function", Patterns.functionCall, group: 1),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )

    public static let c = Grammar(
        name: "C / C++ / Objective-C", fileExtensions: ["c", "h", "cc", "cpp", "cxx", "hpp", "hh", "m", "mm"], lineComment: "//",
        rules: [
            .init("comment", Patterns.blockComment),
            .init("comment", Patterns.slashComment),
            .init("string", #"@?"# + Patterns.doubleQuoted),
            .init("string", Patterns.singleQuoted),
            .init("attribute", #"(?m)^\s*#\s*\w+"#),
            .init("keyword", #"@(?:interface|implementation|end|property|protocol|selector|synthesize|class)\b"#),
            .init("keyword", Patterns.words("auto break case catch class const constexpr continue default delete do else enum explicit extern for friend goto if inline namespace new noexcept operator private protected public register return sizeof static struct switch template this throw try typedef typename union using virtual volatile while self nil")),
            .init("type", Patterns.words("bool char double float int long short signed unsigned void size_t id")),
            .init("constant", Patterns.words("true false NULL nullptr YES NO")),
            .init("number", Patterns.number),
            .init("function", Patterns.functionCall, group: 1),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )

    public static let shell = Grammar(
        name: "Shell", fileExtensions: ["sh", "bash", "zsh", "fish", "command"],
        fileNames: [".zshrc", ".bashrc", ".bash_profile", ".zprofile", ".profile"], lineComment: "#",
        rules: [
            .init("comment", #"(?m)(?:^|(?<=\s))#[^\n]*"#),
            .init("string", Patterns.doubleQuoted),
            .init("string", #"'[^']*'"#),
            .init("variable", #"\$\{[^}\n]*\}|\$\w+|\$[@*#?$!0-9]"#),
            .init("keyword", Patterns.words("if then else elif fi for while until do done case esac in function return export local readonly source alias unset shift exit")),
            .init("function", #"(?m)^\s*([\w-]+)\s*\(\)"#, group: 1),
            .init("number", #"\b\d+\b"#),
            .init("operator", #"&&|\|\||[|&;<>]"#)
        ]
    )

    public static let yaml = Grammar(
        name: "YAML", fileExtensions: ["yml", "yaml"], lineComment: "#",
        rules: [
            .init("comment", #"(?m)(?:^|(?<=\s))#[^\n]*"#),
            .init("string", Patterns.doubleQuoted),
            .init("string", Patterns.singleQuoted),
            .init("attribute", #"(?m)^\s*-?\s*([\w.-]+)\s*:"#, group: 1),
            .init("constant", Patterns.words("true false null yes no on off")),
            .init("number", #"\b\d+(?:\.\d+)?\b"#),
            .init("keyword", #"(?m)^---$|&\w+|\*\w+"#)
        ]
    )

    public static let ruby = Grammar(
        name: "Ruby", fileExtensions: ["rb", "rake", "gemspec"], fileNames: ["Gemfile", "Rakefile", "Podfile", "Fastfile"],
        lineComment: "#",
        rules: [
            .init("comment", #"(?m)^=begin[\s\S]*?^=end"#),
            .init("comment", Patterns.hashComment),
            .init("string", Patterns.doubleQuoted),
            .init("string", Patterns.singleQuoted),
            .init("constant", #":[a-zA-Z_]\w*[?!]?"#),
            .init("variable", #"@{1,2}\w+|\$\w+"#),
            .init("keyword", Patterns.words("alias and begin break case class def defined do else elsif end ensure for if in module next not or redo rescue retry return self super then undef unless until when while yield require require_relative attr_accessor attr_reader attr_writer private protected public")),
            .init("constant", Patterns.words("true false nil")),
            .init("number", Patterns.number),
            .init("type", Patterns.capitalizedType),
            .init("operator", Patterns.operators)
        ]
    )
}
