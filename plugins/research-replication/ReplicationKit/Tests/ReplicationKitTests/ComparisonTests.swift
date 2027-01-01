import Foundation
import Testing
@testable import ReplicationKit

private func cell(_ kind: Cell.Kind = .mean, paper: Double, ours: Double, digits: Int = 6, mcse: Double? = nil,
                  paperReps: Int = 1000, reps: Int = 1000) -> Cell {
    Cell(table: "1", cell: "a", metric: "m", kind: kind, paper: paper, digits: digits, paperReps: paperReps,
         ours: ours, mcse: mcse, reps: reps)
}
private let tenth = Margin(label: "指標", absolute: 0.1, relative: nil, basis: "測試")

@Suite("一格的差距與判定")
struct ComparisonTests {
    @Test("平均數：兩邊的模擬誤差都算，重複次數不同時照比例換算")
    func meanError() {
        // 我們 SE = 0.03（400 次），論文 100 次 → 論文 SE = 0.06。
        let e = cell(paper: 0, ours: 0, digits: 12, mcse: 0.03, paperReps: 100, reps: 400).standardError
        #expect(abs(e - (0.03 * 0.03 + 0.06 * 0.06).squareRoot()) < 1e-9)
    }

    @Test("比例：用合併比例，不用任一邊單獨的比例")
    func proportionError() {
        let e = cell(.proportion, paper: 1.0, ours: 0.96, digits: 12, paperReps: 100, reps: 100).standardError
        #expect(abs(e - (0.98 * 0.02 * 2 / 100).squareRoot()) < 1e-9)
    }

    @Test("論文的四捨五入算進誤差：印兩位小數時，差半格以內不會被判成不同")
    func rounding() {
        let c = cell(.exact, paper: 0.50, ours: 0.5049, digits: 2)
        #expect(abs(c.standardError - 0.01 / 12.0.squareRoot()) < 1e-12)
        #expect(Comparison(c, margin: tenth, critical: 1.96).verdict == .consistent)
    }

    @Test("四種判定", arguments: [
        (0.01, 0.01, Verdict.consistent),      // 差小、誤差小
        (0.05, 0.005, Verdict.negligible),     // 測得出差距，但在門檻內
        (0.05, 0.10, Verdict.inconclusive),    // 差不顯著，但區間寬到不能排除實質差距
        (0.30, 0.01, Verdict.discrepant),      // 測得出，而且超過門檻
        (0.09, 0.01, Verdict.discrepant)       // 差在門檻內，但區間跨過門檻：不能宣稱微小
    ])
    func verdicts(difference: Double, mcse: Double, expected: Verdict) {
        let c = Comparison(cell(paper: 1, ours: 1 + difference, mcse: mcse), margin: tenth, critical: 1.96)
        #expect(c.verdict == expected)
    }

    @Test("重複次數少不會換來「一致」")
    func fewReplicationsAreNotAgreement() {
        let c = Comparison(cell(.proportion, paper: 0.8, ours: 0.7, digits: 2, paperReps: 20, reps: 20), margin: tenth, critical: 1.96)
        #expect(c.verdict == .inconclusive)
    }

    /// 20 次都成功，只能說真正的比例高於約 .86（95%），不能說沒有誤差。
    @Test("兩邊都是 0 或都是 1 時仍有誤差：次數少判精度不足，次數多才判一致", arguments: [0.0, 1.0])
    func boundaryProportion(value: Double) {
        let margin = Margin(label: "涵蓋率", absolute: 0.02, relative: nil, basis: "測試")
        let few = Comparison(cell(.proportion, paper: value, ours: value, digits: 3, paperReps: 20, reps: 20), margin: margin, critical: 3)
        #expect(few.verdict == .inconclusive && few.limitedByPaper)
        let fewOurs = Comparison(cell(.proportion, paper: value, ours: value, digits: 3, paperReps: 10_000, reps: 20), margin: margin, critical: 3)
        #expect(fewOurs.verdict == .inconclusive && !fewOurs.limitedByPaper)
        let many = Comparison(cell(.proportion, paper: value, ours: value, digits: 3, paperReps: 10_000, reps: 100_000), margin: margin, critical: 3)
        #expect(many.verdict == .consistent)
    }

    /// 期望值由 R 照 Newcombe（1998）的方法 10 另外算出：Wilson 區間用 prop.test(correct = FALSE, conf.level = .9)。
    @Test("比例的差距區間：兩邊各算 Wilson 區間再合併", arguments: [
        (0.12, 50, 0.05, 20_000, -0.165705, -0.013281),
        (1.0, 20, 1.0, 20, -0.119158, 0.119158),
        (0.5, 50, 0.55, 20_000, -0.063432, 0.163431)
    ])
    func newcombe(paper: Double, paperReps: Int, ours: Double, reps: Int, low: Double, high: Double) {
        let i = cell(.proportion, paper: paper, ours: ours, digits: 12, paperReps: paperReps, reps: reps).interval
        #expect(abs(i.lowerBound - low) < 1e-6 && abs(i.upperBound - high) < 1e-6, "\(i)")
    }

    /// 合併的比例幾乎等於次數多的那一邊，會低估論文那一邊的誤差。50 次中有 6 次時，真正的比例可能到 .22。
    @Test("兩邊次數差很多時，不會太容易說差距很小")
    func unequalReplications() {
        let margin = Margin(label: "x", absolute: 0.15, relative: nil, basis: "測試")
        let c = Comparison(cell(.proportion, paper: 0.12, ours: 0.05, digits: 3, paperReps: 50, reps: 20_000), margin: margin, critical: 3)
        #expect(c.verdict == .inconclusive)
    }

    /// 真正的差距剛好等於門檻時，說「確定很小」就是說錯，機會應該約 5%。
    @Test("差距剛好等於門檻時，說錯的機會約 5%", arguments: [(0.20, 50, 0.05, 0.15), (0.03, 500, 0.01, 0.02), (0.015, 1000, 0.005, 0.01)])
    func errorRate(paper: Double, paperReps: Int, ours: Double, margin: Double) {
        var rng = SplitMix(state: 11), wrong = 0
        let m = Margin(label: "x", absolute: margin, relative: nil, basis: "測試"), runs = 4000
        for _ in 0..<runs {
            let x = (0..<paperReps).count { _ in rng.uniform() < paper }
            let printed = (Double(x) / Double(paperReps) * 1000).rounded() / 1000
            let verdict = Comparison(cell(.proportion, paper: printed, ours: ours, digits: 3, paperReps: paperReps, reps: 20_000), margin: m, critical: 1e9).verdict
            if verdict == .consistent { wrong += 1 }
        }
        #expect(Double(wrong) / Double(runs) < 0.07, "\(wrong)")
    }

    @Test("受限於論文：只看論文的數字，不受我們這次跑出什麼影響")
    func limitedDoesNotDependOnOurs() {
        let margin = Margin(label: "x", absolute: 0.02, relative: nil, basis: "測試")
        let far = Comparison(cell(.proportion, paper: 0.02, ours: 0.05, digits: 3, paperReps: 200, reps: 200), margin: margin, critical: 3)
        #expect(far.verdict == .inconclusive && !far.limitedByPaper)
        let near = Comparison(cell(.proportion, paper: 0.02, ours: 0.028, digits: 3, paperReps: 200, reps: 100_000), margin: margin, critical: 3)
        #expect(near.verdict == .consistent)
    }

    @Test("論文 1,000 次有 7 次、我們 10,000 次都沒有：仍然測得到差距")
    func rareEventsAreStillDetected() {
        let c = Comparison(cell(.proportion, paper: 0.007, ours: 0, digits: 3, paperReps: 1000, reps: 10_000),
                           margin: Margin(label: "x", absolute: 0.05, relative: nil, basis: "測試"), critical: 4.03)
        #expect(c.verdict == .negligible)
    }

    @Test("精度不足時分辨是哪一邊的重複次數不夠")
    func limitedByPaper() {
        // 論文 100 次的 SE = 0.1，單獨就超過門檻能容許的誤差；我們跑再多次也沒用。
        let paper = Comparison(cell(paper: 1, ours: 1, mcse: 0.01, paperReps: 100, reps: 10_000), margin: tenth, critical: 1.96)
        #expect(paper.verdict == .inconclusive && paper.limitedByPaper)
        let ours = Comparison(cell(paper: 1, ours: 1, mcse: 0.1, paperReps: 10_000, reps: 100), margin: tenth, critical: 1.96)
        #expect(ours.verdict == .inconclusive && !ours.limitedByPaper)
    }

    @Test("相對門檻以論文值計算，並有下限，論文印 0.000 時不會變成 0")
    func relativeMargin() {
        let m = Margin(label: "x", absolute: 0.002, relative: 0.1, basis: "測試")
        #expect(abs(m.value(paper: 0.5) - 0.05) < 1e-12)
        #expect(m.value(paper: 0) == 0.002)
    }
}

@Suite("整篇的彙整")
struct SummaryTests {
    @Test("Šidák 臨界值：一格時是 1.96，格數越多越大")
    func critical() {
        #expect(abs(Statistics.sidakCritical(cells: 1) - 1.959964) < 1e-5)
        #expect(abs(Statistics.sidakCritical(cells: 960) - 4.0416) < 1e-2)
    }

    @Test("常態分位數")
    func quantile() {
        #expect(abs(Statistics.normalQuantile(0.975) - 1.959963985) < 1e-8)
        #expect(abs(Statistics.normalQuantile(0.95) - 1.644853627) < 1e-8)
        #expect(abs(Statistics.normalQuantile(1e-6) + 4.753424309) < 1e-7)
    }

    /// 兩邊真的來自同一個分配時，z 應該近似標準常態：這是整套誤差公式的端到端檢查。
    @Test("校準：同一個分配的兩份模擬，超過 1.96 的比例約 5%")
    func calibration() {
        var rng = SplitMix(state: 20_261_224)
        var exceed = 0, sum = 0.0
        let cells = 4000
        for _ in 0..<cells {
            var ours = Accumulator(), paper = Accumulator()
            for _ in 0..<200 { ours.add(rng.exponential()) }
            for _ in 0..<100 { paper.add(rng.exponential()) }
            let printed = (paper.mean * 100).rounded() / 100
            let c = Cell(table: "1", cell: "", metric: "m", kind: .mean, paper: printed, digits: 2, paperReps: 100,
                         ours: ours.mean, mcse: ours.meanError, reps: 200)
            let z = c.z; sum += z * z
            if abs(z) > 1.959964 { exceed += 1 }
        }
        let rate = Double(exceed) / Double(cells)
        #expect(rate > 0.035 && rate < 0.07)
        #expect(abs((sum / Double(cells)).squareRoot() - 1) < 0.06)
    }
}

@Suite("模擬的彙整量")
struct AccumulatorTests {
    @Test("平均、標準差與兩者的蒙地卡羅標準誤")
    func moments() {
        var a = Accumulator(); [1.0, 2, 3, 4].forEach { a.add($0) }
        #expect(a.count == 4 && a.mean == 2.5)
        #expect(abs(a.standardDeviation - (5.0 / 3).squareRoot()) < 1e-12)
        #expect(abs(a.meanError - (5.0 / 3).squareRoot() / 2) < 1e-12)
    }

    @Test("標準差的標準誤用四階動差，不假設常態")
    func deviationError() {
        // 指數分配：Var(S²) ≈ (μ4 − σ⁴)/n = 8/n，SE(S) ≈ √(8/n)/2。常態公式會低估成 √(2/n)/2。
        var rng = SplitMix(state: 7), a = Accumulator()
        for _ in 0..<200_000 { a.add(rng.exponential()) }
        let expected = (8.0 / 200_000).squareRoot() / 2
        #expect(abs(a.standardDeviationError / expected - 1) < 0.1)
    }
}

struct SplitMix {
    var state: UInt64
    mutating func uniform() -> Double {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return (Double((z ^ (z >> 31)) >> 12) + 0.5) * 0x1p-52
    }
    mutating func exponential() -> Double { -log(uniform()) }
}
