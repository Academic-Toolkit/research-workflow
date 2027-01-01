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
