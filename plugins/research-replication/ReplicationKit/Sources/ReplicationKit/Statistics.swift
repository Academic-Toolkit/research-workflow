import Foundation

public enum Statistics {
    /// 標準常態的分位數。以二分法解 Φ(x) = p，尾端直接用 erfc，不必相減。
    public static func normalQuantile(_ p: Double) -> Double {
        precondition(p > 0 && p < 1)
        if p > 0.5 { return -normalQuantile(1 - p) }
        var low = -40.0, high = 0.0
        while true {
            let middle = 0.5 * (low + high)
            if middle == low || middle == high { return middle }
            if 0.5 * erfc(-middle / 2.0.squareRoot()) < p { low = middle } else { high = middle }
        }
    }

    /// 同時比較 `cells` 格、整體誤報率 `alpha` 的雙尾臨界值（Šidák）。
    public static func sidakCritical(cells: Int, alpha: Double = 0.05) -> Double {
        let each = -expm1(log1p(-alpha) / Double(max(cells, 1)))
        return -normalQuantile(each / 2)
    }
}

/// 逐次累加模擬結果，給出平均、標準差與兩者的蒙地卡羅標準誤。
public struct Accumulator: Sendable {
    public private(set) var count = 0
    public private(set) var mean = 0.0
    private var m2 = 0.0, m3 = 0.0, m4 = 0.0

    public init() {}

    public mutating func add(_ x: Double) {
        let before = Double(count); count += 1
        let n = Double(count), d = x - mean, e = d / n, e2 = e * e, t = d * e * before
        mean += e
        m4 += t * e2 * (n * n - 3 * n + 3) + 6 * e2 * m2 - 4 * e * m3
        m3 += t * e * (n - 2) - 3 * e * m2
        m2 += t
    }

    public var standardDeviation: Double { count > 1 ? (m2 / Double(count - 1)).squareRoot() : .nan }
    public var meanError: Double { standardDeviation / Double(count).squareRoot() }
    /// 標準差的標準誤：√((μ₄ − σ⁴)/n) / (2σ)，不假設常態。
    public var standardDeviationError: Double {
        let n = Double(count), variance = m2 / n
        return (max(0, m4 / n - variance * variance) / n / variance).squareRoot() / 2
    }
}
