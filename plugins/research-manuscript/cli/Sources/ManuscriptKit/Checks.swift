import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct Finding: Equatable, Sendable {
    public enum Level: Sendable { case pass, note, fail }
    public var level: Level
    public var text: String
    public init(_ level: Level, _ text: String) { self.level = level; self.text = text }
}

public enum Checks {
    /// Letters that are statistics, printed in italics: `M = 3.2`, `p < .05`, `t(118) = 2.31`, `R² = .12`. The p of `ηp²` is a subscript, not a statistic.
    static let statistic = try! NSRegularExpression(pattern: #"(?<![A-Za-z])(M|SD|SE|Mdn|n|N|p(?!²)|r|R|t|F|z|df|d)(?=²?( ?\([^)]*\))? ?[=<>≤≥])"#)
    /// `p=.04`, `p <.001`: APA puts a space on both sides of the sign.
    static let crowded = try! NSRegularExpression(pattern: #"(?<![A-Za-z])(M|SD|SE|Mdn|n|N|p|r|R|t|F|z|df|d|b|β|χ)²?( ?\([^)]*\))?([=<>≤≥] ?| [=<>≤≥])(?=[−.\d])\S{0,6}"#)

    public static func unmarkedStatistics(_ inlines: [Inline]) -> [String] {
        inlines.flatMap { part -> [String] in
            guard case .text(let t, false) = part else { return [] }
            let n = t as NSString
            return statistic.matches(in: t, range: NSRange(location: 0, length: n.length)).map { n.substring(with: NSRange(location: $0.range.location, length: min(14, n.length - $0.range.location))) }
        }
    }

    public static func crowdedStatistics(_ inlines: [Inline]) -> [String] {
        let t = InlineParser.plain(inlines).replacingOccurrences(of: "\u{00A0}", with: " "), n = t as NSString
        return crowded.matches(in: t, range: NSRange(location: 0, length: n.length)).map { n.substring(with: $0.range) }
    }

    /// The version written next to the citation of software must be the version of the record cited: `R 4.6.2 [@key]`, `version 4.6.2 [@key]`, `R [@key], version 4.6.2`.
    public static func versionMismatches(_ m: Manuscript, _ entries: [BibEntry]) -> [String] {
        func versions(_ text: String, _ pattern: String) -> [String] {
            let re = try! NSRegularExpression(pattern: pattern), n = text as NSString
            return re.matches(in: text, range: NSRange(location: 0, length: n.length)).map { n.substring(with: $0.range(at: 1)) }
        }
        func has(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        /// What the text may call the software: the first word of its title and the other names in it, SPSS as well as IBM in `IBM SPSS Statistics`.
        func names(_ e: BibEntry) -> [String] {
            let common = ["the", "a", "an", "statistical", "software", "package", "program", "programming", "language", "environment", "version", "release", "windows", "mac", "macos", "linux"]
            let words = (e["TITLE"] ?? "").replacingOccurrences(of: "[{}]", with: "", options: .regularExpression).prefix { $0 != ":" }.split { " ,()[]".contains($0) }.map(String.init).filter { !common.contains($0.lowercased()) }
            return words.isEmpty ? ["R"] : words.prefix(1) + words.dropFirst().filter { $0.first!.isUppercase }
        }
        func pattern(_ names: [String]) -> String { "(?<![A-Za-z])(?:" + names.map(NSRegularExpression.escapedPattern).joined(separator: "|") + ")(?![A-Za-z])" }
        let number = #"(\d+(?:[.\-]\d+)*)"#, dotted = try! NSRegularExpression(pattern: #"(?:[Vv]ersion |(?<![A-Za-z])v)(\d++(?:[.\-]\d++)++)"#)
        let small = "(?:in|on|with|and|or|for|to|by|from|using|as|that|which|was|were|is|are) ", unnamed = "(?<![A-Za-z])(?:(?:the|this|that|R|statistical|statistics|programming|computing|open-source) )+(?:software|program|package|language|environment|platform|tool)"
        /// The versions in the text that may be the software's. One is left out only where it is plainly of something else: "version 2.1 of the coding manual", or "RStudio (version 2024.12.1)" before the software is named. Where the text does not name the software, every version counts.
        func own(_ text: String, _ software: String) -> [String] {
            dotted.matches(in: text, range: NSRange(text.startIndex..., in: text)).filter {
                let r = Range($0.range, in: text)!, left = String(text[..<r.lowerBound]), right = String(text[r.upperBound...])
                if !has(text, software) { return true }
                // "version 4.5.0 of the programming language R", "of a free tool for statistics, R", "of the software".
                if right.hasPrefix(" of ") { return ["(?:(?!\(small))[^\\s,;:()]*[^\\s,;:().] )*\(software)", "[^,;:().]+, \(software)(?= ?(?:$|[,;:.()]))", "\(unnamed)(?= ?$|[,;:.)]| \(small))"].contains { has(right, "^ of " + $0) } }
                // "SPSS (version 28.0; IBM Corp.)" names the maker after the version.
                if has(left, software) || has(left, "\(unnamed)(?:, | \\()$") || has(right, left.hasSuffix("(") ? "^[;,] [^()]*\(software)" : "^ \\([^()]*\(software)") { return true }
                return !has(left, "[A-Za-z0-9](?:, | \\()$") && !has(left, "(?<![A-Za-z0-9])(?!(?i:\(small)|(?:the|a|an|our|this|ran|run|[a-z]+ed|[a-z]+ing) )$)[A-Za-z0-9.]+ $")
            }.map { String(text[Range($0.range(at: 1), in: text)!]) }
        }
        var out: [String] = []
        for parts in m.blocks.flatMap(\.inlines) {
            var before = ""
            for (k, p) in parts.enumerated() {
                switch p {
                case .text(let t, _): before += t
                case .missing: before = ""
                case .cite(let c):
                    for i in c.items {
                        guard let e = entries.first(where: { $0.key == i.key }), let v = e["VERSION"] else { continue }
                        let software = pattern(names(e))
                        // In "the R package lavaan" R is not the software, and in "with lavaan in R (version 4.6.2) [@lavaan]" the version is that of the record of R.
                        var text = before.replacingOccurrences(of: "(?<![A-Za-z])R (?=packages? (?!\(small))[A-Za-z])", with: "", options: .regularExpression)
                        for o in entries where Set(names(o)).isDisjoint(with: names(e)) {
                            guard let theirs = o["VERSION"] else { continue }
                            text = text.replacingOccurrences(of: "(\(pattern(names(o)))(?: [a-z]+)?),? \\(?(?:[Vv]ersion |v)?\(NSRegularExpression.escapedPattern(for: theirs))(?![.\\-]?[0-9])", with: "$1", options: .regularExpression)
                        }
                        // "version 3 of the questionnaire" is not the software: a whole number counts only after its name or right before the citation.
                        var found = own(text, software) + versions(text, "\(software) \\(?(?:[Vv]ersion )?\(number)(?![0-9])") + versions(text, "[Vv]ersion \(number)\\)? $")
                        if found.isEmpty, k + 1 < parts.count, case .text(let after, _) = parts[k + 1] { found = versions(after, #"^,? \(?[Vv]ersion "# + number) }
                        if !found.isEmpty, !found.contains(v) { out.append("正文寫 \(found.last!)，書目 \(i.key) 是 \(v)") }
                    }
                    before = ""
                }
            }
        }
        return out
    }

    /// APA: every table and figure is mentioned in the text, and the first mentions come in the order of the numbers.
    public static func mentions(_ m: Manuscript) -> [String] {
        var labels: [String] = [], text = ""
        for b in m.blocks {
            switch b {
            case .table(let t): labels.append(t.label)
            case .figure(let f): labels.append(f.label)
            case .paragraph(let p), .noIndent(let p): text += InlineParser.plain(p) + "\n"          // an open item is an instruction, not a mention
            default: break
            }
        }
        func first(_ l: String) -> String.Index? { text.range(of: "\(NSRegularExpression.escapedPattern(for: l))(?![0-9])", options: .regularExpression)?.lowerBound }
        var out = labels.filter { first($0) == nil }.map { "正文沒有提到 \($0)" }
        for kind in ["Table ", "Table S", "Figure ", "Figure S"] {
            let series = labels.filter { $0.hasPrefix(kind) && $0.dropFirst(kind.count).allSatisfy(\.isNumber) }.compactMap { l in first(l).map { (l, $0) } }
            for (a, b) in zip(series, series.dropFirst()) where a.1 > b.1 { out.append("\(b.0) 比 \(a.0) 先提到，編號要照提到的順序") }
        }
        return out
    }

    static func squash(_ s: String) -> String { String(s.filter { !$0.isWhitespace && $0 != "\u{00A0}" && $0 != "\u{0C}" }) }
    static func counts(_ s: String) -> [Character: Int] { squash(s).reduce(into: [:]) { $0[$1, default: 0] += 1 } }

    struct WordText {
        struct Paragraph { var id: String; var style: String; var text: String; var italic: [String] }
        var paragraphs: [Paragraph]; var cells: [String]; var pictures: [String]; var headers: [String]
        var remarks: [(kind: String, who: String, text: String)]                            // comments, footnotes, endnotes
    }
    static func readWord(_ docx: URL) throws -> WordText {
        let z = try DocxFolder(docx), doc = try z.xml("word/document.xml")
        func attribute(_ e: XMLElement?, _ name: String) -> String { e?.attribute(forName: name)?.stringValue ?? "" }
        func child(_ e: XMLElement?, _ name: String) -> XMLElement? { (e?.children ?? []).lazy.compactMap { $0 as? XMLElement }.first { $0.name == name } }
        func isItalic(_ run: XMLElement) -> Bool { DocxPatcher.descendants(run, "w:i").contains { !["0", "false"].contains($0.attribute(forName: "w:val")?.stringValue ?? "1") } }
        // Paragraphs outside tables, also those in a content control or in tracked text.
        func paragraphs(_ n: XMLNode?) -> [XMLElement] {
            (n?.children ?? []).flatMap { c -> [XMLElement] in
                guard let e = c as? XMLElement, let name = e.name else { return [] }
                return name == "w:p" ? [e] : ["w:sdt", "w:sdtContent", "w:ins", "w:moveTo", "w:customXml"].contains(name) ? paragraphs(e) : []
            }
        }
        var ps: [WordText.Paragraph] = [], joins = false
        for p in paragraphs(child(doc.rootElement(), "w:body")) {
            let properties = child(p, "w:pPr")
            let one = WordText.Paragraph(id: attribute(p, "w14:paraId").uppercased(), style: attribute(child(properties, "w:pStyle"), "w:val"), text: DocxPatcher.text(p), italic: DocxPatcher.descendants(p, "w:r").filter(isItalic).map(DocxPatcher.text))
            // A tracked deletion of the paragraph mark joins the next paragraph to this one.
            // When its text went too, the paragraph is gone and the next one keeps its own place.
            if joins, ps[ps.count - 1].text.trimmingCharacters(in: .whitespaces).isEmpty { ps[ps.count - 1] = one } else if joins { ps[ps.count - 1].text += one.text; ps[ps.count - 1].italic += one.italic } else { ps.append(one) }
            joins = child(child(properties, "w:rPr"), "w:del") != nil
        }
        let targets = Dictionary((try z.optionalXML("word/_rels/document.xml.rels")?.rootElement()).map { DocxPatcher.descendants($0, "Relationship") }?.map { (attribute($0, "Id"), attribute($0, "Target")) } ?? [], uniquingKeysWith: { a, _ in a })
        let pictures = DocxPatcher.descendants(doc, "a:blip").map { targets[attribute($0, "r:embed")].flatMap(z.target).map { Digest.of($0) } ?? "missing" }
        let parts = ((try? FileManager.default.contentsOfDirectory(atPath: z.folder.appendingPathComponent("word").path)) ?? []).sorted()
        let headers = try parts.filter { $0.hasPrefix("header") }.map { f in let x = try z.xml("word/" + f); return DocxPatcher.text(x) + (DocxPatcher.descendants(x, "w:instrText") + DocxPatcher.descendants(x, "w:fldSimple")).map { ($0.stringValue ?? "") + attribute($0, "w:instr") }.joined() }
        var remarks: [(kind: String, who: String, text: String)] = []
        for (file, element, kind) in [("comments", "w:comment", "註解"), ("footnotes", "w:footnote", "註腳"), ("endnotes", "w:endnote", "尾註")] {
            for e in (try z.optionalXML("word/\(file).xml")?.rootElement()).map({ DocxPatcher.descendants($0, element) }) ?? [] where e.attribute(forName: "w:type") == nil || attribute(e, "w:type") == "normal" { remarks.append((kind, attribute(e, "w:author"), DocxPatcher.text(e))) }
        }
        let rows = DocxPatcher.descendants(doc, "w:trPr").filter { child($0, "w:del") != nil }.count
        if rows > 0 { remarks.append(("追蹤修訂", "", "刪掉表格的 \(rows) 列")) }
        return WordText(paragraphs: ps, cells: try DocxPatcher.all(doc, "//w:tbl//w:tc/w:p").map(DocxPatcher.text), pictures: pictures, headers: headers, remarks: remarks)
    }

    public static func run(_ project: Project, final: Bool) throws -> [Finding] {
        try Project.require(["pdftotext", "pdfinfo"] + (project.format == "apa" ? ["unzip"] : []))
        var out: [Finding] = []
        func report(_ bad: [String], _ good: String, _ what: String) { out.append(bad.isEmpty ? Finding(.pass, good) : Finding(.fail, "\(what)：" + bad.joined(separator: "；"))) }
        let m = try project.parse(), entries = try project.references(m)

        report(m.blocks.flatMap(\.inlines).flatMap(unmarkedStatistics), "統計符號都標了斜體", "漏標斜體的統計符號")
        report(m.blocks.flatMap(\.inlines).flatMap(crowdedStatistics), "等號與大於、小於的兩邊都有空格", "符號兩邊要各空一格")
        report(versionMismatches(m, entries), "寫了版本的軟體，版本與書目相同", "軟體版本不同")
        report(mentions(m), "每一張表與圖都在正文提到，順序也對", "表與圖")

        // The build files must come from the present source, or everything below checks an old manuscript.
        let problem = try BuildRecord.problem(project, m)
        out.append(problem.map { Finding(.fail, $0) } ?? Finding(.pass, "\(project.build.lastPathComponent)/ 的檔案由現在的原稿產生，之後沒有人改過"))
        if project.format == "apa", problem == nil {
            let pages = Int(try Shell.run("pdfinfo", [project.pdf.path]).text.split(separator: "\n").first { $0.hasPrefix("Pages:") }?.split(separator: " ").last.map(String.init) ?? "") ?? 0
            out += try compareFiles(project, m, pages: pages)
        }

        if !m.typedNumbers.isEmpty { out.append(Finding(.note, "正文有 \(m.typedNumbers.count) 個手打的數字，逐一對回來源：" + m.typedNumbers.map { "\($0.text)（\($0.place)）" }.joined(separator: "、"))) }
        let level: Finding.Level = final ? .fail : .note
        if !m.openItems.isEmpty { out.append(Finding(level, "還沒寫完的有 \(m.openItems.count) 處：" + OpenKind.allCases.map { k in "\(k.rawValue) \(m.openItems.filter { $0.kind == k }.count)" }.joined(separator: "、"))) }
        if !m.missingSources.isEmpty { out.append(Finding(level, "還沒讀過全文的引用有 \(m.missingSources.count) 處：" + m.missingSources.joined(separator: "；"))) }
        return out
    }

    static func compareFiles(_ project: Project, _ m: Manuscript, pages: Int) throws -> [Finding] {
        guard let data = try? Data(contentsOf: project.snapshotFile), FileManager.default.fileExists(atPath: project.docx.path) else { throw ManuscriptError("還沒有 Word，先跑 research-manuscript build") }
        let want = try JSONDecoder().decode(Snapshot.self, from: data), word = try readWord(project.docx)
        var out: [Finding] = []
        var fresh = WordRenderer(references: try currentReferences(project, m), runningHead: m.config.runningHead); try fresh.render(m.blocks, stylesXML: "")
        guard fresh.snapshot == want else { return [Finding(.fail, "原稿改過了，先重跑 research-manuscript build")] }

        let nb = { (s: String) in s.replacingOccurrences(of: "\u{00A0}", with: "") }
        let same = word.paragraphs.map(\.text) == want.paragraphs.map(\.text) && word.paragraphs.map(\.italic) == want.paragraphs.map(\.italic) && word.paragraphs.map(\.style) == want.paragraphs.map(\.style) && word.cells.map(nb) == want.cells.map(nb)
        out.append(same ? Finding(.pass, "Word 的 \(want.paragraphs.count) 段與表格 \(want.cells.count) 格都和原稿相同，斜體與樣式也相同") : Finding(.fail, "Word 的段落、斜體、樣式或表格和原稿不同"))
        let figures = m.blocks.filter { if case .figure = $0 { return true } else { return false } }.count
        out.append(word.pictures == want.pictures && word.headers.contains { $0.contains("PAGE") && $0.contains(want.header ?? "") } ? Finding(.pass, "Word 有 \(figures) 張圖、頁首短標題與頁碼") : Finding(.fail, "Word 的圖不對（有 \(word.pictures.count) 張，應有 \(figures) 張），或缺頁首"))

        let head = m.config.runningHead.uppercased()
        let lines = try Shell.run("pdftotext", ["-layout", project.pdf.path, "-"]).text.components(separatedBy: "\n")
        let isHead = { (l: String) in l.range(of: "^\u{0C}?\\s*\(NSRegularExpression.escapedPattern(for: head))\\s+[0-9]+\\s*$", options: .regularExpression) != nil }
        let heads = lines.filter(isHead).count
        out.append(heads == pages ? Finding(.pass, "PDF 的 \(pages) 頁都有頁首短標題與頁碼") : Finding(.fail, "PDF 有 \(pages) 頁，頁首只找到 \(heads) 個"))
        let body = lines.filter { !isHead($0) }
        let a = counts(body.joined()), b = counts((want.paragraphs.map(\.text) + want.cells).joined())
        let bad = Set(a.keys).union(b.keys).filter { a[$0] != b[$0] }.sorted()
        out.append(bad.isEmpty ? Finding(.pass, "PDF 與 Word 的字元相同（\(a.values.reduce(0, +)) 個，含表格）") : Finding(.fail, "PDF 與 Word 的字元次數不同：" + bad.prefix(12).map { "「\($0)」PDF \(a[$0] ?? 0)／Word \(b[$0] ?? 0)" }.joined(separator: "；")))
        // The count does not see 1994 printed as 1949, so every paragraph is looked for in the PDF, letter by letter. The order of the paragraphs is not compared: tables and figures move.
        let whole = squash(body.joined()), astray = want.paragraphs.filter { !holds(whole, squash($0.text)) }
        out.append(astray.isEmpty ? Finding(.pass, "Word 的每一段，都在 PDF 裡照原字序找到（段落之間的先後沒有比）") : Finding(.fail, "這幾段在 PDF 裡照原字序找不到：" + astray.prefix(5).map { "\n    " + $0.text.prefix(200) }.joined()))
        let refs = want.paragraphs.filter { $0.style == "Reference" }.map(\.text)
        if !refs.isEmpty {
            // Two programs set the reference list, so its order is compared too.
            let text = whole
            let odd = refs.filter { !text.contains(squash($0)) }
            if odd.isEmpty, text.contains(squash(refs.joined())) { out.append(Finding(.pass, "PDF 與 Word 的 \(refs.count) 筆參考文獻，文字與順序都相同"))
            } else if odd.isEmpty { out.append(Finding(.fail, "PDF 與 Word 的參考文獻順序不同"))
            } else { out.append(Finding(.fail, "這幾筆參考文獻，Word 印的和 PDF 不同。對照 PDF 與 APA，Word 錯就在 references/word.json 更正：" + odd.map { "\n    " + $0 }.joined())) }
        }
        return out
    }

    /// The paragraph stands in the text, whole or cut by a page, a table or a figure: at most four pieces, none so short that a changed year could be one.
    static func holds(_ text: String, _ paragraph: String) -> Bool {
        var rest = Substring(paragraph), pieces = 0
        while !rest.isEmpty {
            if text.contains(rest) { return pieces == 0 || rest.count >= 12 }
            pieces += 1
            var low = 0, high = rest.count
            while high - low > 1 { let mid = (low + high) / 2; if text.contains(rest.prefix(mid)) { low = mid } else { high = mid } }
            guard low >= 12, pieces < 4 else { return false }
            rest = rest.dropFirst(low)
        }
        return true
    }

    static func currentReferences(_ project: Project, _ m: Manuscript) throws -> [RenderedReference] {
        let entries = try project.references(m)
        if entries.isEmpty { return [] }
        try Project.require(["macdoc"])
        let bib = FileManager.default.temporaryDirectory.appendingPathComponent("research-manuscript-\(UUID().uuidString).bib")
        defer { try? FileManager.default.removeItem(at: bib) }
        try Data(Bibliography.write(entries).utf8).write(to: bib)
        return try project.wordReferences(entries, bib)
    }
}

/// What a co-author changed in a Word file they sent back.
public enum Comparison {
    public static func run(returned: URL, snapshot: URL) throws -> [String] {
        guard let data = try? Data(contentsOf: snapshot) else { throw ManuscriptError("讀不到送出那一版的 snapshot.json：\(snapshot.lastPathComponent)") }
        let sent = try JSONDecoder().decode(Snapshot.self, from: data), word = try Checks.readWord(returned)
        var out = word.remarks.map { "＃ \($0.kind)\($0.who.isEmpty ? "" : "（\($0.who)）")\n  \($0.text)" }
        if let p = sent.pictures {
            if p.count != word.pictures.count { out.append("！ 圖的張數變了：原稿 \(p.count) 張，回傳 \(word.pictures.count) 張") } else { for i in p.indices where p[i] != word.pictures[i] { out.append("！ 第 \(i + 1) 張圖換過，或存檔時被重新壓縮，請看 Word") } }
        }
        if let h = sent.header, !h.isEmpty, !word.headers.contains(where: { $0.contains(h) }) { out.append("！ 頁首短標題不是送出時的「\(h)」") }
        return out + compare(sent: sent, paragraphs: word.paragraphs.map { ($0.id, $0.text) }, cells: word.cells)
    }

    static func compare(sent: Snapshot, paragraphs: [(id: String, text: String)], cells: [String]) -> [String] {
        let trim = { (s: String) in s.replacingOccurrences(of: "\u{00A0}", with: " ").trimmingCharacters(in: .whitespaces) }
        let source = sent.paragraphs.filter { !trim($0.text).isEmpty }, back = paragraphs.filter { !trim($0.text).isEmpty }
        var used = Set<Int>(), out: [String] = [], changed = 0, added = 0, untouched = Set<Int>()
        let byID = Dictionary(source.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Word keeps the id of a paragraph that was edited; a pasted one is found by its text.
        var match = back.map { p in byID[p.id].flatMap { used.insert($0).inserted ? $0 : nil } }
        for (i, p) in back.enumerated() where match[i] == nil { match[i] = source.indices.first { !used.contains($0) && trim(source[$0].text) == trim(p.text) }; if let k = match[i] { used.insert(k) } }
        let kept = longestRise(match.compactMap { $0 })                                       // the fewest paragraphs that explain a new order
        for (i, p) in back.enumerated() {
            if let k = match[i] {
                if !kept.contains(k) { changed += 1; out.append("⇅ 搬動了一段，現在接在「\(i > 0 ? String(trim(back[i - 1].text).prefix(40)) : "文件開頭")」之後\n  原稿：\(source[k].text)") }
            }
            guard let k = match[i] else { added += 1; out.append("＋ 新增，接在「\(i > 0 ? String(trim(back[i - 1].text).prefix(40)) : "文件開頭")」之後\n  回傳：\(trim(p.text))"); continue }
            if trim(p.text) == trim(source[k].text) { untouched.insert(k); continue }
            changed += 1; out.append("～ 改了一段（\(source[k].style)）\n  原稿：\(source[k].text)\n  回傳：\(trim(p.text))")
        }
        let gone = source.indices.filter { !used.contains($0) }
        out += gone.map { "－ 刪掉一段（\(source[$0].style)）\n  原稿：\(source[$0].text)" }
        if cells.count != sent.cells.count { out.append("！ 表格的格數變了：原稿 \(sent.cells.count) 格，回傳 \(cells.count) 格，請直接看 Word") } else {
            for (i, (a, b)) in zip(sent.cells, cells).enumerated() where trim(a) != trim(b) { changed += 1; out.append("～ 改了表格第 \(i + 1) 格\n  原稿：\(trim(a))\n  回傳：\(trim(b))") }
        }
        let blanks = source.indices.filter { source[$0].style == "Blank" }
        out.append("合計：改了 \(changed) 處，新增 \(added) 段，刪掉 \(gone.count) 段；留白 \(blanks.count) 段裡還有 \(blanks.filter(untouched.contains).count) 段沒動。只改格式的地方不會列出來")
        return out
    }

    /// The numbers of a longest increasing run, not necessarily next to each other.
    static func longestRise(_ a: [Int]) -> Set<Int> {
        var tails: [Int] = [], previous = [Int](repeating: -1, count: a.count)              // `tails[n]`: where the best run of n + 1 numbers ends
        for i in a.indices {
            let n = tails.firstIndex { a[$0] >= a[i] } ?? tails.count
            previous[i] = n > 0 ? tails[n - 1] : -1
            if n == tails.count { tails.append(i) } else { tails[n] = i }
        }
        var out = Set<Int>(), i = tails.last ?? -1
        while i >= 0 { out.insert(a[i]); i = previous[i] }
        return out
    }
}
