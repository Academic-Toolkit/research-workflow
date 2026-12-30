import Foundation

public struct Project {
    public let folder: URL
    public let format: String
    public init(folder: URL, format: String = "apa") { self.folder = folder.standardizedFileURL; self.format = format }

    /// Where a build works until everything has succeeded, so that a failed one leaves the last good files alone.
    private var stage: URL?

    public var build: URL { stage ?? folder.appendingPathComponent(format == "apa" ? "build" : "build-\(format)") }
    public var library: URL { folder.appendingPathComponent("references/akashic.bib") }
    public var pdf: URL { build.appendingPathComponent("manuscript.pdf") }
    public var docx: URL { build.appendingPathComponent("manuscript.docx") }
    public var snapshotFile: URL { build.appendingPathComponent("snapshot.json") }
    var recordFile: URL { build.appendingPathComponent("record.json") }
    var nextRecord: URL { build.appendingPathComponent("record.next.json") }

    public func parse() throws -> Manuscript { try SourceParser(folder: folder).parse(format: format) }

    public static func require(_ names: [String]) throws {
        let missing = Shell.tools.filter { names.contains($0.name) && !Shell.has($0.name) }
        if !missing.isEmpty { throw ManuscriptError("缺少工具，先安裝再繼續：\n" + missing.map { "  \($0.name)（\($0.use)）：\($0.source)" }.joined(separator: "\n")) }
    }

    /// Export the records that any format cites from the Akashic library, as they are.
    public func exportReferences() throws -> [String] {
        try Self.require(["akashic"])
        let formats = try SourceParser.loadConfig(folder).formats.keys.sorted()
        let keys = Set(try formats.flatMap { try Project(folder: folder, format: $0).parse().citedKeys }).sorted()
        guard !keys.isEmpty else { throw ManuscriptError("正文還沒有任何引用") }
        let fresh = library.appendingPathExtension("new")
        try FileManager.default.createDirectory(at: library.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fresh) }
        try Shell.run("akashic", ["export-bib", "--citekeys", keys.joined(separator: ","), "--output", fresh.path])
        let text = try String(contentsOf: fresh, encoding: .utf8), got = Set(try Bibliography.parse(text).map(\.key))
        let absent = keys.filter { !got.contains($0) }
        guard absent.isEmpty else { throw ManuscriptError("Akashic 沒有這幾筆，先收進去：\(absent.joined(separator: "、"))") }
        try Data(text.utf8).write(to: library)
        return keys
    }

    func references(_ m: Manuscript) throws -> [BibEntry] {
        let keys = m.citedKeys
        if keys.isEmpty { return [] }
        guard let text = try? String(contentsOf: library, encoding: .utf8) else { throw ManuscriptError("沒有 references/akashic.bib，先跑 research-manuscript references") }
        let entries = try Bibliography.parse(text), have = Set(entries.map(\.key))
        let missing = keys.filter { !have.contains($0) }
        if !missing.isEmpty { throw ManuscriptError("書目沒有正文引用的這幾筆，重跑 research-manuscript references：\(missing.joined(separator: "、"))") }
        return try Bibliography.prepare(entries.filter { keys.contains($0.key) }, protectedWords: m.config.protectedWords)      // another format can cite more
    }

    public struct Report: Sendable { public var manuscript: Manuscript; public var pages: Int; public var warnings: [String]; public var wrote: [URL] }

    /// One reading of the source, two files. A journal format gets the PDF only: macdoc sets citations in APA style alone.
    public func buildAll() throws -> Report {
        let fm = FileManager.default, final = build
        let edited = BuildRecord.edited(self)
        guard edited.isEmpty else {
            let names = "\(final.lastPathComponent)/ 的 \(edited.joined(separator: "、"))"
            throw ManuscriptError(BuildRecord.read(recordFile) == nil ? "\(names) 沒有產生紀錄（record.json），看不出有沒有人改過。不需要就刪掉，需要就先搬走，再重跑" : "\(names) 在產生之後被改過，重跑會蓋掉。先把它搬到別的地方，再用 compare 看改了哪裡")
        }
        // A build that was killed leaves its folder.
        for old in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where old.lastPathComponent.range(of: #"^\.build.*-[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$"#, options: .regularExpression) != nil {
            if let d = try? old.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, Date().timeIntervalSince(d) > 3600 { try? fm.removeItem(at: old) }
        }
        var work = self
        let stage = folder.appendingPathComponent(".\(final.lastPathComponent)-\(UUID().uuidString)")
        work.stage = stage
        defer { try? fm.removeItem(at: stage) }
        var report = try work.write()
        try fm.createDirectory(at: final, withIntermediateDirectories: true)
        // Only the files made here are replaced; whatever else the user keeps in the folder stays.
        // Until the last one is in place, `nextRecord` says that the new ones are ours, so a build stopped halfway can run again.
        try? fm.removeItem(at: nextRecord); try fm.copyItem(at: work.recordFile, to: nextRecord)
        defer { try? fm.removeItem(at: nextRecord) }
        for f in try fm.contentsOfDirectory(atPath: stage.path).sorted(by: { ($0 == "record.json" ? 1 : 0, $0) < ($1 == "record.json" ? 1 : 0, $1) }) {
            let to = final.appendingPathComponent(f)
            do {
                if fm.fileExists(atPath: to.path) { try fm.removeItem(at: to) }
                try fm.moveItem(at: stage.appendingPathComponent(f), to: to)
            } catch { throw ManuscriptError("放不進 \(final.lastPathComponent)/\(f)，可能有另一個 build 同時在跑；等它結束再重跑一次") }
        }
        report.wrote = report.wrote.map { final.appendingPathComponent($0.lastPathComponent) }
        return report
    }

    private func write() throws -> Report {
        try Self.require(["xelatex", "biber", "pdfinfo"] + (format == "apa" ? ["macdoc", "unzip", "zip"] : []))
        // The state of the source before it is read. A build takes half a minute, and a file saved meanwhile would be in one output and not in the other.
        let before = BuildRecord.inputs(self, try parse()).merging(BuildRecord.layouts(self)) { a, _ in a }
        let m = try parse(), entries = try references(m)
        guard m.citedKeys.isEmpty || m.blocks.contains(.references) else { throw ManuscriptError("有引用，但稿件裡沒有 ::: references") }
        try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
        var wrote = [pdf], warnings: [String] = [], rank: [String: Int] = [:]
        let bib = build.appendingPathComponent("references.bib")
        try Data(Bibliography.write(entries).utf8).write(to: bib)
        if format == "apa" {
            let refs = try wordReferences(entries, bib)
            rank = Dictionary(uniqueKeysWithValues: refs.sorted().enumerated().map { ($1.key, $0) })
            var word = WordRenderer(references: refs, runningHead: m.config.runningHead)
            guard let styles = try? String(contentsOf: folder.appendingPathComponent("layout/styles.xml"), encoding: .utf8) else { throw ManuscriptError("讀不到 layout/styles.xml") }
            try word.render(m.blocks, stylesXML: styles.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined())
            let script = build.appendingPathComponent("manuscript.mdocx.swift")
            try Data((word.script.joined(separator: "\n") + "\n").utf8).write(to: script)
            try Shell.run("macdoc", ["word", "render", script.path, "--to-docx", docx.path, "--force"])
            try DocxPatcher.patch(docx, renderer: word, runningHead: m.config.runningHead)
            let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try e.encode(word.snapshot).write(to: snapshotFile)
            wrote.append(docx)
        }
        warnings += try latex(m, rank)
        let pages = Int(try Shell.run("pdfinfo", [pdf.path]).text.split(separator: "\n").first { $0.hasPrefix("Pages:") }?.split(separator: " ").last.map(String.init) ?? "") ?? 0
        let outputs = Dictionary(uniqueKeysWithValues: (wrote + (format == "apa" ? [snapshotFile] : [])).map { ($0.lastPathComponent, Digest.of($0)) })
        let inputs = BuildRecord.inputs(self, m).merging(BuildRecord.loaded(self)) { a, _ in a }, moved = inputs.filter { before[$0.key] != $0.value }.keys.sorted()
        guard moved.isEmpty else { throw ManuscriptError("產生的時候原稿被改了（\(moved.joined(separator: "、"))），再跑一次 build") }
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try e.encode(BuildRecord(inputs: inputs, outputs: outputs)).write(to: recordFile)
        return Report(manuscript: m, pages: pages, warnings: warnings, wrote: wrote)
    }

    /// The reference list of the Word file: macdoc's, with the corrections of references/word.json.
    func wordReferences(_ entries: [BibEntry], _ bib: URL) throws -> [RenderedReference] {
        let file = folder.appendingPathComponent("references/word.json")
        var corrections: [String: MacdocReferences.Correction] = [:]
        if let d = try? Data(contentsOf: file) { do { corrections = try JSONDecoder().decode([String: MacdocReferences.Correction].self, from: d) } catch { throw ManuscriptError("references/word.json 的格式不對：\(error)") } }
        return entries.isEmpty ? [] : try MacdocReferences.decode(Shell.run("macdoc", ["bib", "to-json", bib.path]).out, entries: entries, corrections: corrections)
    }

    /// One name for each picture; two figures can show the same one.
    static func imageNames(_ blocks: [Block]) -> [URL: String] {
        var names: [URL: String] = [:]
        for case .figure(let f) in blocks where names[f.image] == nil { names[f.image] = "figure\(names.count + 1).png" }
        return names
    }

    func latex(_ m: Manuscript, _ rank: [String: Int]) throws -> [String] {
        let layout = m.config.formats[format]!.layout
        guard let source = try? Data(contentsOf: folder.appendingPathComponent(layout)) else { throw ManuscriptError("讀不到版面檔 \(layout)") }
        try source.write(to: build.appendingPathComponent("manuscript.tex"))
        let names = Self.imageNames(m.blocks)
        for (image, n) in names { try Data(contentsOf: image).write(to: build.appendingPathComponent(n)) }
        try Data(LatexRenderer.meta(m.config).utf8).write(to: build.appendingPathComponent("meta.tex"))
        try Data(LatexRenderer.body(m.blocks, imageNames: names, rank: rank).utf8).write(to: build.appendingPathComponent("body.tex"))
        let run = { _ = try Shell.run("xelatex", ["-interaction=nonstopmode", "-halt-on-error", "-no-shell-escape", "-recorder", "manuscript.tex"], in: build, environment: ["max_print_line": "10000", "openin_any": "p", "openout_any": "p", "TEXINPUTS": "../layout:"]) }
        try run()
        if !m.citedKeys.isEmpty { try Shell.run("biber", ["manuscript"], in: build) }
        try run(); try run()
        let log = String(decoding: (try? Data(contentsOf: build.appendingPathComponent("manuscript.log"))) ?? Data(), as: UTF8.self)
        let lines = log.split(separator: "\n").map(String.init)
        // A character the font does not have is dropped without an error: a minus sign that goes turns −.16 into .16.
        let lost = lines.filter { $0.lowercased().contains("missing character") }
        guard lost.isEmpty else { throw ManuscriptError("PDF 有字型印不出的字元：\n" + Set(lost).sorted().prefix(5).joined(separator: "\n")) }
        let undefined = lines.filter { $0.contains("undefined") && $0.contains("Warning") && !$0.contains("Font Warning") }
        guard undefined.isEmpty else { throw ManuscriptError("PDF 有對不上的引用或標籤：\n" + undefined.prefix(5).joined(separator: "\n")) }
        // What is taller than the page is cut off at its foot.
        let cut = lines.filter { l in
            if l.contains("Float too large") { return true }
            guard l.hasPrefix("Overfull \\vbox"), let a = l.range(of: "("), let b = l.range(of: "pt too high") else { return false }
            return (Double(l[a.upperBound..<b.lowerBound]) ?? 0) > 5
        }
        guard cut.isEmpty else { throw ManuscriptError("有表或圖比一頁還高，PDF 會印不完；把它拆成兩張：\n" + cut.prefix(5).joined(separator: "\n")) }
        return lines.filter { $0.hasPrefix("Overfull") }.map { "PDF 有內容超出版面：\($0)" }
    }
}
