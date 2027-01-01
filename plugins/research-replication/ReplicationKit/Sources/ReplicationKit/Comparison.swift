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
    private var perReplication: Double {
        switch kind {
        case .exact: return 0
        case .mean: return (mcse ?? .nan) * (mcse ?? .nan) * Double(reps)
        case .proportion:
            let p = (paper * Double(paperReps) + ours * Double(reps)) / Double(paperReps + reps)
            return p * (1 - p)
        }
    }
    /// 差距的標準誤，用來判斷測不測得到差距。
    public var standardError: Double {
        (perReplication * (1 / Double(paperReps) + 1 / Double(reps)) + roundingVariance).squareRoot()
    }

    /// 90% 區間用的常態分位數，也就是單尾 5%。
    static let quantile = 1.6448536269514722

    /// 差距的 90% 信賴區間，用來判斷能不能確定差距很小。
    ///
    /// 比例不用「差 ± 1.645 × 標準誤」：標準誤用合併的比例，是替「兩邊相同」這個假設準備的；兩邊次數差很多時會低估，兩邊都是 0 時
    /// 更會變成 0。改用 Newcombe（1998）的方法：兩邊各算 Wilson 區間，再合併。
    public var interval: ClosedRange<Double> {
        let rounding = Self.quantile * Self.quantile * roundingVariance
        guard kind == .proportion else {
            let half = Self.quantile * standardError
            return difference - half ... difference + half
        }
        let p = Self.wilson(paper, paperReps), o = Self.wilson(ours, reps)
        func width(_ a: Double, _ b: Double) -> Double { (a * a + b * b + rounding).squareRoot() }
        return difference - width(ours - o.lowerBound, p.upperBound - paper) ... difference + width(o.upperBound - ours, paper - p.lowerBound)
    }
    private static func wilson(_ p: Double, _ n: Int) -> ClosedRange<Double> {
        let a = quantile * quantile / Double(n)
        let middle = (p + a / 2) / (1 + a), half = quantile * (p * (1 - p) / Double(n) + a / (4 * Double(n))).squareRoot() / (1 + a)
        return max(0, min(p, middle - half)) ... min(1, max(p, middle + half))
    }

    /// 我們的重複次數趨近無限時，差距的區間一半有多寬。只由論文那一邊決定，比例時不看我們的結果。
    var paperHalfWidth: Double {
        let rounding = Self.quantile * Self.quantile * roundingVariance
        guard kind == .proportion else { return (Self.quantile * Self.quantile * perReplication / Double(paperReps) + rounding).squareRoot() }
        let p = Self.wilson(paper, paperReps), below = paper - p.lowerBound, above = p.upperBound - paper
        return ((below * below + rounding).squareRoot() + (above * above + rounding).squareRoot()) / 2
    }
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

    /// - Parameter critical: 判斷「有差距」的雙尾臨界值，依整篇的格數校正。
    public init(_ cell: Cell, margin: Margin, critical: Double) {
        self.cell = cell
        self.margin = margin.value(paper: cell.paper)
        let detected = abs(cell.z) > critical
        let within = cell.interval.lowerBound >= -self.margin && cell.interval.upperBound <= self.margin
        switch (detected, within) {
        case (false, true): verdict = .consistent
        case (true, true): verdict = .negligible
        case (false, false): verdict = .inconclusive
        case (true, false): verdict = .discrepant
        }
        limitedByPaper = verdict == .inconclusive && cell.paperHalfWidth > self.margin
    }
}
