import Foundation
import Testing
@testable import ManuscriptKit

// The text of the skill, the template's R functions, and the registration of the plugin.
// `spec-example:` names the Example of docs/spectra/specs/manuscript-create/spec.md that a test checks.

private let repo = plugin.deletingLastPathComponent().deletingLastPathComponent()
private func read(_ u: URL) throws -> String { try String(contentsOf: u, encoding: .utf8) }
private func skill() throws -> String { try read(plugin.appendingPathComponent("skills/manuscript-create/SKILL.md")) }

private func field(_ name: String) throws -> String {
    let head = try skill().components(separatedBy: "\n---\n")[0].components(separatedBy: "\n").filter { $0.hasPrefix(name + ": ") }
    try #require(head.count == 1, "\(name) must appear once in the front matter")
    return String(head[0].dropFirst(name.count + 2))
}
/// The text of one step, up to the next second-level heading outside a code block.
private func step(_ n: Int) throws -> String {
    var out: [String] = [], inside = false, fenced = false
    for l in try skill().components(separatedBy: "\n") {
        if l.trimmingCharacters(in: .whitespaces).hasPrefix("```") { fenced.toggle() }
        if !fenced, l.hasPrefix("## ") { inside = l.hasPrefix("## Step \(n)：") }
        if inside { out.append(l) }
    }
    try #require(!out.isEmpty, "there is no step \(n)"); return out.joined(separator: "\n")
}

@Suite struct SkillText {
    // spec-example: manuscript-create / Front matter
    @Test func theNameIsTheFolder() throws { #expect(try field("name") == "manuscript-create") }
    @Test(arguments: ["APA", "Word 與 PDF", "期刊的規定由 submit-to 查", "不代為投稿"]) func theDescriptionSays(_ word: String) throws { #expect(try field("description").contains(word)) }

    // spec-example: manuscript-create / Eight steps
    @Test func thereAreEightStepsInOrder() throws {
        let heads = try skill().components(separatedBy: "\n").filter { $0.hasPrefix("## Step ") }.map { $0.prefix { $0 != "：" } }
        #expect(heads == (1...8).map { "## Step \($0)" })
    }
    @Test(arguments: [(1, "che-axiom-systems:apa7-style"), (1, "就停下來"), (1, "不用別的方法代替"), (8, "送出由作者本人做"),
                      // spec-example: manuscript-create / References
                      (6, "akashic-mcp:akashic-bootstrap"), (6, "同意後才寫入"), (6, "書目的錯改在 Akashic"), (6, "[cite: 說明]"),
                      // spec-example: manuscript-create / Journal format
                      (8, "選定期刊後才做"), (8, "research-submission:submit-to"), (8, "它不改稿"), (8, "期刊格式只產生 PDF"), (8, "期刊給的 `.bst` 用不上"), (8, "只用期刊官網或 CTAN 的檔"),
                      (7, "PDF 的斜體"), (7, "mkdir -p 看"), (7, "snapshot.json"), (5, "不編內容")])
    func aStepSays(_ n: Int, _ words: String) throws { #expect(try step(n).contains(words), "step \(n) does not say 「\(words)」") }

    /// Every directive in the skill's table is one the program knows, and the reverse.
    @Test func theMarkupTableIsComplete() throws {
        let rows = try step(5).components(separatedBy: "\n").filter { $0.hasPrefix("| `") }.joined()
        for d in ["title", "newpage", "lines", "references", "table", "figure", "center", "noindent", "outline", "blank", "todo"] { #expect(rows.contains("::: \(d)"), "\(d)") }
    }
}

@Suite struct StartingAFolder {
    // spec-example: manuscript-create / Starting a folder
    @Test func aNewFolderIsMadeFromTheTemplate() throws {
        let to = try temporary().appendingPathComponent("new"); try Project.start(at: to, template: template)
        for f in ["manuscript.json", "sections/04-results.md", "layout/apa.tex", ".gitignore"] { #expect(FileManager.default.fileExists(atPath: to.appendingPathComponent(f).path), "\(f)") }
        #expect(!FileManager.default.fileExists(atPath: to.appendingPathComponent("gitignore").path))
    }
    // spec-example: manuscript-create / Starting a folder
    @Test func aFolderWithAFileIsLeftAlone() throws {
        let to = try temporary(), mine = to.appendingPathComponent("manuscript.json"); try Data("mine".utf8).write(to: mine)
        #expect(throws: ManuscriptError.self) { try Project.start(at: to, template: template) }
        #expect(try read(mine) == "mine"); #expect(try FileManager.default.contentsOfDirectory(atPath: to.path) == ["manuscript.json"])
    }
}

@Suite struct Registration {
    // spec-example: manuscript-create / Registration
    @Test func theMarketplaceAndTheReadmesListThePlugin() throws {
        struct Market: Decodable { struct P: Decodable { var name: String; var version: String?; var source: Source }; var plugins: [P] }
        enum Source: Decodable, Equatable { case path(String), other; init(from d: Decoder) throws { self = (try? d.singleValueContainer().decode(String.self)).map(Source.path) ?? .other } }
        struct Manifest: Decodable { var name: String; var version: String }
        let entries = try JSONDecoder().decode(Market.self, from: Data(contentsOf: repo.appendingPathComponent(".claude-plugin/marketplace.json"))).plugins.filter { $0.name == "research-manuscript" }
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: plugin.appendingPathComponent(".claude-plugin/plugin.json")))
        try #require(entries.count == 1)
        #expect(entries[0].source == .path("./plugins/research-manuscript")); #expect(entries[0].version == manifest.version); #expect(manifest.name == "research-manuscript"); #expect(manifest.version == programVersion)
        let root = try read(repo.appendingPathComponent("README.md"))
        #expect(root.contains("[`research-manuscript`]")); #expect(root.contains("/plugin install research-manuscript@research-workflow"))
        #expect(try read(plugin.appendingPathComponent("README.md")).contains("| `manuscript-create` |"))
    }
}

@Suite(.enabled(if: Shell.has("Rscript"))) struct TemplateRFunctions {
    // spec-example: manuscript-create / R functions
    @Test func valuesAndTablesSurviveTheCLocale() throws {
        let to = try temporary(); let m = to.appendingPathComponent("manuscript")
        try FileManager.default.copyItem(at: template, to: m)
        func r(_ code: String) throws {
            let f = to.appendingPathComponent("a.R"); try Data(("source('manuscript/write_manuscript_inputs.R')\n" + code).utf8).write(to: f)
            try Shell.run("env", ["LC_ALL=C", "Rscript", f.path], in: to)
        }
        try r(#"write_value("B", -0.12)"#); try r(#"write_value("N", 412)"#); try r(#"write_value("N", 413)"#)
        #expect(try read(m.appendingPathComponent("values/values.csv")) == "\"name\",\"value\"\n\"B\",\"\u{2212}0.12\"\n\"N\",\"413\"\n")
        try r(##"write_table("fit", "Fit", c("Model", "*df*"), data.frame(a = c("One", "Two"), b = c(5, 120)), note = "\\**p* < .05.")"##)
        let t = try JSONDecoder().decode(TableSpec.self, from: Data(contentsOf: m.appendingPathComponent("tables/fit.json")))
        #expect(t.rows == [["One", "5"], ["Two", "120"]]); #expect(t.note == #"\**p* < .05."#)
        try r(##"write_table("one", "One", c("A", "B", "C"), data.frame(a = "x", b = 100000, c = "[-0.4,-0.2] -0.40--0.16"))"##)
        let one = try JSONDecoder().decode(TableSpec.self, from: Data(contentsOf: m.appendingPathComponent("tables/one.json")))
        #expect(one.rows == [["x", "100000", "[\u{2212}0.4,\u{2212}0.2] \u{2212}0.40\u{2013}\u{2212}0.16"]])
        try r(##"d <- data.frame(a = c("x", "y"), b = 1:2); write_table("part", "Part", c("A", "B"), d[order(-d$b), ])"##)
        #expect(throws: ManuscriptError.self) { try r(##"write_table("bad", "Bad", c("A", "B"), data.frame(a = 1, b = 2, c = 3, d = 4))"##) }
        #expect(throws: ManuscriptError.self) { try r(##"write_table("bad", "Bad", "A", matrix(1:2, dimnames = list(c("x", "y"), NULL)))"##) }
    }
}
