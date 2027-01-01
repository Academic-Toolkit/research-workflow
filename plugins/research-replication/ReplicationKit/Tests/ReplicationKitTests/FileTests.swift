import Foundation
import Testing
@testable import ReplicationKit

@Suite("檔案格式")
struct FileTests {
    static let row = "3,\"C(A,B), N=100\",coverage,proportion,0.952,3,2000,0.928,,2000"

    @Test("CSV 讀寫來回相同，欄內可以有逗號")
    func roundTrip() throws {
        let cells = try Cell.read(Cell.header + "\n" + Self.row + "\n")
        #expect(cells.count == 1 && cells[0].cell == "C(A,B), N=100" && cells[0].mcse == nil)
        #expect(Cell.csv(cells) == Cell.header + "\n" + Self.row + "\n")
    }

    @Test("不合規則的列要報錯並指出第幾行", arguments: [
        "3,a,coverage,proportion,95.2,1,2000,0.928,,2000",   // 比例寫成百分比
        "3,a,bias,mean,0.1,1,2000,0.2,,2000",                // 平均數沒有 MCSE
        "3,a,bias,mean,0.1,1,2000,nan,0.1,2000",             // 不是有限的數
        "3,a,bias,median,0.1,1,2000,0.2,0.1,2000",           // 不認得的種類
        "3,a,bias,mean,0.1,1,2000,0.2,0.1"                   // 少一欄
    ])
    func invalid(line: String) {
        #expect { try Cell.read(Cell.header + "\n" + line + "\n") } throws: { "\($0)".contains("第 2 行") }
    }

    @Test("比較表用到的每個指標都要在 paper.json 訂門檻")
    func missingMargin() throws {
        let cells = try Cell.read(Cell.header + "\n" + Self.row + "\n")
        #expect(throws: (any Error).self) { try PaperReport(info: .sample(metrics: [:]), cells: cells) }
    }

    @Test("報告列出不一致的格子；總表的數字和報告相同")
    func report() throws {
        let m = ["coverage": Margin(label: "涵蓋率", absolute: 0.01, relative: nil, basis: "測試")]
        let r = try PaperReport(info: .sample(metrics: m), cells: Cell.read(Cell.header + "\n" + Self.row + "\n"))
        #expect(r.count(.discrepant) == 1)
        #expect(r.markdown.contains("C(A,B), N=100"))
        #expect(StatusPage.markdown([r]).contains("0 / 0 / 0 / 1"))
    }
}

extension PaperInfo {
    static func sample(metrics: [String: Margin]) -> PaperInfo {
        PaperInfo(folder: "x-2025", short: "X（2025）", citation: "X (2025).", doi: "10.1/x", topic: "測試",
                  implementation: .init(source: .formula, note: "照公式"), marginsSet: .beforeRun,
                  formula: .init(status: .passed, note: "—"), sameData: .init(status: .notDone, note: "—"),
                  metrics: metrics, conclusions: [.init(claim: "甲", holds: .yes, evidence: "乙")], notCovered: [], packages: [])
    }
}
