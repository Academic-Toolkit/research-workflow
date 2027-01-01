import Foundation
import Testing
@testable import ReplicationKit

@Suite("別的程式存的 comparison.csv")
struct OtherWritersTests {
    static let row = "1,n=20,coverage,proportion,0.95,3,100000,0.951,,100000"

    @Test("讀得進 R 的 write.csv：欄名有引號、缺值是 NA、100000 寫成 1e+05")
    func writtenByR() throws {
        let header = "\"" + Cell.header.replacingOccurrences(of: ",", with: "\",\"") + "\""
        let text = header + "\n\"1\",\"n=20\",\"coverage\",\"proportion\",0.95,3,1e+05,0.951,NA,1e+05\n"
        #expect(try Cell.read(text) == Cell.read(Cell.header + "\n" + Self.row + "\n"))
    }

    @Test("讀得進 Windows 的換行與開頭的 BOM")
    func writtenOnWindows() throws {
        let text = "\u{FEFF}" + Cell.header + "\r\n" + Self.row + "\r\n"
        #expect(try Cell.read(text) == Cell.read(Cell.header + "\n" + Self.row + "\n"))
    }

    @Test("次數要是正整數，錯的列要指出第幾行", arguments: ["1.5", "0", "-3", "NA", "1e99", ""])
    func badCount(_ count: String) {
        let text = Cell.header + "\n1,n=20,coverage,proportion,0.95,3,\(count),0.951,,1000\n"
        #expect { try Cell.read(text) } throws: { "\($0)".contains("第 2 行") }
    }

    @Test("只有 mcse 可以是 NA")
    func missingNumber() {
        let text = Cell.header + "\n1,n=20,coverage,proportion,NA,3,1000,0.951,,1000\n"
        #expect { try Cell.read(text) } throws: { "\($0)".contains("第 2 行") }
    }

    @Test("沒有模擬誤差的格子，次數可以留空白或寫 NA；其他種類不行", arguments: ["", "NA", "1"])
    func exactNeedsNoCounts(_ count: String) throws {
        #expect(try Cell.read(Cell.header + "\n1,a,power,exact,0.80,2,\(count),0.801,,\(count)\n").count == 1)
    }

    @Test("行號照檔案算，空行也算一行")
    func lineNumber() {
        let text = Cell.header + "\n\n\n1,n=20,coverage,proportion,95,3,1000,0.951,,1000\n"
        #expect { try Cell.read(text) } throws: { "\($0)".contains("第 4 行") }
    }

    @Test("引號裡可以有換行，行號仍照檔案算")
    func newlineInField() throws {
        let text = Cell.header + "\n1,\"n = 20\n甲\",coverage,proportion,0.95,3,1000,0.951,,1000\n"
        let cells = try Cell.read(text)
        #expect(cells.first?.cell == "n = 20\n甲")
        #expect(try Cell.read(Cell.csv(cells)) == cells)
        #expect { try Cell.read(text + "1,b,coverage,proportion,95,3,1000,0.951,,1000\n") } throws: { "\($0)".contains("第 4 行") }
    }

    @Test("引號沒有關就報錯")
    func openQuote() {
        let text = Cell.header + "\n" + Self.row.dropLast(6) + "\"100000\n"
        #expect { try Cell.read(text) } throws: { "\($0)".contains("第 2 行") && "\($0)".contains("引號") }
    }

    @Test("同一格出現兩次就報錯，說出是哪兩行")
    func duplicate() {
        let text = Cell.header + "\n" + Self.row + "\n" + Self.row.replacingOccurrences(of: "0.951", with: "0.7") + "\n"
        #expect { try Cell.read(text) } throws: { "\($0)".contains("第 3 行") && "\($0)".contains("第 2 行") }
    }

    @Test("空的檔案要報錯，不當成沒有格子")
    func empty() {
        #expect { try Cell.read("") } throws: { "\($0)".contains("第 1 行") }
    }
}

@Suite("要產生哪些檔案")
struct WorkspaceTests {
    /// 用完就刪掉的資料夾。
    final class Folder {
        let url: URL
        init() throws {
            url = FileManager.default.temporaryDirectory.appendingPathComponent("replication-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        deinit { try? FileManager.default.removeItem(at: url) }

        @discardableResult
        func addPaper(_ name: String, edit: (inout [String: Any]) -> Void = { _ in }) throws -> URL {
            let paper = url.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: paper.appendingPathComponent("results"), withIntermediateDirectories: true)
            let info = PaperInfo.sample(metrics: ["coverage": Margin(label: "涵蓋率", absolute: 0.01, relative: nil, basis: "測試")])
            var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(info)) as? [String: Any])
            object["folder"] = name
            edit(&object)
            try JSONSerialization.data(withJSONObject: object).write(to: paper.appendingPathComponent("paper.json"))
            try (Cell.header + "\n" + OtherWritersTests.row + "\n")
                .write(to: paper.appendingPathComponent("results/comparison.csv"), atomically: true, encoding: .utf8)
            return paper
        }
    }

    @Test("給單篇的資料夾，只產生那一篇的報告")
    func singlePaper() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025")
        #expect(try Workspace.outputs(root: paper).keys.sorted() == ["results/agreement.md"])
        #expect(try Workspace.outputs(root: URL(fileURLWithPath: ".", relativeTo: URL(fileURLWithPath: paper.path, isDirectory: true))).keys.sorted() == ["results/agreement.md"])
    }

    @Test("單篇和整個 repo 產生的報告相同")
    func wholeRepository() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025")
        let all = try Workspace.outputs(root: folder.url)
        #expect(all.keys.sorted() == ["STATUS.md", "a-2025/results/agreement.md"])
        #expect(try all["a-2025/results/agreement.md"] == Workspace.outputs(root: paper)["results/agreement.md"])
    }

    @Test("找不到任何一篇就報錯，不寫出空白的總表")
    func emptyFolder() throws {
        let folder = try Folder()
        #expect { try Workspace.outputs(root: folder.url) } throws: { "\($0)".contains("找不到 paper.json") }
    }

    @Test("paper.json 少一欄時，說出是哪一欄")
    func missingField() throws {
        let folder = try Folder()
        try folder.addPaper("a-2025") { $0["metrics"] = ["coverage": ["label": "涵蓋率", "absolute": 0.01]] }
        #expect { try Workspace.outputs(root: folder.url) } throws: {
            "\($0)".contains("a-2025") && "\($0)".contains("metrics.coverage.basis")
        }
    }

    @Test("paper.json 填了不認得的值時，說出是哪一欄")
    func badValue() throws {
        let folder = try Folder()
        try folder.addPaper("a-2025") { $0["marginsSet"] = "before" }
        #expect { try Workspace.outputs(root: folder.url) } throws: { "\($0)".contains("marginsSet") }
    }

    @Test("門檻的值不合理或欄名拼錯，說出是哪一欄", arguments: [
        (#"{"label": "涵蓋率", "absolute": -0.02, "basis": "x"}"#, "metrics.coverage.absolute"),
        (#"{"label": "涵蓋率", "absolute": 0.02, "relative": 0, "basis": "x"}"#, "metrics.coverage.relative"),
        (#"{"label": "涵蓋率", "absolute": 0, "basis": "x"}"#, "metrics.coverage"),
        (#"{"label": "涵蓋率", "absolute": 0.02, "relatve": 0.05, "basis": "x"}"#, "relatve")
    ])
    func badMargin(json: String, named: String) throws {
        let folder = try Folder()
        let margin = try JSONSerialization.jsonObject(with: Data(json.utf8))
        try folder.addPaper("a-2025") { $0["metrics"] = ["coverage": margin] }
        #expect { try Workspace.outputs(root: folder.url) } throws: { "\($0)".contains(named) }
    }

    @Test("只用相對門檻時，絕對值可以是 0")
    func relativeOnly() throws {
        let folder = try Folder()
        try folder.addPaper("a-2025") { $0["metrics"] = ["coverage": ["label": "涵蓋率", "absolute": 0, "relative": 0.05, "basis": "x"]] }
        #expect(throws: Never.self) { try Workspace.outputs(root: folder.url) }
    }

    @Test("只有相對門檻而論文值是 0 時，說出是哪一格")
    func zeroMargin() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025") { $0["metrics"] = ["coverage": ["label": "涵蓋率", "absolute": 0, "relative": 0.05, "basis": "x"]] }
        try (Cell.header + "\n1,n = 7,coverage,proportion,0,3,1000,0,,1000\n")
            .write(to: paper.appendingPathComponent("results/comparison.csv"), atomically: true, encoding: .utf8)
        #expect { try Workspace.outputs(root: folder.url) } throws: { "\($0)".contains("metrics.coverage") && "\($0)".contains("n = 7") }
    }

    @Test("格名與說明有 | 或換行時，表格的欄數不變")
    func tableText() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025") {
            $0["topic"] = "|t| 檢定"
            $0["metrics"] = ["coverage": ["label": "P(|t| > 2)", "absolute": 0.01, "basis": "第一行\n第二行"]]
            $0["conclusions"] = [["claim": "|誤差| 很小", "holds": "yes", "evidence": "最大的 |誤差| 是 .01"]]
        }
        try (Cell.header + "\n1,P(|t| > 1.96),coverage,proportion,0.95,2,1000,0.60,,1000\n")
            .write(to: paper.appendingPathComponent("results/comparison.csv"), atomically: true, encoding: .utf8)
        for (path, text) in try Workspace.outputs(root: folder.url) {
            var columns = 0
            for line in text.components(separatedBy: "\n") {
                guard line.hasPrefix("|") else { columns = 0; continue }
                let here = line.replacingOccurrences(of: "\\|", with: "").count { $0 == "|" }
                if columns == 0 { columns = here }
                #expect(here == columns && line.hasSuffix("|"), "\(path)：\(line)")
            }
            #expect(text.contains(#"\|"#), "\(path)")
        }
    }

    @Test("訂了門檻而還沒有結果時，報告照實寫，不說成沒有數字可比")
    func noResults() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025")
        try FileManager.default.removeItem(at: paper.appendingPathComponent("results/comparison.csv"))
        let all = try Workspace.outputs(root: folder.url)
        #expect(all["a-2025/results/agreement.md"]?.contains("還沒有結果") == true)
        #expect(all["STATUS.md"]?.contains("還沒有結果") == true)
    }

    @Test("訂了門檻卻一格都沒有的指標要列出來")
    func unusedMetric() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025") {
            var metrics = $0["metrics"] as? [String: Any] ?? [:]
            metrics["width"] = ["label": "平均寬度", "absolute": 0.01, "basis": "x"]
            $0["metrics"] = metrics
        }
        let text = try #require(try Workspace.outputs(root: paper)["results/agreement.md"])
        #expect(text.contains("| 平均寬度 | 0 |") && text.contains("一格都沒有"))
    }

    @Test("論文的數字比 digits 的位數多時，報告說出來")
    func moreDigitsThanPrinted() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025")
        let before = try #require(try Workspace.outputs(root: paper)["results/agreement.md"])
        #expect(!before.contains("`digits`"))
        try (Cell.header + "\n1,n=20,coverage,proportion,0.954,0,100000,0.951,,100000\n")
            .write(to: paper.appendingPathComponent("results/comparison.csv"), atomically: true, encoding: .utf8)
        let after = try #require(try Workspace.outputs(root: paper)["results/agreement.md"])
        #expect(after.contains("1 格") && after.contains("`digits`"))
    }

    @Test("精度不足的說明不說過頭：加次數不可能判成一致，但仍可能測到差距")
    func limitedWording() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025")
        try (Cell.header + "\n1,n=20,coverage,proportion,0.95,2,200,0.94,,100000\n")
            .write(to: paper.appendingPathComponent("results/comparison.csv"), atomically: true, encoding: .utf8)
        let text = try #require(try Workspace.outputs(root: paper)["results/agreement.md"])
        #expect(text.contains("不可能判成「一致」") && !text.contains("無法判斷"))
    }

    @Test("指向同一層的捷徑不重複算；給單篇的捷徑也讀得到")
    func symbolicLink() throws {
        let folder = try Folder()
        let paper = try folder.addPaper("a-2025")
        let link = folder.url.appendingPathComponent("latest")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: paper)
        #expect(try Workspace.outputs(root: folder.url).keys.sorted() == ["STATUS.md", "a-2025/results/agreement.md"])
        #expect(try Workspace.outputs(root: link).keys.sorted() == ["results/agreement.md"])
    }

    @Test("資料夾名稱有空格時，總表的連結仍然有效")
    func folderWithSpace() throws {
        let folder = try Folder()
        try folder.addPaper("a (2025)")
        let status = try #require(try Workspace.outputs(root: folder.url)["STATUS.md"])
        #expect(status.contains("(a%20%282025%29/results/agreement.md)"))
    }

    @Test("skill 附的範本加上一列數字，工具讀得進去")
    func template() throws {
        let plugin = (0..<4).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
        let folder = try Folder()
        let paper = folder.url.appendingPathComponent("author-2025")
        try FileManager.default.createDirectory(at: paper.appendingPathComponent("results"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: plugin.appendingPathComponent("skills/paper-replicate/templates/paper.json"),
                                         to: paper.appendingPathComponent("paper.json"))
        try (Cell.header + "\n" + OtherWritersTests.row + "\n")
            .write(to: paper.appendingPathComponent("results/comparison.csv"), atomically: true, encoding: .utf8)
        #expect(try Workspace.outputs(root: paper)["results/agreement.md"]?.contains("作者（2025）") == true)
    }

    @Test("報告不提特定的 repo 或統計套件，判定方法連到公開的說明")
    func neutralText() throws {
        let folder = try Folder()
        try folder.addPaper("a-2025") { $0["packages"] = ["survival"] }
        for (path, text) in try Workspace.outputs(root: folder.url) {
            #expect(!text.contains("Tools/") && !text.contains("](../../docs") && !text.contains("](docs/"), "\(path)")
            #expect(text.contains("skills/paper-replicate/references/method.md"), "\(path)")
        }
        #expect(try Workspace.outputs(root: folder.url)["STATUS.md"]?.contains("**使用的套件**：survival") == true)
    }
}
