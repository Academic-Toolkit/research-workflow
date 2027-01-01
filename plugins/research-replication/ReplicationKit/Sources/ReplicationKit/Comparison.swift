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

    /// 只來自論文那一邊的誤差。我們的重複次數趨近無限時，差距的標準誤不會低於它。
    var paperError: Double { (perReplication / Double(paperReps) + roundingVariance).squareRoot() }
    /// 差距的標準誤。
    public var standardError: Double {
        (perReplication * (1 / Double(paperReps) + 1 / Double(reps)) + roundingVariance).squareRoot()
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
    /// 精度不足，而且只靠增加我們的重複次數也解決不了。
    public let limitedByPaper: Bool

    /// 等效檢定用的單尾 5% 臨界值。
    static let equivalence = 1.6448536269514722

    /// - Parameter critical: 判斷「有差距」的雙尾臨界值，依整篇的格數校正。
    public init(_ cell: Cell, margin: Margin, critical: Double) {
        self.cell = cell
        self.margin = margin.value(paper: cell.paper)
        let detected = abs(cell.z) > critical
        let within = abs(cell.difference) + Self.equivalence * cell.standardError <= self.margin
        switch (detected, within) {
        case (false, true): verdict = .consistent
        case (true, true): verdict = .negligible
        case (false, false): verdict = .inconclusive
        case (true, false): verdict = .discrepant
        }
        limitedByPaper = verdict == .inconclusive && Self.equivalence * cell.paperError > self.margin
    }
}
