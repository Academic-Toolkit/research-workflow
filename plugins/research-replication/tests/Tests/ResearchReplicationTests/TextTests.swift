// 檢查 skill 與說明的文字（capability paper-replicate、paper-error-check）。
//
// skill 是給模型照著做的文字，這些測試只看規定的字句在不在、在不在該在的段落。一句話可以有那些字卻說相反的意思，
// 所以意思對不對仍要由人讀。

import Foundation
import ReplicationKit
import Testing

/// 二級標題 → 那一節的內容。程式碼區塊裡的 # 不算標題。
func sections(_ text: String) -> [(heading: String, body: String)] {
    var out: [(heading: String, body: String)] = [], fenced = false
    for line in text.components(separatedBy: "\n") {
        if line.hasPrefix("```") { fenced.toggle() }
        if !fenced, line.hasPrefix("## ") { out.append((String(line.dropFirst(3)), "")) }
        else if !out.isEmpty { out[out.count - 1].body += line + "\n" }
    }
    return out
}

func section(_ heading: String, of text: String) throws -> String {
    try #require(sections(text).first { $0.heading.contains(heading) }, "沒有「\(heading)」這一節").body
}

/// front matter 裡一個欄位的值。
func field(_ name: String, of text: String) throws -> String {
    let parts = text.components(separatedBy: "\n---\n")
    try #require(text.hasPrefix("---\n") && parts.count > 1)
    let line = try #require(parts[0].components(separatedBy: "\n").first { $0.hasPrefix(name + ":") })
    return line.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces)
}

/// plugin 裡所有的文字檔，不含建置的產物。
func textFiles() throws -> [(path: String, text: String)] {
    let found = try #require(FileManager.default.enumerator(atPath: plugin.path)?.allObjects as? [String])
    return found.filter { !$0.contains(".build/") }.compactMap { path in
        (try? read(path)).map { (path, $0) }
    }
}

@Suite("paper-replicate")
struct PaperReplicateTests {
    let skill = try! read("skills/paper-replicate/SKILL.md")

    @Test("front matter：名稱，以及什麼時候用、什麼時候不用")
    func frontMatter() throws {
        #expect(try field("name", of: skill) == "paper-replicate")
        let description = try field("description", of: skill)
        for word in ["重現", "replicate", "模擬", "門檻", "paper-error-check", "不使用"] { #expect(description.contains(word), "\(word)") }
    }

    @Test("九個步驟依序都在")
    func steps() {
        let expected = ["做得成", "寫規格", "依公式實作", "跑之前訂好門檻", "跑模擬", "作者的程式對照", "逐格判定", "整理發現", "結束前的檢查"]
        let headings = sections(skill).map(\.heading).filter { $0.first?.isNumber == true }
        #expect(headings.count == 9)
        for (i, pair) in zip(headings, expected).enumerated() {
            #expect(pair.0.hasPrefix("\(i + 1). ") && pair.0.contains(pair.1), "\(pair)")
        }
    }

    @Test("門檻在正式模擬之前 commit；事後訂的要標 afterRun；不為了通過而改")
    func margins() throws {
        let four = try section("4. ", of: skill)
        for word in ["在正式模擬之前 commit", "afterRun", "1.645", "我們要跑幾次", "3 倍", "10^(−2d)/12", "試跑估", "squash", "references/chance.R"] { #expect(four.contains(word), "\(word)") }
        #expect(try section("7. ", of: skill).contains("不要為了讓格子通過而改門檻、換種子或挑重複"))
    }

    @Test("沒有別的 repo 也能用：附的檔案都在，專案自己的規則優先，先問放在哪裡")
    func standalone() throws {
        let start = try section("開始之前", of: skill)
        for word in ["docs/method.md", "references/method.md", "templates/paper.json", "templates/SPEC.md", "先問使用者"] {
            #expect(start.contains(word), "\(word)")
        }
        let seven = try section("7. ", of: skill)
        #expect(seven.contains("${CLAUDE_PLUGIN_ROOT}/scripts/replication") && seven.contains("references/discrepancies.md"))
        for file in ["references/method.md", "references/discrepancies.md", "templates/paper.json", "templates/SPEC.md"] {
            #expect(throws: Never.self, "\(file)") { try read("skills/paper-replicate/\(file)") }
        }
    }

    @Test("信與 issue 只擬稿，不自己聯絡作者")
    func drafts() throws {
        #expect(try section("8. ", of: skill).contains("先擬稿給使用者看"))
        #expect(try section("9. ", of: skill).contains("沒有聯絡作者"))
    }
}

@Suite("兩個 skill 都要做到的事")
struct BothSkillsTests {
    @Test("沒有 TaskCreate 時有替代的做法", arguments: ["paper-replicate", "paper-error-check"])
    func withoutTaskTools(name: String) throws {
        #expect(try read("skills/\(name)/SKILL.md").contains(/用 TaskCreate[^\n]*沒有這類工具時/))
    }
}

@Suite("判定規則")
struct MethodTests {
    let method = try! read("skills/paper-replicate/references/method.md")

    @Test("四個層級、四種判定、R 的寫法都有")
    func terms() {
        for word in ["1 公式", "2 同資料對照", "3 表格", "4 結論", "一致", "差距微小", "精度不足", "不一致", "write.csv", "row.names = FALSE"] {
            #expect(method.contains(word), "\(word)")
        }
    }

    /// 期望值是把兩邊可能的次數一一列出，乘上二項分配的機率，用判定工具逐一判定再加總。
    @Test("chance.R 和判定工具用同一條規則", .enabled(if: find("Rscript") != nil), arguments: [(0.01, 0.03), (0.05, 0.05)])
    func chance(p: Double, width: Double) throws {
        func probability(_ x: Int, of n: Int) -> Double {
            exp(lgamma(Double(n + 1)) - lgamma(Double(x + 1)) - lgamma(Double(n - x + 1)) + Double(x) * log(p) + Double(n - x) * log(1 - p))
        }
        let margin = Margin(label: "x", absolute: width, relative: nil, basis: "x")
        var expected = 0.0
        for x in 0...40 {
            for y in 0...120 {
                let cell = Cell(table: "1", cell: "a", metric: "m", kind: .proportion, paper: Double(x) / 200, digits: 3,
                                paperReps: 200, ours: Double(y) / 1000, reps: 1000)
                if Comparison(cell, margin: margin, critical: .infinity).verdict == .consistent {
                    expected += probability(x, of: 200) * probability(y, of: 1000)
                }
            }
        }
        let code = "set.seed(1); source('references/chance.R'); cat(chance(\(p), 200, 1000, 3, \(width)))"
        let r = try run(#require(find("Rscript")), ["--vanilla", "-e", code], environment: ProcessInfo.processInfo.environment,
                        in: plugin.appendingPathComponent("skills/paper-replicate"))
        let found = try #require(Double(r.out), "\(r)")
        #expect(abs(found - expected) < 0.01 && expected > 0.1 && expected < 0.99, "R \(found)，工具 \(expected)")
    }

    @Test("欄位說明和工具讀的欄名相同")
    func columns() throws {
        let source = try read("ReplicationKit/Sources/ReplicationKit/Files.swift")
        let header = try #require(source.firstMatch(of: /header = "([a-z_,]+)"/)?.1)
        #expect(method.contains(String(header)))
        for name in header.split(separator: ",") { #expect(method.contains("`\(name)`"), "\(name)") }
    }

    /// 工具讀不讀得進範本，由 ReplicationKit 的測試檢查。
    @Test("範本和示範的欄名相同")
    func template() throws {
        let object = try #require(JSONSerialization.jsonObject(with: Data(read("skills/paper-replicate/templates/paper.json").utf8)) as? [String: Any])
        let example = try #require(JSONSerialization.jsonObject(with: Data(read("examples/fictional-paper/paper.json").utf8)) as? [String: Any])
        #expect(Set(object.keys) == Set(example.keys))
    }
}

@Suite("paper-error-check")
struct PaperErrorCheckTests {
    let skill = try! read("skills/paper-error-check/SKILL.md")

    @Test("模擬結果和論文完全相同時，先懷疑自己的程式")
    func exactMatch() throws {
        #expect(try section("最常說過頭", of: skill).contains("完全一樣"))
    }

    @Test("front matter：名稱，以及什麼時候用、什麼時候不用")
    func frontMatter() throws {
        #expect(try field("name", of: skill) == "paper-error-check")
        let description = try field("description", of: skill)
        for word in ["論文", "有錯", "寄信", "issue", "paper-replicate", "不使用"] { #expect(description.contains(word), "\(word)") }
    }

    @Test("五個步驟依序都在")
    func steps() throws {
        let body = try section("五步", of: skill)
        let steps = body.matches(of: /(?m)^(\d)\. \*\*(.+?)。?\*\*/).map { ("\($0.1)", "\($0.2)") }
        #expect(steps.map(\.0) == ["1", "2", "3", "4", "5"])
        #expect(steps.map(\.1) == ["找到原文", "另外算一次", "替作者找最合理的解釋", "問影響到哪裡", "改寫成證據撐得住的句子"])
    }

    @Test("結論只有四種；分不出來時選只是推論")
    func conclusions() throws {
        let body = try section("四種", of: skill)
        let rows = body.components(separatedBy: "\n").filter { $0.hasPrefix("| ") }.dropFirst().map { $0.split(separator: "|")[0].trimmingCharacters(in: .whitespaces) }
        #expect(rows == ["確認", "部分成立", "只是推論", "推翻"])
        #expect(body.contains("不要另外發明等級") && body.contains("給「只是推論」"))
    }

    @Test("每一條寫六項；不自己聯絡作者")
    func output() throws {
        let body = try section("輸出", of: skill)
        for word in ["編號與結論：", "原文在哪裡：", "白話說明：", "影響：", "證據：", "不能說的部分："] { #expect(body.contains(word), "\(word)") }
        #expect(try section("結束前的檢查", of: skill).contains("沒有自己聯絡作者"))
    }
}

@Suite("整個 plugin 的文字")
struct WholePluginTests {
    @Test("沒有家目錄的路徑，DOI 都是虛構的")
    func privateOrReal() throws {
        let files = try textFiles()
        #expect(files.count > 15)
        for (path, text) in files {
            #expect(!text.contains(/\/(Users|home)\/[a-z]/), "\(path)")
            for match in text.matches(of: /\b10\.\d{4,9}\/[^\s"`）)]+/) { #expect(match.0.hasPrefix("10.0000/"), "\(path)：\(match.0)") }
        }
    }

    @Test("SKILL.md 連到的檔案都存在")
    func links() throws {
        for skill in ["paper-replicate", "paper-error-check"] {
            for match in try read("skills/\(skill)/SKILL.md").matches(of: /\]\(([^)#:]+)\)/) {
                #expect(FileManager.default.fileExists(atPath: plugin.appendingPathComponent("skills/\(skill)/\(match.1)").path), "\(match.1)")
            }
        }
    }
}

@Suite("登記")
struct RegistrationTests {
    @Test("plugin.json 與 marketplace 的條目相符")
    func marketplace() throws {
        func object(_ path: String, in folder: URL) throws -> [String: Any] {
            try #require(JSONSerialization.jsonObject(with: Data(read(path, in: folder).utf8)) as? [String: Any])
        }
        let manifest = try object(".claude-plugin/plugin.json", in: plugin)
        let entries = try #require(object(".claude-plugin/marketplace.json", in: repository)["plugins"] as? [[String: Any]])
        let entry = try #require(entries.first { $0["name"] as? String == "research-replication" })
        #expect(manifest["name"] as? String == "research-replication" && manifest["license"] as? String == "MIT")
        #expect(entry["source"] as? String == "./plugins/research-replication")
        #expect(entry["version"] as? String == manifest["version"] as? String)
    }

    @Test("README 列出這個 plugin，並說明每個系統怎麼取得工具")
    func readme() throws {
        let text = try read("README.md", in: repository)
        #expect(text.contains("](plugins/research-replication) |") && text.contains("/plugin install research-replication@research-workflow"))
        let own = try read("README.md")
        for word in ["| macOS", "| Linux", "| Windows", "沒有在 Windows 上測過", "swift.org/install"] { #expect(own.contains(word), "\(word)") }
    }
}
