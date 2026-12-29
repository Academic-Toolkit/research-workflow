import Foundation

/// A problem the user has to fix, said in one sentence that names the file and the line when there is one.
public struct ManuscriptError: Error, CustomStringConvertible, Equatable {
    public let description: String
    public init(_ description: String) { self.description = description }
}

/// `manuscript.json`: what is not prose.
public struct Config: Codable, Equatable, Sendable {
    public struct Format: Codable, Equatable, Sendable {
        /// The LaTeX file that holds the layout, relative to the manuscript folder.
        public var layout: String
        /// The section files in reading order, relative to the manuscript folder.
        public var sections: [String]
    }
    public var title: String
    /// APA: at most 50 characters, printed in capitals at the top of every page.
    public var runningHead: String
    public var name: String
    /// Words of reference titles that keep their capitals when the title is turned into sentence case.
    public var protectedWords: [String]
    /// `apa` is always there; one more entry for each journal format.
    public var formats: [String: Format]
}

/// A table the analysis wrote as JSON.
public struct TableSpec: Codable, Equatable, Sendable {
    public var title: String
    /// One heading for each column; `|` breaks a heading into lines.
    public var header: [String]
    /// A first cell that starts with `> ` is indented.
    public var rows: [[String]]
    public var note: String?
    public var supplement: Bool?
}

/// A figure: a PNG the analysis drew, with its title and note.
public struct FigureSpec: Codable, Equatable, Sendable {
    public var title: String
    /// The PNG, relative to the JSON file.
    public var file: String
    /// What the figure shows, for readers who cannot see it.
    public var alt: String
    public var note: String?
    public var supplement: Bool?
}

public enum OpenKind: String, Sendable, CaseIterable {
    /// Left for a named person to write.
    case blank
    /// Something the writer still has to do.
    case todo
    /// A point the section will make; no text yet.
    case outline
}

public struct Citation: Equatable, Sendable {
    public enum Form: Sendable { case parenthetical, narrative, bare }
    public struct Item: Equatable, Sendable {
        public var key: String
        public var locator: String?
        public init(key: String, locator: String? = nil) { self.key = key; self.locator = locator }
    }
    public var form: Form
    public var items: [Item]
    public init(_ form: Form, _ items: [Item]) { self.form = form; self.items = items }
}

public enum Inline: Equatable, Sendable {
    case text(String, italic: Bool)
    case cite(Citation)
    /// `[cite: …]`: a source that has not been read yet.
    case missing(String)
}

public struct Table: Equatable, Sendable {
    public var label: String
    public var title: [Inline]
    public var header: [[[Inline]]]
    public var rows: [[Cell]]
    public var note: [Inline]?
    public var supplement: Bool
    public struct Cell: Equatable, Sendable { public var text: [Inline]; public var indented: Bool }
}

public struct Figure: Equatable, Sendable {
    public var label: String
    public var title: [Inline]
    public var image: URL
    public var alt: String
    public var note: [Inline]?
    public var supplement: Bool
}

public enum Block: Equatable, Sendable {
    case title([Inline])
    case heading(Int, [Inline])
    case paragraph([Inline])
    case center([Inline])
    /// A paragraph without the first-line indent: APA sets the abstract this way.
    case noIndent([Inline])
    case open(OpenKind, [Inline])
    case table(Table)
    case figure(Figure)
    case references
    case newPage
    case emptyLines(Int)

    /// Every run of text in the block, for the checks that read the whole manuscript.
    public var inlines: [[Inline]] {
        switch self {
        case .title(let t), .heading(_, let t), .paragraph(let t), .noIndent(let t), .center(let t), .open(_, let t): return [t]
        case .table(let t): return [t.title] + t.header.flatMap { $0 } + t.rows.flatMap { $0.map(\.text) } + (t.note.map { [$0] } ?? [])
        case .figure(let f): return [f.title] + (f.note.map { [$0] } ?? [])
        case .references, .newPage, .emptyLines: return []
        }
    }
}

public struct OpenItem: Equatable, Sendable { public var kind: OpenKind; public var who: String; public var text: String; public var place: String }
public struct TypedNumber: Equatable, Sendable { public var text: String; public var place: String }

/// The whole manuscript, read once and rendered twice.
public struct Manuscript: Sendable {
    public var config: Config
    public var blocks: [Block]
    public var openItems: [OpenItem]
    /// Numbers written by hand in the prose, for the writer to trace.
    public var typedNumbers: [TypedNumber]
    /// Every file the manuscript was read from, relative to its folder.
    public var files: [String] = []

    public var citedKeys: [String] {
        var seen: [String] = []
        for case .cite(let c) in blocks.flatMap({ $0.inlines.flatMap { $0 } }) { for i in c.items where !seen.contains(i.key) { seen.append(i.key) } }
        return seen
    }
    public var missingSources: [String] {
        blocks.flatMap { $0.inlines.flatMap { $0 } }.compactMap { if case .missing(let s) = $0 { return s } else { return nil } }
    }
}
