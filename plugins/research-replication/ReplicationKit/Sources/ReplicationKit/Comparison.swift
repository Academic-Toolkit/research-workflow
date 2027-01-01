import Foundation

/// 論文表格裡的一格，和我們對應的數字。
public struct Cell: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        /// 重複的平均，或任何自己附 MCSE 的統計量。
        case mean
        /// 0 到 1 的比例。標準誤由比例與次數算出。
        case proportion
        /// 沒有模擬誤差的量，例如以數值積分得到的母體值。
        case exact
    }
    public let table: String, cell: String, metric: String
    public let kind: Kind
    public let paper: Double
    /// 論文印到小數第幾位。
    public let digits: Int
    public let paperReps: Int
    public let ours: Double
    public let mcse: Double?
    public let reps: Int

    public init(table: String, cell: String, metric: String, kind: Kind = .mean, paper: Double, digits: Int,
                paperReps: Int, ours: Double, mcse: Double? = nil, reps: Int) {
        self.table = table; self.cell = cell; self.metric = metric; self.kind = kind; self.paper = paper
        self.digits = digits; self.paperReps = paperReps; self.ours = ours; self.mcse = mcse; self.reps = reps
    }

    /// 論文四捨五入造成的誤差，視為半格內的均勻分配。
    var roundingVariance: Double { pow(10, -2 * Double(digits)) / 12 }
    /// 論文的數字比 `digits` 的位數多，例如由好幾個印出的數字平均。
    var hasMoreDigits: Bool {
        let scaled = paper * pow(10, Double(digits))
        return abs(scaled - scaled.rounded()) > 1e-6 * max(1, abs(scaled))
    }

    /// 兩邊單次重複的變異數（假設兩邊是同一個分配）。
    /// - Parameter edge: 比例最少當成離 0 與 1 這麼遠。
    private func perReplication(edge: Double = 0) -> Double {
        switch kind {
        case .exact: return 0
        case .mean: return (mcse ?? .nan) * (mcse ?? .nan) * Double(reps)
        case .proportion:
            let pooled = (paper * Double(paperReps) + ours * Double(reps)) / Double(paperReps + reps)
            let p = min(max(pooled, edge), 1 - edge)
            return p * (1 - p)
        }
    }
    /// n 次都沒有發生時，只能說比例低於約 3/n（95%），不能說沒有誤差。
    private static func edge(_ n: Int) -> Double { min(3 / Double(n), 0.5) }
    private func error(edge: Double) -> Double {
        (perReplication(edge: edge) * (1 / Double(paperReps) + 1 / Double(reps)) + roundingVariance).squareRoot()
    }

    /// 差距的標準誤，用來判斷測不測得到差距。
    public var standardError: Double { error(edge: 0) }
    /// 判斷「確定差距很小」用的標準誤。次數少的那一邊預期發生（或沒發生）不到 3 次時，當成 3 次算，其他時候和 `standardError` 相同。
    var boundError: Double { error(edge: Self.edge(min(paperReps, reps))) }
    /// 只來自論文那一邊的誤差。我們的重複次數趨近無限時，`boundError` 不會低於它。
    var paperError: Double { (perReplication(edge: Self.edge(paperReps)) / Double(paperReps) + roundingVariance).squareRoot() }
    public var difference: Double { ours - paper }
    public var z: Double { difference / standardError }
}

/// 差距大到什麼程度才有實質意義。取絕對門檻與相對門檻（乘上論文值）較大的一個。
public struct Margin: Codable, Sendable, Equatable {
    public let label: String
    public let absolute: Double
    public let relative: Double?
    /// 為什麼取這個值。
    public let basis: String

    public init(label: String, absolute: Double, relative: Double?, basis: String) {
        self.label = label; self.absolute = absolute; self.relative = relative; self.basis = basis
    }
    public func value(paper: Double) -> Double { max(absolute, (relative ?? 0) * abs(paper)) }
}

public enum Verdict: String, Sendable, CaseIterable {
    case consistent = "一致"
    case negligible = "差距微小"
    case inconclusive = "精度不足"
    case discrepant = "不一致"
}

public struct Comparison: Sendable {
    public let cell: Cell
    public let margin: Double
    public let verdict: Verdict
    /// 精度不足，而且不管我們跑幾次都不可能判成「一致」。多跑仍可能測到差距。
    public let limitedByPaper: Bool

    /// 等效檢定用的單尾 5% 臨界值。
    static let equivalence = 1.6448536269514722

    /// - Parameter critical: 判斷「有差距」的雙尾臨界值，依整篇的格數校正。
    public init(_ cell: Cell, margin: Margin, critical: Double) {
        self.cell = cell
        self.margin = margin.value(paper: cell.paper)
        let detected = abs(cell.z) > critical
        let within = abs(cell.difference) + Self.equivalence * cell.boundError <= self.margin
        switch (detected, within) {
        case (false, true): verdict = .consistent
        case (true, true): verdict = .negligible
        case (false, false): verdict = .inconclusive
        case (true, false): verdict = .discrepant
        }
        limitedByPaper = verdict == .inconclusive && Self.equivalence * cell.paperError > self.margin
    }
}
