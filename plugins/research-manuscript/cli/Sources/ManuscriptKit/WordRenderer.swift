import Foundation

/// What the Word file must contain, written at build time: the checks and `compare` read it.
public struct Snapshot: Codable, Equatable, Sendable {
    public struct Paragraph: Codable, Equatable, Sendable { public var id: String; public var style: String; public var text: String; public var italic: [String] }
    public var paragraphs: [Paragraph] = []
    public var cells: [String] = []
    /// The words in italics of every cell. Missing in a snapshot of an older version.
    public var cellItalic: [[String]]?
    /// A digest of every picture in order, and the text of the page header. Missing in a snapshot of an older version.
    public var pictures: [String]?
    public var header: String?
}

/// The Word file is a macdoc script plus the parts macdoc cannot write yet (`DocxPatcher`).
public struct WordRenderer {
    struct Run: Equatable { var text: String; var italic: Bool }
    public struct Picture: Sendable { public var paragraph: String; public var image: URL; public var alt: String; public var name: String }

    let references: [String: RenderedReference]
    let ordered: [RenderedReference]
    public private(set) var script: [String] = []
    public private(set) var snapshot = Snapshot()
    public private(set) var pictures: [Picture] = []
    public private(set) var pageBreaks: Set<String> = []
    private var operations = 0

    static let styles: [OpenKind: String] = [.blank: "Blank", .todo: "Todo", .outline: "Outline"]

    public init(references: [RenderedReference], runningHead: String = "") {
        self.references = Dictionary(uniqueKeysWithValues: references.map { ($0.key, $0) })
        ordered = references.sorted()
        snapshot.header = runningHead.uppercased(); snapshot.pictures = []; snapshot.cellItalic = []
    }

    func runs(_ parts: [Inline]) throws -> [Run] {
        var out: [Run] = []
        for p in InlineParser.bound(parts) {
            let r: Run = switch p {
            case .text(let t, let i): Run(text: t, italic: i)
            case .missing(let t): Run(text: "[cite: \(t)]", italic: false)
            case .cite(let c): Run(text: try MacdocReferences.text(c, references), italic: false)
            }
            if let last = out.last, last.italic == r.italic { out[out.count - 1].text += r.text } else { out.append(r) }
        }
        return out
    }

    private mutating func operation(_ type: String, _ fields: [String: Any]) throws {
        operations += 1
        var o = fields
        o["op_id"] = String(format: "52534D50-0000-4000-8000-%012d", operations); o["ts"] = "2026-01-01T00:00:00Z"; o["op_type"] = type; o["source"] = "script"
        let data = try JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes])
        script.append("// @op " + String(decoding: data, as: UTF8.self))
    }
    private func json(_ r: Run) -> [String: Any] { var d: [String: Any] = ["text": r.text, "preserveSpace": true]; if r.italic { d["italic"] = true }; return d }

    @discardableResult
    private mutating func paragraph(_ rs: [Run], _ style: String) throws -> String {
        let id = String(format: "%08X", 0x1000_0000 + snapshot.paragraphs.count + 1)
        try operation("appendParagraph", ["paragraph": ["text": "", "paraId": id, "styleId": style]])
        if !rs.isEmpty { try operation("setRuns", ["target": "w14:paraId=\(id)", "runs": rs.map(json)]) }
        snapshot.paragraphs.append(.init(id: id, style: style, text: rs.map(\.text).joined(), italic: rs.filter(\.italic).map(\.text)))
        return id
    }

    public mutating func render(_ blocks: [Block], stylesXML: String) throws {
        try operation("carryPart", ["partPath": "word/styles.xml", "xml": stylesXML])
        var breakNext = false
        for b in blocks {
            if b == .newPage { breakNext = true; continue }
            let first = snapshot.paragraphs.count
            switch b {
            case .title(let t): try paragraph(runs(t), "Title")
            case .center(let t): try paragraph(runs(t), "Centered")
            case .heading(let l, let t): try paragraph(runs(t), "Heading\(l)")
            case .noIndent(let t): try paragraph(runs(t), "NoIndent")
            case .paragraph(let t): try paragraph(runs(t), "Normal")
            case .open(let k, let t): try paragraph(runs(t), Self.styles[k]!)
            case .emptyLines(let n): for _ in 0..<n { try paragraph([], "Centered") }
            case .references: for r in ordered { try paragraph(runs(r.reference), "Reference") }
            case .figure(let f):
                try paragraph([Run(text: f.label, italic: false)], "TableNumber"); try paragraph(runs(f.title), "TableTitle")
                let id = try paragraph([], "Figure")
                snapshot.pictures?.append(Digest.of(try Data(contentsOf: f.image)))
                pictures.append(Picture(paragraph: id, image: f.image, alt: f.alt, name: f.label))
                try note(f.note)
            case .table(let t): try table(t)
            case .newPage: break
            }
            if breakNext, snapshot.paragraphs.count > first { pageBreaks.insert(snapshot.paragraphs[first].id); breakNext = false }
        }
    }

    private mutating func note(_ n: [Inline]?) throws { if let n { try paragraph(runs([.text("Note.", italic: true), .text(" ", italic: false)] + n), "TableNote") } }

    private mutating func table(_ t: Table) throws {
        try paragraph([Run(text: t.label, italic: false)], "TableNumber"); try paragraph(runs(t.title), "TableTitle")
        let prefix = TableMetrics.isWide(t) ? "Wide" : "Table"
        var cells: [String] = [], italic: [[String]] = []
        func cell(_ lines: [([Run], String)]) -> [[String: Any]] {
            lines.map { rs, style in
                let text = rs.map(\.text).joined(); cells.append(text); italic.append(rs.filter(\.italic).map(\.text))
                var d: [String: Any] = ["paragraph": ["text": text.isEmpty ? "\u{00A0}" : text, "styleId": prefix + style]]
                if rs.contains(where: \.italic) { d["runs"] = rs.map(json) }
                return d
            }
        }
        let depth = t.header.map(\.count).max() ?? 1
        let head = try t.header.map { lines -> [[String: Any]] in
            let all: [[Run]] = Array(repeating: [], count: depth - lines.count) + (try lines.map(runs))
            return cell(all.enumerated().map { ($1, $0 == depth - 1 ? "HeadLast" : "Head") })
        }
        let body = try t.rows.map { row in try row.enumerated().map { j, c in cell([(try runs(c.text), j > 0 ? "Cell" : c.indented ? "Indent" : "Stub")]) } }
        try operation("appendTable", ["table": ["rows": t.rows.count + 1, "columns": t.header.count, "richCells": [head] + body]])
        snapshot.cells += cells; snapshot.cellItalic? += italic
        try note(t.note)
    }
}
