import Foundation

/// Reads a manuscript folder. The block markup is a closed list; anything else stops with the file and the line.
///
///     # ## ###            headings of level 1 to 3
///     text                one paragraph; its lines are joined with a space, a blank line ends it
///     ::: title           the title of manuscript.json
///     ::: newpage
///     ::: lines 3         three empty lines
///     ::: references      the reference list
///     ::: table <name>    tables/<name>.json
///     ::: figure <name>   figures/<name>.json
///     ::: center … :::    every line is a centred paragraph
///     ::: noindent … :::  one paragraph without the first-line indent (the abstract)
///     ::: blank <who> … :::   ::: todo <who> … :::   ::: outline … :::
///     <!-- one line -->   a comment
///
/// In the text, `{{name}}` prints a value of `values/*.csv`, and `{{ref:name}}` the label of a table or figure.
public struct SourceParser {
    let folder: URL
    public init(folder: URL) { self.folder = folder }

    enum Raw { case heading(Int, String), paragraph(String), noIndent(String), center(String), open(OpenKind, String, String), table(String), figure(String), title, references, newPage, lines(Int) }

    public static func loadConfig(_ folder: URL) throws -> Config {
        let url = folder.appendingPathComponent("manuscript.json")
        guard let data = try? Data(contentsOf: url) else { throw ManuscriptError("讀不到 manuscript.json：\(folder.lastPathComponent)。先跑 research-manuscript init") }
        var config: Config
        do { config = try JSONDecoder().decode(Config.self, from: data) } catch { throw ManuscriptError("manuscript.json 的格式不對：\(error)") }
        config.runningHead = config.runningHead.split(whereSeparator: \.isWhitespace).joined(separator: " ")      // LaTeX prints two spaces as one
        if config.runningHead.count > 50 { throw ManuscriptError("頁首短標題有 \(config.runningHead.count) 個字元，APA 最多 50") }
        for f in config.formats.values { for p in [f.layout] + f.sections where p.hasPrefix("/") || p.hasPrefix("~") || p.split(separator: "/").contains("..") { throw ManuscriptError("manuscript.json 只能放稿件資料夾裡的檔案：\(p)") } }
        if config.formats["apa"] == nil { throw ManuscriptError("manuscript.json 的 formats 沒有 apa") }
        config.runningHead = InlineParser.curlQuotes(config.runningHead)
        return config
    }

    public func parse(format: String = "apa") throws -> Manuscript {
        let config = try Self.loadConfig(folder)
        guard let chosen = config.formats[format] else { throw ManuscriptError("manuscript.json 沒有這個格式：\(format)。有：\(config.formats.keys.sorted().joined(separator: "、"))") }
        let (values, valueFiles) = try loadValues()
        var files = ["manuscript.json", chosen.layout] + chosen.sections + valueFiles
        var raws: [(Raw, String)] = []
        for file in chosen.sections { raws += try scan(file) }

        // Labels first: the text can name a table before the table comes.
        var labels: [String: String] = [:], counts: [String: Int] = [:]
        var tables: [String: TableSpec] = [:], figures: [String: FigureSpec] = [:]
        func number(_ kind: String, _ name: String, _ supplement: Bool, _ place: String) throws {
            guard labels[name] == nil else { throw ManuscriptError("\(place)：\(name) 放了兩次，或表與圖同名") }
            let series = kind + (supplement ? " S" : " ")
            counts[series, default: 0] += 1; labels[name] = series + String(counts[series]!)
        }
        for (raw, place) in raws {
            if case .table(let n) = raw { let t: TableSpec = try load("tables/\(n).json", place); tables[n] = t; files.append("tables/\(n).json"); try number("Table", n, t.supplement ?? false, place) }
            if case .figure(let n) = raw { let f: FigureSpec = try load("figures/\(n).json", place); figures[n] = f; files += ["figures/\(n).json", "figures/\(f.file)"]; try number("Figure", n, f.supplement ?? false, place) }
        }
        func inline(_ s: String, _ place: String) throws -> [Inline] {
            try InlineParser.rejectUnknown(s, place: place)
            return try InlineParser.parse(InlineParser.curlQuotes(fill(s, values: values, labels: labels, place: place)), place: place)
        }
        var blocks: [Block] = [], open: [OpenItem] = [], typed: [TypedNumber] = []
        func note(_ t: String?, _ place: String) { typed += Self.numbers(in: t ?? "").map { TypedNumber(text: $0, place: place) } }
        for (raw, place) in raws {
            switch raw {
            case .title: note(config.title, "manuscript.json 的 title"); blocks.append(.title(try inline(config.title, "manuscript.json 的 title")))
            case .references: blocks.append(.references)
            case .newPage: blocks.append(.newPage)
            case .lines(let n): blocks.append(.emptyLines(n))
            case .heading(let l, let t): note(t, place); blocks.append(.heading(l, try inline(t, place)))
            case .center(let t): note(t, place); blocks.append(.center(try inline(t, place)))
            case .paragraph(let t), .noIndent(let t):
                note(t, place)
                if case .noIndent = raw { blocks.append(.noIndent(try inline(t, place))) } else { blocks.append(.paragraph(try inline(t, place))) }
            case .open(let kind, let who, let t):
                let lead = switch kind { case .blank: "\(who) to write: "; case .todo: "\(who) to do: "; case .outline: "Outline: " }
                open.append(OpenItem(kind: kind, who: who, text: t, place: place))
                blocks.append(.open(kind, try inline("\\[" + lead + t + "\\]", place)))
            case .table(let n):
                let t = tables[n]!, at = "tables/\(n).json"
                guard !t.header.isEmpty, t.rows.allSatisfy({ $0.count == t.header.count }) else { throw ManuscriptError("\(at)：每一列的格數要和欄標題相同（\(t.header.count) 欄）") }
                note(t.title, at); note(t.note, at)
                blocks.append(.table(Table(label: labels[n]!, title: try inline(t.title, at),
                    header: try t.header.map { try $0.components(separatedBy: "|").map { try inline($0, at) } },
                    rows: try t.rows.map { try $0.enumerated().map { j, c in
                        let indented = j == 0 && c.hasPrefix("> ")
                        return Table.Cell(text: try inline(indented ? String(c.dropFirst(2)) : c, at), indented: indented) } },
                    note: try t.note.map { try inline($0, at) }, supplement: t.supplement ?? false)))
            case .figure(let n):
                let f = figures[n]!, at = "figures/\(n).json"
                let image = folder.appendingPathComponent("figures").appendingPathComponent(f.file)
                guard f.file.lowercased().hasSuffix(".png"), FileManager.default.fileExists(atPath: image.path) else { throw ManuscriptError("\(at)：找不到 PNG 圖檔 \(f.file)") }
                guard !f.alt.trimmingCharacters(in: .whitespaces).isEmpty else { throw ManuscriptError("\(at)：alt 是空的，寫一句圖的內容給看不到圖的讀者") }
                note(f.title, at); note(f.note, at)
                blocks.append(.figure(Figure(label: labels[n]!, title: try inline(f.title, at), image: image, alt: f.alt,
                                             note: try f.note.map { try inline($0, at) }, supplement: f.supplement ?? false)))
            }
        }
        return Manuscript(config: config, blocks: blocks, openItems: open, typedNumbers: typed, files: files)
    }

    func load<T: Decodable>(_ path: String, _ place: String) throws -> T {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(path)) else { throw ManuscriptError("\(place)：讀不到 \(path)") }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw ManuscriptError("\(path) 的格式不對：\(error)") }
    }

    func loadValues() throws -> ([String: String], [String]) {
        let dir = folder.appendingPathComponent("values")
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".csv") }.sorted()
        var out: [String: String] = [:]
        for f in files {
            guard var text = try? String(contentsOf: dir.appendingPathComponent(f), encoding: .utf8) else { throw ManuscriptError("讀不到 values/\(f)（要 UTF-8）") }
            if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
            let rows = try CSV.parse(text, name: "values/\(f)")
            guard let head = rows.first, let n = head.firstIndex(of: "name"), let v = head.firstIndex(of: "value") else { throw ManuscriptError("values/\(f) 要有 name 與 value 兩欄") }
            for row in rows.dropFirst() where row.count > max(n, v) {
                guard out[row[n]] == nil else { throw ManuscriptError("values/\(f)：名稱重複：\(row[n])") }
                // One star or several after a number are printed; a pair around a letter would be taken for italics that never come.
                guard row[v].range(of: #"\*[^*]+\*"#, options: .regularExpression) == nil else { throw ManuscriptError("values/\(f)：\(row[n]) 的值有成對的星號。值照字面印，斜體寫在正文裡：*p* = {{\(row[n])}}") }
                out[row[n]] = row[v]
            }
        }
        return (out, files.map { "values/\($0)" })
    }

    func fill(_ s: String, values: [String: String], labels: [String: String], place: String) throws -> String {
        var out = "", rest = s[...]
        while let a = rest.range(of: "{{") {
            guard let b = rest.range(of: "}}", range: a.upperBound..<rest.endIndex) else { throw ManuscriptError("\(place)：{{ 沒有結束的 }}") }
            let name = rest[a.upperBound..<b.lowerBound].trimmingCharacters(in: .whitespaces)
            out += rest[..<a.lowerBound]
            if name.hasPrefix("ref:") {
                guard let l = labels[String(name.dropFirst(4))] else { throw ManuscriptError("\(place)：沒有放進稿件的表或圖：\(name.dropFirst(4))") }
                out += l
            } else {
                guard let v = values[name] else { throw ManuscriptError("\(place)：values/ 裡沒有這個值：\(name)") }
                out += InlineParser.literal(v)
            }
            rest = rest[b.upperBound...]
        }
        return out + rest
    }

    /// Numbers in the raw text, outside values, labels, and citations.
    static func numbers(in raw: String) -> [String] {
        var s = raw.replacingOccurrences(of: "*", with: "")
        for p in [#"\{\{[^}]*\}\}"#, #"\[@[^\]]*\]"#, #"\{@[^}]*\}"#, #"@[a-z0-9]+"#, #"\[cite: [^\]]*\]"#] { s = s.replacingOccurrences(of: p, with: "¤", options: .regularExpression) }
        let re = try! NSRegularExpression(pattern: #"[^\s¤]*\d[^\s¤]*"#)
        let n = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: n.length)).map { m in
            var w = Substring(n.substring(with: m.range))
            while let c = w.first, "([*".contains(c) { w = w.dropFirst() }
            while let c = w.last, ".,;:)]*".contains(c) { w = w.dropLast() }
            return String(w)
        }
    }

    static func rejectBlockMarkup(_ line: String, _ at: String) throws {
        if line.range(of: #"^([-+*] |\d{1,2}[.)] |[a-z]\) |: |> (?!\d)|```|\||!\[|#+(\s|$)|[-=]{2,}$)"#, options: .regularExpression) != nil { throw ManuscriptError("\(at)：不支援條列、引言、程式碼、底線標題與 Markdown 表格，標題也不能放在 ::: 區塊裡：\(line.prefix(40))") }
    }

    func scan(_ file: String) throws -> [(Raw, String)] {
        guard let text = try? String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8) else { throw ManuscriptError("讀不到 \(file)") }
        var out: [(Raw, String)] = [], para: [String] = [], start = 0
        var fence: (kind: String, who: String, line: Int, lines: [String])?
        func flush() { if !para.isEmpty { out.append((.paragraph(para.joined(separator: " ")), "\(file):\(start)")); para = [] } }
        for (i, full) in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").enumerated() {
            let n = i + 1, line = full.trimmingCharacters(in: .whitespaces), at = "\(file):\(n)"
            // A comment has its line to itself; text around it would be lost, so `rejectUnknown` stops there.
            if line.range(of: #"^<!--((?!-->).)*-->$"#, options: .regularExpression) != nil { continue }
            if var f = fence {
                if line == ":::" {
                    let body = f.lines.filter { !$0.isEmpty }
                    guard !body.isEmpty else { throw ManuscriptError("\(file):\(f.line)：這個區塊是空的") }
                    if f.kind == "center" { out += body.map { (.center($0), "\(file):\(f.line)") }
                    } else if f.kind == "noindent" { out.append((.noIndent(body.joined(separator: " ")), "\(file):\(f.line)"))
                    } else if f.kind == "outline" { out += body.map { (.open(.outline, "", $0.hasPrefix("- ") ? String($0.dropFirst(2)) : $0), "\(file):\(f.line)") }
                    } else { out.append((.open(OpenKind(rawValue: f.kind)!, f.who, body.joined(separator: " ")), "\(file):\(f.line)")) }
                    fence = nil
                } else if line.hasPrefix(":::") { throw ManuscriptError("\(at)：上一個 ::: \(f.kind) 還沒結束（第 \(f.line) 行）")
                } else {
                    try Self.rejectBlockMarkup(f.kind == "outline" && line.hasPrefix("- ") ? String(line.dropFirst(2)) : line, at)
                    f.lines.append(line); fence = f
                }
                continue
            }
            if line.isEmpty { flush(); continue }
            if line.hasPrefix(":::") {
                flush()
                let words = line.dropFirst(3).split(separator: " ", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                let arg = words.count > 1 ? words[1] : ""
                if ["title", "newpage", "references", "center", "outline", "noindent"].contains(words.first ?? ""), !arg.isEmpty { throw ManuscriptError("\(at)：::: \(words[0]) 後面不能接字，內容寫在下一行：\(arg.prefix(40))") }
                switch words.first ?? "" {
                case "title": out.append((.title, at))
                case "newpage": out.append((.newPage, at))
                case "references": out.append((.references, at))
                case "lines": guard let k = Int(arg), (1...20).contains(k) else { throw ManuscriptError("\(at)：::: lines 後面要接 1 到 20 的數字") }; out.append((.lines(k), at))
                case "table", "figure":
                    guard !arg.isEmpty, !arg.contains("/"), !arg.contains(" ") else { throw ManuscriptError("\(at)：::: \(words[0]) 後面要接一個檔名（不含資料夾與副檔名）") }
                    out.append((words[0] == "table" ? .table(arg) : .figure(arg), at))
                case "blank", "todo":
                    guard !arg.isEmpty else { throw ManuscriptError("\(at)：::: \(words[0]) 後面要寫是誰的") }
                    fence = (words[0], arg, n, [])
                case "center", "outline", "noindent": fence = (words[0], arg, n, [])
                default: throw ManuscriptError("\(at)：不認得的寫法：\(line)")
                }
                continue
            }
            if line.range(of: #"^#+(\s|$)"#, options: .regularExpression) != nil {
                flush()
                let level = line.prefix { $0 == "#" }.count, t = line.dropFirst(level).trimmingCharacters(in: .whitespaces)
                guard (1...3).contains(level), !t.isEmpty else { throw ManuscriptError("\(at)：標題只有三層（#、##、###），而且不能是空的") }
                out.append((.heading(level, t), at)); continue
            }
            try Self.rejectBlockMarkup(line, at)
            if para.isEmpty { start = n }
            para.append(line)
        }
        if let f = fence { throw ManuscriptError("\(file):\(f.line)：::: \(f.kind) 沒有結束的 :::") }
        flush()
        return out
    }
}

enum CSV {
    static func parse(_ text: String, name: String) throws -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        let s = Array(text.replacingOccurrences(of: "\r\n", with: "\n")); var i = 0
        while i < s.count {
            let c = s[i]
            if quoted {
                if c == "\"" { if i + 1 < s.count, s[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false } } else { field.append(c) }
            } else if c == "\"" { quoted = true } else if c == "," { row.append(field); field = ""
            } else if c == "\n" { row.append(field); field = ""; if row != [""] { rows.append(row) }; row = []
            } else { field.append(c) }
            i += 1
        }
        if quoted { throw ManuscriptError("\(name)：引號沒有成對") }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}
