import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// A Word file unpacked into a temporary folder.
final class DocxFolder {
    let folder: URL
    /// Bytes: of the whole file unpacked, and of one part that is read as XML. Levels: a part deeper than this would run the program out of stack.
    static let largest = 500_000_000, largestPart = 50_000_000, deepest = 256
    init(_ docx: URL) throws {
        let fm = FileManager.default, name = docx.lastPathComponent
        folder = fm.temporaryDirectory.appendingPathComponent("research-manuscript-\(UUID().uuidString)")
        // For this user alone: on Linux the temporary folder is shared.
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Under a plain name, because unzip reads brackets in a file name as a pattern: for `reply[1].docx` it opens `reply1.docx`.
        let copy = folder.appendingPathExtension("zip")
        guard let data = try? Data(contentsOf: docx) else { throw ManuscriptError("讀不到 \(name)") }
        defer { try? fm.removeItem(at: copy) }
        try data.write(to: copy); try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
        // The file can come from someone else, and a small one can unpack into one that fills the disk.
        let sizes = try Shell.run("unzip", ["-Zt", copy.path]).text
        guard let said = sizes.range(of: #"[0-9]+(?= bytes uncompressed)"#, options: .regularExpression).flatMap({ Int(sizes[$0]) }), said <= Self.largest else { throw ManuscriptError("\(name) 解開之後超過 \(Self.largest / 1_000_000) MB，或看不出大小，不讀") }
        try Shell.run("unzip", ["-q", "-o", copy.path, "-d", folder.path])
        // A link in it could point anywhere on this computer. What cannot be looked at stops too.
        var total = 0
        for part in try fm.subpathsOfDirectory(atPath: folder.path) {
            let a = try fm.attributesOfItem(atPath: folder.appendingPathComponent(part).path), type = a[.type] as? FileAttributeType
            guard type == .typeRegular || type == .typeDirectory else { throw ManuscriptError("\(name) 裡有不是一般檔案的東西（\(part)），不讀") }
            if type == .typeRegular { total += (a[.size] as? NSNumber)?.intValue ?? 0 }
        }
        guard total <= Self.largest else { throw ManuscriptError("\(name) 解開之後超過 \(Self.largest / 1_000_000) MB，不讀") }
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    /// A part a Word file can do without. One that is there and cannot be read still stops: a comment must not go missing.
    func optionalXML(_ path: String) throws -> XMLDocument? { FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path) ? try xml(path) : nil }
    func xml(_ path: String) throws -> XMLDocument {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(path)) else { throw ManuscriptError("Word 檔裡沒有 \(path)") }
        guard data.count <= Self.largestPart else { throw ManuscriptError("Word 檔裡的 \(path) 超過 \(Self.largestPart / 1_000_000) MB，不讀") }
        // No part of a Word file has a document type; one can load other files or grow without end. Another encoding could hide it from this search.
        guard let s = String(data: data, encoding: .utf8), !s.contains("\0"), !s.contains("<!DOCTYPE"), !s.contains("<!ENTITY"),
              s.range(of: #"^\x{FEFF}?\s*<\?xml[^>]*encoding\s*=\s*["'](?![Uu][Tt][Ff]-8["'])"#, options: .regularExpression) == nil else { throw ManuscriptError("Word 檔裡的 \(path) 不是一般的 UTF-8 XML，不讀") }
        guard Self.depth(data) <= Self.deepest else { throw ManuscriptError("Word 檔裡的 \(path) 巢狀超過 \(Self.deepest) 層，不讀") }
        let doc: XMLDocument
        do { doc = try XMLDocument(data: data, options: [.nodePreserveWhitespace, .nodeLoadExternalEntitiesNever]) } catch { throw ManuscriptError("Word 檔裡的 \(path) 讀不出來：\(error.localizedDescription)") }
        // On Linux, Foundation stops the program when `dtd` is asked of a document that has none; on macOS the children do not show it.
        #if canImport(FoundationXML)
        let typed = doc.children?.contains { $0.kind == .DTDKind } == true
        #else
        let typed = doc.dtd != nil
        #endif
        guard !typed else { throw ManuscriptError("Word 檔裡的 \(path) 有 DOCTYPE，不讀") }
        return doc
    }
    /// How deep the elements lie in each other, counted in the text: the parser itself runs out of stack on a file made for that.
    static func depth(_ data: Data) -> Int {
        let s = [UInt8](data); var i = 0, now = 0, most = 0
        func at(_ word: String) -> Bool { let w = Array(word.utf8); return i + w.count <= s.count && s[i..<(i + w.count)].elementsEqual(w) }
        func skip(to end: String) { while i < s.count, !at(end) { i += 1 } }
        while i < s.count {
            guard s[i] == UInt8(ascii: "<") else { i += 1; continue }
            if at("<!--") { i += 4; skip(to: "-->"); continue }
            if at("<![CDATA[") { skip(to: "]]>"); continue }
            if at("<?") { skip(to: "?>"); continue }
            let closes = at("</"); var quote: UInt8?
            while i < s.count, quote != nil || s[i] != UInt8(ascii: ">") {
                if s[i] == quote { quote = nil } else if quote == nil, s[i] == UInt8(ascii: "\"") || s[i] == UInt8(ascii: "'") { quote = s[i] }
                i += 1
            }
            if closes { now -= 1 } else if s[i - 1] != UInt8(ascii: "/") { now += 1; most = max(most, now) }
        }
        return most
    }
    /// A file that a relationship names, only when it lies inside the Word file.
    func target(_ name: String) -> URL? {
        let u = folder.appendingPathComponent("word").appendingPathComponent(name).standardizedFileURL
        return u.path.hasPrefix(folder.standardizedFileURL.path + "/") ? u : nil
    }
    func write(_ doc: XMLDocument, _ path: String) throws { doc.characterEncoding = "UTF-8"; try doc.xmlData().write(to: folder.appendingPathComponent(path)) }
    func write(_ text: String, _ path: String) throws { try Data(text.utf8).write(to: folder.appendingPathComponent(path)) }
    func save(to docx: URL) throws {
        let out = folder.deletingLastPathComponent().appendingPathComponent(folder.lastPathComponent + ".docx")
        defer { try? FileManager.default.removeItem(at: out) }
        try Shell.run("zip", ["-X", "-q", out.path, "[Content_Types].xml"], in: folder)      // Word wants this entry first
        let others = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0 != "[Content_Types].xml" }.sorted()
        try Shell.run("zip", ["-X", "-q", "-r", out.path] + others, in: folder)
        try Data(contentsOf: out).write(to: docx)
    }
}

/// What macdoc cannot write into a new file yet: pictures (PsychQuant/macdoc#324), the page header, the paper size, and the rules and widths of tables.
public enum DocxPatcher {
    static let namespaces = [
        "w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main", "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
        "wp": "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing", "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
        "pic": "http://schemas.openxmlformats.org/drawingml/2006/picture",
    ]
    static let relation = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"

    static func el(_ name: String, _ attributes: KeyValuePairs<String, String> = [:], _ children: [XMLElement] = [], text: String? = nil) -> XMLElement {
        let e = XMLElement(name: name)
        for (k, v) in attributes { e.addAttribute(XMLNode.attribute(withName: k, stringValue: v) as! XMLNode) }
        children.forEach { e.addChild($0) }
        if let t = text { e.stringValue = t }
        return e
    }
    /// Elements of one name below a node, in order. Foundation's relative XPath (`.//w:t`) can run past the node it starts at.
    static func descendants(_ node: XMLNode, _ name: String, skipping skipped: String? = nil) -> [XMLElement] {
        (node.children ?? []).flatMap { c -> [XMLElement] in
            guard let e = c as? XMLElement, e.name != skipped else { return [] }
            return (e.name == name ? [e] : []) + descendants(e, name, skipping: skipped)
        }
    }
    static func text(_ node: XMLNode) -> String {
        (node.children ?? []).map { c -> String in
            guard let t = c as? XMLElement, t.name != "w:moveFrom", t.name != "w:pPr" else { return "" }      // a passage a reviewer moved is not counted twice
            if t.name == "w:noBreakHyphen" { return "-" }
            if t.name == "w:softHyphen" { return "\u{00AD}" }
            // Word's Insert Symbol: the character has a number in a font of its own, so it is shown as one.
            if t.name == "w:sym" { return "〔符號 \(t.attribute(forName: "w:font")?.stringValue ?? "") \(t.attribute(forName: "w:char")?.stringValue ?? "")〕" }
            if ["w:tab", "w:br", "w:cr"].contains(t.name) { return " " }
            if t.name != "w:t" && t.name != "m:t" { return text(t) }
            if let s = t.stringValue, !s.isEmpty { return s }
            // Foundation keeps a text of spaces alone but does not report it; its own XML shows it.
            let x = t.xmlString
            guard let a = x.firstIndex(of: ">"), let b = x.range(of: "</", options: .backwards)?.lowerBound, a < b else { return "" }
            return String(x[x.index(after: a)..<b])
        }.joined()
    }
    static func all(_ node: XMLNode, _ path: String) throws -> [XMLElement] { try node.nodes(forXPath: path).compactMap { $0 as? XMLElement } }
    static func style(of p: XMLElement) throws -> String { try all(p, "w:pPr/w:pStyle").first?.attribute(forName: "w:val")?.stringValue ?? "" }

    static func pngSize(_ url: URL) throws -> (Int, Int) {
        let d = [UInt8](try Data(contentsOf: url).prefix(24))
        guard d.count == 24, Array(d[1...3]) == Array("PNG".utf8) else { throw ManuscriptError("不是 PNG：\(url.lastPathComponent)") }
        func n(_ i: Int) -> Int { d[i..<(i + 4)].reduce(0) { $0 * 256 + Int($1) } }
        return (n(16), n(20))
    }

    public static func patch(_ docx: URL, renderer: WordRenderer, runningHead: String) throws {
        let z = try DocxFolder(docx), doc = try z.xml("word/document.xml")
        guard let root = doc.rootElement(), let body = try all(doc, "/w:document/w:body").first else { throw ManuscriptError("macdoc 產生的 Word 沒有本文") }
        let have = Set((root.namespaces ?? []).compactMap(\.name))
        for (k, v) in namespaces.sorted(by: { $0.key < $1.key }) where !have.contains(k) { root.addNamespace(XMLNode.namespace(withName: k, stringValue: v) as! XMLNode) }

        let paragraphs = Dictionary(try all(body, "w:p").compactMap { p in p.attribute(forName: "w14:paraId")?.stringValue.map { ($0, p) } }, uniquingKeysWith: { a, _ in a })
        for id in renderer.pageBreaks {
            guard let p = paragraphs[id], let props = try all(p, "w:pPr").first else { throw ManuscriptError("Word 裡找不到要換頁的段落 \(id)") }
            props.insertChild(el("w:pageBreakBefore"), at: min(1, props.childCount))                 // right after the style
        }
        var relations: [XMLElement] = []
        if !renderer.pictures.isEmpty { try FileManager.default.createDirectory(at: z.folder.appendingPathComponent("word/media"), withIntermediateDirectories: true) }
        for (i, pic) in renderer.pictures.enumerated() {
            guard let p = paragraphs[pic.paragraph] else { throw ManuscriptError("Word 裡找不到放圖的段落") }
            let (w, h) = try pngSize(pic.image), cx = 5_943_600, cy = cx * h / max(w, 1), file = "figure\(i + 1).png", rid = "rIdFigure\(i + 1)", n = String(i + 1)
            guard cy <= 8_229_600 - 1_800_000 else { throw ManuscriptError("\(pic.image.lastPathComponent) 太高，放大到版心寬之後一頁放不下；請把圖畫寬一點") }
            try Data(contentsOf: pic.image).write(to: z.folder.appendingPathComponent("word/media/\(file)"))
            for c in try all(p, "w:r") { c.detach() }
            let size: KeyValuePairs = ["cx": String(cx), "cy": String(cy)]
            p.addChild(el("w:r", [:], [el("w:drawing", [:], [el("wp:inline", ["distT": "0", "distB": "0", "distL": "0", "distR": "0"], [
                el("wp:extent", size), el("wp:docPr", ["id": n, "name": pic.name, "descr": pic.alt]),
                el("a:graphic", [:], [el("a:graphicData", ["uri": namespaces["pic"]!], [el("pic:pic", [:], [
                    el("pic:nvPicPr", [:], [el("pic:cNvPr", ["id": n, "name": file]), el("pic:cNvPicPr")]),
                    el("pic:blipFill", [:], [el("a:blip", ["r:embed": rid]), el("a:stretch", [:], [el("a:fillRect")])]),
                    el("pic:spPr", [:], [el("a:xfrm", [:], [el("a:off", ["x": "0", "y": "0"]), el("a:ext", size)]), el("a:prstGeom", ["prst": "rect"], [el("a:avLst")])]),
                ])])]),
            ])])]))
            relations.append(el("Relationship", ["Id": rid, "Type": relation + "image", "Target": "media/\(file)"]))
        }
        for t in try all(body, "w:tbl") { try format(t) }
        body.addChild(el("w:sectPr", [:], [
            el("w:headerReference", ["w:type": "default", "r:id": "rIdHeader1"]), el("w:pgSz", ["w:w": "12240", "w:h": "15840"]),
            el("w:pgMar", ["w:top": "1440", "w:right": "1440", "w:bottom": "1440", "w:left": "1440", "w:header": "720", "w:footer": "720", "w:gutter": "0"]),
        ]))
        try z.write(doc, "word/document.xml")

        let w = namespaces["w"]!, field = { (t: String) in "<w:r><w:fldChar w:fldCharType=\"\(t)\"/></w:r>" }
        let head = runningHead.uppercased().replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        try z.write("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<w:hdr xmlns:w=\"\(w)\"><w:p><w:pPr><w:pStyle w:val=\"Header\"/></w:pPr><w:r><w:t>\(head)</w:t></w:r><w:r><w:tab/></w:r>\(field("begin"))<w:r><w:instrText xml:space=\"preserve\"> PAGE </w:instrText></w:r>\(field("separate"))<w:r><w:t>1</w:t></w:r>\(field("end"))</w:p></w:hdr>", "word/header1.xml")
        // Without this part Word opens the file in compatibility mode.
        try z.write("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<w:settings xmlns:w=\"\(w)\"><w:defaultTabStop w:val=\"720\"/><w:compat><w:compatSetting w:name=\"compatibilityMode\" w:uri=\"http://schemas.microsoft.com/office/word\" w:val=\"15\"/></w:compat></w:settings>", "word/settings.xml")
        let rels = try z.xml("word/_rels/document.xml.rels")
        relations += [el("Relationship", ["Id": "rIdHeader1", "Type": relation + "header", "Target": "header1.xml"]), el("Relationship", ["Id": "rIdSettings1", "Type": relation + "settings", "Target": "settings.xml"])]
        relations.forEach { rels.rootElement()?.addChild($0) }
        try z.write(rels, "word/_rels/document.xml.rels")
        let types = try z.xml("[Content_Types].xml"), prefix = "application/vnd.openxmlformats-officedocument.wordprocessingml."
        for e in [el("Default", ["Extension": "png", "ContentType": "image/png"]), el("Override", ["PartName": "/word/header1.xml", "ContentType": prefix + "header+xml"]), el("Override", ["PartName": "/word/settings.xml", "ContentType": prefix + "settings+xml"])] { types.rootElement()?.addChild(e) }
        try z.write(types, "[Content_Types].xml")
        try z.save(to: docx)
    }

    /// APA tables: a rule above, below, and under the headings, none upright; the heading row repeats and no row breaks across pages.
    static func format(_ t: XMLElement) throws {
        let rows = try all(t, "w:tr"), full = 9360.0, pad = 60.0
        guard let first = rows.first, let p = try all(first, "w:tc/w:p").first else { return }
        let unit = try style(of: p).hasPrefix("Wide") ? 88.0 : 106.0                             // twips for one character at 8 and 10 points
        func width(_ s: String) -> Double { Double(s.count) + 0.5 * Double(s.filter { $0.isUppercase || $0 == "Δ" }.count) }
        let cells = try rows.map { r in try all(r, "w:tc") }, n = cells[0].count
        guard cells.allSatisfy({ $0.count == n }) else { throw ManuscriptError("Word 表格的欄數不一致") }
        var natural = [Double](repeating: 0, count: n), least = natural
        for r in cells { for (j, c) in r.enumerated() { for q in try all(c, "w:p") {
            let s = text(q)
            natural[j] = max(natural[j], width(s)); least[j] = max(least[j], s.split(separator: " ").map { width(String($0)) }.max() ?? 0)
        } } }
        natural = natural.map { $0 * unit + 2 * pad }; least = least.map { $0 * unit + 2 * pad }
        let sn = natural.reduce(0, +), sl = least.reduce(0, +)
        let widths = natural.indices.map { j -> Int in
            let w: Double
            if sn <= full { w = natural[j] * full / sn } else if sl < full {
                let share: Double = (full - sl) / (sn - sl)
                w = least[j] + (natural[j] - least[j]) * share
            } else { w = least[j] * full / sl }
            return Int(w.rounded(.down))
        }
        func rule(_ side: String) -> XMLElement { el("w:\(side)", ["w:val": "single", "w:sz": "8", "w:space": "0", "w:color": "auto"]) }
        func dxa(_ name: String, _ v: Int) -> XMLElement { el(name, ["w:w": String(v), "w:type": "dxa"]) }
        for old in try all(t, "w:tblPr") { old.detach() }
        t.insertChild(el("w:tblPr", [:], [dxa("w:tblW", widths.reduce(0, +)), el("w:tblBorders", [:], [rule("top"), rule("bottom")]), el("w:tblLayout", ["w:type": "fixed"]), el("w:tblCellMar", [:], [dxa("w:left", Int(pad)), dxa("w:right", Int(pad))])]), at: 0)
        for (g, v) in zip(try all(t, "w:tblGrid/w:gridCol"), widths) { g.removeAttribute(forName: "w:w"); g.addAttribute(XMLNode.attribute(withName: "w:w", stringValue: String(v)) as! XMLNode) }
        for (i, r) in rows.enumerated() {
            for (j, c) in cells[i].enumerated() {
                for old in try all(c, "w:tcPr") { old.detach() }
                c.insertChild(el("w:tcPr", [:], [dxa("w:tcW", widths[j])] + (i == 0 ? [el("w:tcBorders", [:], [rule("bottom")]), el("w:vAlign", ["w:val": "bottom"])] : [])), at: 0)
            }
            for old in try all(r, "w:trPr") { old.detach() }
            r.insertChild(el("w:trPr", [:], [el("w:cantSplit")] + (i == 0 ? [el("w:tblHeader")] : [])), at: 0)
        }
    }
}
