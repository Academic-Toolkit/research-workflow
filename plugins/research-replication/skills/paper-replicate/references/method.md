# 比較方法

「重現」有四個層級，要分開回答。表格吻合不代表公式對，公式對也不代表論文的設定讀對了。

| 層級 | 問題 | 怎麼檢查 |
|---|---|---|
| 1 公式 | 程式算的是論文寫的量嗎？ | 數值微分、已知答案、另一個獨立實作 |
| 2 同資料對照 | 同一份資料，和作者的程式給出一樣的答案嗎？ | 逐筆比較估計值、標準誤與目標函數 |
| 3 表格 | 重跑模擬，和論文印的數字相符嗎？ | 下面的四種判定 |
| 4 結論 | 論文的主張還成立嗎？ | 每條主張先寫準則，再看結果 |

**層級 2 和 3 要一起看。** 移植作者程式時，兩邊會有相同的錯誤，表格吻合也看不出來。`paper.json` 的 `implementation.source` 記錄程式是依論文公式（`formula`）還是移植作者程式（`port`）。能依公式寫時就依公式寫，作者的程式留作對照。

## 表格的四種判定

論文的數字也有模擬誤差，還經過四捨五入。每一格先算差距的標準誤，它的平方是三項的和：

- **平均數**（`mean`）：我們的單次變異數 × (1/論文次數 + 1/我們的次數)。單次變異數是 `mcse`² × `reps`。
- **比例**（`proportion`）：以兩邊合併的比例 p 算 p(1 − p) × (1/論文次數 + 1/我們的次數)。
- **捨入誤差**：10^(−2 × 小數位數) / 12，每一種都要加。沒有模擬誤差的量（`exact`）只有這一項。

這裡假設兩邊單次重複的變異數相同。再問兩個問題：

1. **測得到差距嗎？** |z| 是否超過臨界值。臨界值依整篇的格數校正（Šidák），整體誤報率 5%。
2. **能確定差距很小嗎？** 差距的 90% 信賴區間是否整個落在門檻內。

| | 能確定很小 | 不能確定 |
|---|---|---|
| **測不到差距** | 一致 | 精度不足 |
| **測得到差距** | 差距微小 | 不一致 |

「精度不足」不是一致。只用「差距沒有顯著」判斷的話，重複次數越少越容易過關。

報告另外列出 |z| > 1.96 的比例，兩邊相同時約為 5%。它可以看出許多小差距合起來的系統性偏離。同一份資料算出的格子彼此相關，所以這個比例只供參考。

## 門檻

門檻是差距大到有實質意義的程度，依指標訂定並寫明依據。可以只寫絕對值（`absolute`），也可以加上論文值的倍數（`relative`），兩者取較大的一個。

**在跑模擬之前寫進 `paper.json` 並 commit**，`marginsSet` 填 `beforeRun`。看過結果才訂的填 `afterRun`，報告會註明。之後不為了讓格子通過而改門檻。

論文的重複次數決定了門檻能小到哪裡：門檻小於 1.645 × 論文那一格的標準誤時，不管我們跑幾次都判不出「一致」。報告會指出有幾格是這樣。

## 一篇的檔案

```
<作者>-<年份>/
├── SPEC.md                  論文的設定，每一項標來源
├── paper.json               門檻、結論的準則與四個層級的結果
├── （模擬的程式）
└── results/
    ├── comparison.csv       論文的數字與我們的數字，一列一格
    ├── agreement.md         由 replication 產生，不手改
    └── README.md            發現與落差的原因
```

`paper.json` 的 `folder` 要和資料夾的名稱相同。狀態 `status` 有四種：`passed`、`partial`、`failed`、`notDone`。結論的 `holds` 也有四種：`yes`、`no`、`partly`、`notChecked`。

## `comparison.csv` 的欄位

第一列是欄名，順序固定：

```
table,cell,metric,kind,paper,digits,paper_reps,ours,mcse,reps
```

| 欄位 | 內容 |
|---|---|
| `table`、`cell` | 論文的表號與格子名稱 |
| `metric` | 對應 `paper.json` 的 `metrics` |
| `kind` | `mean`（要附 `mcse`）、`proportion`（0 到 1，不寫成百分比）、`exact`（沒有模擬誤差） |
| `paper`、`digits`、`paper_reps` | 論文的數字、印出的小數位數、重複次數 |
| `ours`、`mcse`、`reps` | 我們的數字、蒙地卡羅標準誤、重複次數 |

沒有 `mcse` 的格子留空白或寫 `NA`。任何一列不合規則，工具都會停下並說是第幾行，不會略過。

用 R 寫的時候：

```r
cells <- data.frame(table = "1", cell = "n = 20", metric = "width", kind = "mean",
                    paper = 0.392, digits = 3, paper_reps = 2000,
                    ours = mean(width), mcse = sd(width) / sqrt(length(width)), reps = length(width))
write.csv(cells, "results/comparison.csv", row.names = FALSE)
```

摘要不是單純的平均時（標準差、均方根誤差、百分位數），`mcse` 要用那個摘要自己的蒙地卡羅標準誤，例如用重複抽樣估計。用 Swift 寫的話，附的 `ReplicationKit` 有 `Accumulator`（平均、標準差與兩者的標準誤）和 `Cell`（寫出這個檔）。

## 產生與核對報告

`replication` 在 plugin 的 `scripts/` 裡。

| 命令 | 做什麼 |
|---|---|
| `replication write <單篇的資料夾>` | 產生那一篇的 `results/agreement.md` |
| `replication write <放了好幾篇的資料夾>` | 產生每一篇的報告與總表 `STATUS.md` |
| `replication check <資料夾>` | 只核對。報告過時就以 1 結束，可以放進 CI |
