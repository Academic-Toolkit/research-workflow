import Foundation

public struct FormatError: Error, CustomStringConvertible {
    public let description: String
    init(_ text: String) { description = text }
}

enum CSV {
    /// 一列的欄位。欄內可用雙引號包住逗號，兩個雙引號代表一個。
    static func fields(_ line: Substring) -> [String] {
        var out: [String] = [], field = "", quoted = false
        var rest = line[...]
        while let c = rest.popFirst() {
            if quoted {
                if c != "\"" { field.append(c) }
                else if rest.first == "\"" { field.append("\""); rest.removeFirst() }
                else { quoted = false }
            } else if c == "\"" { quoted = true }
            else if c == "," { out.append(field); field = "" }
            else { field.append(c) }
        }
        return out + [field]
    }
    static func quote(_ s: String) -> String {
        s.contains(where: { ",\"\n".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }
}

extension Cell {
    public static let header = "table,cell,metric,kind,paper,digits,paper_reps,ours,mcse,reps"

    /// 讀 `comparison.csv`。任何一列不合規則就丟出錯誤，不略過。
    ///
    /// 也讀得進 R 的 `write.csv`（欄名有引號、缺值是 `NA`、100000 寫成 `1e+05`）與 Windows 的換行和 BOM。
    public static func read(_ text: String) throws -> [Cell] {
        // Swift 把 \r\n 當成一個字元，不先換掉就切不開。
        let plain = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{FEFF}", with: "")
        let lines = plain.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.first.map(CSV.fields)?.joined(separator: ",") == header else { throw FormatError("第 1 行的欄名應為 \(header)") }
        return try lines.enumerated().dropFirst().map { index, line in
            let f = CSV.fields(line)
            func fail(_ why: String) -> FormatError { FormatError("第 \(index + 1) 行：\(why)") }
            guard f.count == 10 else { throw fail("應有 10 欄，讀到 \(f.count) 欄") }
            guard let kind = Kind(rawValue: f[3]) else { throw fail("不認得的 kind \(f[3])") }
            func number(_ i: Int) throws -> Double {
                guard let x = Double(f[i]), x.isFinite else { throw fail("\(f[i]) 不是有限的數") }
                return x
            }
            func count(_ i: Int) throws -> Int {
                guard let n = Int(f[i]) ?? Double(f[i]).flatMap(Int.init(exactly:)), n > 0 else { throw fail("\(f[i]) 不是正整數") }
                return n
            }
            guard let digits = Int(f[5]), digits >= 0 else { throw fail("digits 應為非負整數") }
            let mcse = f[8].isEmpty || f[8] == "NA" ? nil : try number(8)
            let cell = Cell(table: f[0], cell: f[1], metric: f[2], kind: kind, paper: try number(4), digits: digits,
                            paperReps: try count(6), ours: try number(7), mcse: mcse, reps: try count(9))
            switch kind {
            case .mean: guard let mcse, mcse >= 0 else { throw fail("kind = mean 要附 MCSE") }
            case .proportion:
                guard (0...1).contains(cell.paper), (0...1).contains(cell.ours) else { throw fail("比例要寫成 0 到 1") }
            case .exact: break
            }
            return cell
        }
    }

    public static func csv(_ cells: [Cell]) -> String {
        func n(_ x: Double) -> String { String(format: "%.10g", x) }
        return ([header] + cells.map { c in
            [CSV.quote(c.table), CSV.quote(c.cell), c.metric, c.kind.rawValue, n(c.paper), String(c.digits), String(c.paperReps),
             n(c.ours), c.mcse.map(n) ?? "", String(c.reps)].joined(separator: ",")
        }).joined(separator: "\n") + "\n"
    }
}

/// `paper.json`：一篇論文的重現紀錄。
public struct PaperInfo: Codable, Sendable {
    public enum Status: String, Codable, Sendable { case passed, partial, failed, notDone }
    public struct Level: Codable, Sendable {
        public let status: Status, note: String
        public init(status: Status, note: String) { self.status = status; self.note = note }
    }
    /// 程式照什麼寫的。照作者程式移植時，兩邊會有相同的錯，表格吻合不能證明公式對。
    public enum Source: String, Codable, Sendable { case formula, port }
    public struct Implementation: Codable, Sendable {
        public let source: Source, note: String
        public init(source: Source, note: String) { self.source = source; self.note = note }
    }
    public enum Holds: String, Codable, Sendable { case yes, no, partly, notChecked }
    public struct Conclusion: Codable, Sendable {
        public let claim: String, holds: Holds, evidence: String
        public init(claim: String, holds: Holds, evidence: String) { self.claim = claim; self.holds = holds; self.evidence = evidence }
    }
    /// 門檻是在看到我們的結果之前還是之後訂的。
    public enum Timing: String, Codable, Sendable { case beforeRun, afterRun }

    public let folder: String, short: String, citation: String, doi: String, topic: String
    public let implementation: Implementation
    public let marginsSet: Timing
    public let formula: Level, sameData: Level
    public let metrics: [String: Margin]
    public let conclusions: [Conclusion]
    public let notCovered: [String]
    public let packages: [String]
}

extension PaperInfo {
    /// 讀 `paper.json`。缺欄位或填錯時，用欄位的路徑說明，例如 `metrics.coverage.basis`。
    static func read(_ url: URL) throws -> PaperInfo {
        do { return try JSONDecoder().decode(PaperInfo.self, from: Data(contentsOf: url)) } catch let error as DecodingError {
            func path(_ keys: [any CodingKey]) -> String { keys.map(\.stringValue).joined(separator: ".") }
            switch error {
            case .keyNotFound(let key, let context): throw FormatError("paper.json 少了 \(path(context.codingPath + [key]))")
            case .valueNotFound(_, let context): throw FormatError("paper.json 的 \(path(context.codingPath)) 沒有值")
            case .typeMismatch(let type, let context):
                throw FormatError("paper.json 的 \(path(context.codingPath)) 應該是 \(type)")
            case .dataCorrupted(let context) where !context.codingPath.isEmpty:
                throw FormatError("paper.json 的 \(path(context.codingPath)) 不是認得的值：\(context.debugDescription)")
            default: throw FormatError("paper.json 不是正確的 JSON：\(error)")
            }
        }
    }
}
