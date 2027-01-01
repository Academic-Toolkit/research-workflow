import Foundation

/// 判定方法的公開說明。報告會放在別人的 repo，所以用完整的網址。
let methodPage = "https://github.com/Academic-Toolkit/research-workflow/blob/main/plugins/research-replication/skills/paper-replicate/references/method.md"

extension String {
    /// 放進 Markdown 表格的一欄：| 要跳脫，換行會把表格切斷。
    var tableText: String { split(whereSeparator: \.isNewline).joined(separator: " ").replacingOccurrences(of: "|", with: "\\|") }
    /// 放進 Markdown 連結的路徑。
    var linkPath: String { addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(.init(charactersIn: "()"))) ?? self }
}

/// 一篇論文的比較結果。
public struct PaperReport: Sendable {
    public let info: PaperInfo
    public let comparisons: [Comparison]
    public let critical: Double

    public init(info: PaperInfo, cells: [Cell]) throws {
        let missing = Set(cells.map(\.metric)).subtracting(info.metrics.keys).sorted()
        guard missing.isEmpty else { throw FormatError("\(info.folder)：paper.json 沒有這些指標的門檻：\(missing.joined(separator: "、"))") }
        let critical = Statistics.sidakCritical(cells: cells.count)
        self.info = info
        self.critical = critical
        comparisons = cells.map { Comparison($0, margin: info.metrics[$0.metric]!, critical: critical) }
        if let c = comparisons.first(where: { $0.margin == 0 })?.cell {
            throw FormatError("paper.json 的 metrics.\(c.metric) 只有相對門檻，而「\(c.cell)」的論文值是 0，門檻也就變成 0。請另外設 absolute")
        }
    }

    public func count(_ v: Verdict) -> Int { comparisons.count { $0.verdict == v } }
    var counts: String { Self.tally(comparisons) }
    static func tally(_ c: [Comparison]) -> String {
        Verdict.allCases.map { v in String(c.count { $0.verdict == v }) }.joined(separator: " / ")
    }

    public var markdown: String {
        func f(_ x: Double, _ d: Int = 2) -> String { String(format: "%.\(d)f", x) }
        func g(_ x: Double) -> String { String(format: "%.4g", x) }
        func g3(_ x: Double) -> String { String(format: "%.3g", x) }
        var out = ["# \(info.short)：和論文表格的比較", "",
                   "由 `replication` 產生，請勿手改。判定方法見[比較方法](\(methodPage))。", ""]
        guard !comparisons.isEmpty else {
            let why = info.metrics.isEmpty ? "這篇沒有可以逐格比較的表格數字。"
                : "還沒有結果：`paper.json` 訂了 \(info.metrics.count) 個指標的門檻，但 `results/comparison.csv` 不存在，或裡面一格都沒有。"
            return (out + [why, ""]).joined(separator: "\n")
        }
        var unused: [String] = []
        out += ["| 指標 | 格數 | 一致 / 差距微小 / 精度不足 / 不一致 | 門檻 | 門檻的依據 |", "|---|---:|---|---|---|"]
        for (key, m) in info.metrics.sorted(by: { $0.key < $1.key }) {
            let rows = comparisons.filter { $0.cell.metric == key }
            if rows.isEmpty { unused.append(m.label) }
            let threshold = m.relative.map { "論文值的 \(g($0 * 100))%，至少 \(g(m.absolute))" } ?? "±\(g(m.absolute))"
            out.append("| \(m.label.tableText) | \(rows.count) | \(Self.tally(rows)) | \(threshold) | \(m.basis.tableText) |")
        }
        out.append("| **合計** | \(comparisons.count) | \(counts) | | |")
        if !unused.isEmpty { out.append("- **訂了門檻，卻一格都沒有的指標**：\(unused.joined(separator: "、"))。") }
        let finer = comparisons.filter(\.cell.hasMoreDigits)
        if let first = finer.first {
            out.append("- 有 \(finer.count) 格的論文數字比 `digits` 的位數多，例如「\(first.cell.cell)」。由好幾個印出的數字平均時會這樣；不是的話，`digits` 填錯了。捨入誤差照 `digits` 算。")
        }
        let random = comparisons.filter { $0.cell.kind != .exact }.map { $0.cell.z }
        out += ["", info.marginsSet == .beforeRun ? "門檻在執行模擬之前訂定。" : "**門檻是看過結果之後才訂的**，所以這裡的分類只能當描述，不能當預先設定的檢定。", "",
                "- 判斷有差距的臨界值：|z| > \(f(critical))（\(comparisons.count) 格，整體誤報率 5%）。"]
        if !random.isEmpty {
            let over = random.count { abs($0) > 1.959964 }
            let rms = (random.reduce(0) { $0 + $1 * $1 } / Double(random.count)).squareRoot()
            out.append("- 校準：\(random.count) 格有模擬誤差，其中 |z| > 1.96 的有 \(over) 格（\(f(100 * Double(over) / Double(random.count), 1))%，兩邊相同時期望 5%），z 的均方根 \(f(rms))（期望 1）。同一份資料算出的格子彼此相關，這兩個數字只供參考。")
        }
        let weak = comparisons.filter { $0.verdict == .inconclusive }
        if !weak.isEmpty {
            out.append("- 精度不足的 \(weak.count) 格中，\(weak.count { $0.limitedByPaper }) 格受限於論文的重複次數或印出的位數，增加我們的重複次數也不可能判成「一致」。")
        }
        for v in [Verdict.discrepant, .negligible, .inconclusive] {
            let rows = comparisons.filter { $0.verdict == v }.sorted { abs($0.cell.z) > abs($1.cell.z) }
            guard !rows.isEmpty else { continue }
            let shown = v == .discrepant ? rows : Array(rows.prefix(15))
            out += ["", "## \(v.rawValue)（\(rows.count) 格\(shown.count < rows.count ? "，列出 |z| 最大的 \(shown.count) 格" : "")）", "",
                    "| 表 | 格 | 指標 | 論文 | 我們 | 差 | 差的標準誤 | z | 差的 90% 區間 | 門檻 |", "|---|---|---|---:|---:|---:|---:|---:|---|---:|"]
            for r in shown {
                let c = r.cell
                out.append("| \(c.table.tableText) | \(c.cell.tableText) | \(info.metrics[c.metric]!.label.tableText) | \(f(c.paper, c.digits)) | \(f(c.ours, c.digits + 1)) | \(g(c.difference)) | \(g(c.standardError)) | \(f(c.z, 1)) | \(g3(c.interval.lowerBound)) 到 \(g3(c.interval.upperBound)) | \(g(r.margin)) |")
            }
        }
        return (out + [""]).joined(separator: "\n")
    }
}

/// 所有論文的總表。
public enum StatusPage {
    static let level: [PaperInfo.Status: String] = [.passed: "通過", .partial: "部分", .failed: "未通過", .notDone: "未做"]

    public static func markdown(_ reports: [PaperReport]) -> String {
        var out = ["# 重現狀態總表", "", "由 `replication` 依各資料夾的 `paper.json` 與 `results/comparison.csv` 產生，請勿手改。四個層級與判定的意思見[比較方法](\(methodPage))。", "",
                   "| 論文 | 主題 | 1 公式 | 2 同資料對照 | 3 表格：一致 / 差距微小 / 精度不足 / 不一致 | 4 結論成立 | 程式依據 | 門檻 |",
                   "|---|---|---|---|---|---|---|---|"]
        for r in reports.sorted(by: { $0.info.folder < $1.info.folder }) {
            let i = r.info
            let held = i.conclusions.count { $0.holds == .yes }
            let table = r.comparisons.isEmpty ? (i.metrics.isEmpty ? "沒有可比的數字" : "還沒有結果")
                : "[\(r.counts)](\(i.folder.linkPath)/results/agreement.md)"
            out.append("| [\(i.short.tableText)](\(i.folder.linkPath)/) | \(i.topic.tableText) | \(level[i.formula.status]!) | \(level[i.sameData.status]!) | \(table) | \(held) / \(i.conclusions.count) | \(i.implementation.source == .formula ? "論文公式" : "移植作者程式") | \(i.marginsSet == .beforeRun ? "事前" : "事後") |")
        }
        for r in reports.sorted(by: { $0.info.folder < $1.info.folder }) {
            let i = r.info
            out += ["", "## \(i.short)", "", "\(i.citation) [doi:\(i.doi)](https://doi.org/\(i.doi))", "",
                    "- **公式**（\(level[i.formula.status]!)）：\(i.formula.note)", "- **同資料對照**（\(level[i.sameData.status]!)）：\(i.sameData.note)",
                    "- **程式依據**：\(i.implementation.note)",
                    "- **使用的套件**：\(i.packages.isEmpty ? "無" : i.packages.joined(separator: "、"))"]
            if !i.notCovered.isEmpty { out.append("- **沒有重現的部分**：\(i.notCovered.joined(separator: "；"))") }
            if !i.conclusions.isEmpty {
                let word: [PaperInfo.Holds: String] = [.yes: "成立", .no: "不成立", .partly: "部分成立", .notChecked: "未檢查"]
                out += ["", "| 論文的結論 | 重現結果 | 依據 |", "|---|---|---|"]
                out += i.conclusions.map { "| \($0.claim.tableText) | \(word[$0.holds]!) | \($0.evidence.tableText) |" }
            }
        }
        return (out + [""]).joined(separator: "\n")
    }
}

/// 決定要產生哪些檔案。
public enum Workspace {
    /// 產生的檔案：相對路徑 → 內容。
    ///
    /// `root` 本身有 `paper.json` 時只產生那一篇的報告。沒有的話，讀下一層每個有 `paper.json` 的資料夾，另外產生總表。
    /// 指向同一層另一篇的捷徑略過，不重複算。
    public static func outputs(root: URL) throws -> [String: String] {
        let root = root.standardizedFileURL
        if hasPaper(root) { return ["results/agreement.md": try report(root.resolvingSymlinksInPath()).markdown] }
        let folders = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { hasPaper($0) && !isAlias($0, in: root) }
        guard !folders.isEmpty else { throw FormatError("找不到 paper.json：\(root.path) 和它的下一層都沒有") }
        let reports = try folders.map(report)
        var out = Dictionary(uniqueKeysWithValues: reports.map { ("\($0.info.folder)/results/agreement.md", $0.markdown) })
        out["STATUS.md"] = StatusPage.markdown(reports)
        return out
    }

    private static func hasPaper(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("paper.json").path)
    }

    private static func isAlias(_ folder: URL, in root: URL) -> Bool {
        let target = folder.resolvingSymlinksInPath()
        return target.lastPathComponent != folder.lastPathComponent
            && target.deletingLastPathComponent().path == root.resolvingSymlinksInPath().path
    }

    private static func report(_ folder: URL) throws -> PaperReport {
        let name = folder.lastPathComponent
        do {
            let info = try PaperInfo.read(folder.appendingPathComponent("paper.json"))
            guard info.folder == name else { throw FormatError("paper.json 的 folder 是 \(info.folder)，要和資料夾的名稱相同") }
            let table = folder.appendingPathComponent("results/comparison.csv")
            let cells = FileManager.default.fileExists(atPath: table.path) ? try Cell.read(String(contentsOf: table, encoding: .utf8)) : []
            return try PaperReport(info: info, cells: cells)
        } catch { throw FormatError("\(name)：\(error)") }
    }
}
