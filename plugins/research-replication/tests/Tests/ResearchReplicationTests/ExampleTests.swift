// 檢查虛構的論文與它的重現（capability paper-replicate）。

import Foundation
import ReplicationKit
import Testing

@Suite("虛構的論文")
struct ExampleTests {
    let folder = plugin.appendingPathComponent("examples/fictional-paper")

    @Test("一開頭就寫明是虛構的")
    func marked() throws {
        #expect(try read("PAPER.md", in: folder).components(separatedBy: "\n")[0].contains("虛構"))
        #expect(try read("results/README.md", in: folder).components(separatedBy: "\n").prefix(4).joined().contains("虛構"))
    }

    @Test("附的報告和工具產生的完全相同，四種判定都有")
    func report() throws {
        let report = try #require(Workspace.outputs(root: folder)["results/agreement.md"])
        #expect(try report == read("results/agreement.md", in: folder))
        let total = try #require(report.firstMatch(of: /\| \*\*合計\*\* \| (\d+) \| (\d+) \/ (\d+) \/ (\d+) \/ (\d+) \|/))
        let counts = [total.2, total.3, total.4, total.5].compactMap { Int($0) }
        #expect(counts.allSatisfy { $0 > 0 } && counts.reduce(0, +) == Int(total.1))
    }

    @Test("轉入的數字和論文的表 1 相同")
    func transcription() throws {
        let rows = try read("paper/table1.csv", in: folder).split(separator: "\n").dropFirst().map { $0.split(separator: ",").map(String.init) }
        let table = try read("PAPER.md", in: folder).split(separator: "\n").filter { $0.first == "|" }.suffix(5).map { line in
            line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces).replacing(",", with: "") }.filter { !$0.isEmpty }
        }
        #expect(rows.count == 5 && table.count == 5)
        for (a, b) in zip(rows, table) { #expect(a.map { Double($0) } == b.map { Double($0) }) }
    }

    @Test("重跑 simulate.R 得到相同的 comparison.csv", .enabled(if: find("Rscript") != nil))
    func rerun() throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("comparison-\(UUID().uuidString).csv")
        defer { try? FileManager.default.removeItem(at: output) }
        let r = try run(#require(find("Rscript")), ["simulate.R", output.path], environment: ProcessInfo.processInfo.environment, in: folder)
        #expect(r.status == 0, "\(r)")
        #expect(try String(contentsOf: output, encoding: .utf8) == read("results/comparison.csv", in: folder))
    }
}
