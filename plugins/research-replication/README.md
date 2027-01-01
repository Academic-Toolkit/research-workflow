# research-replication

重現論文的模擬研究，並在說「論文有錯」之前先核對。模擬用 R、Python、Swift 或其他語言寫都可以，不限定統計套件。

```
/plugin marketplace add Academic-Toolkit/research-workflow
/plugin install research-replication@research-workflow
```

## Skills

| Skill | 做什麼 |
|---|---|
| `paper-replicate` | 重現一篇論文的模擬研究：確認做得成、寫規格、依公式實作、**在正式模擬之前訂好門檻並 commit**、跑模擬、和作者的程式對照、逐格判定、查落差的原因。 |
| `paper-error-check` | 核對「這篇論文、公式或套件有錯」的說法：找到原文、另外算一次、替作者找說得通的解釋，每一條給確認、部分成立、只是推論或推翻。只擬稿，不代為聯絡作者。 |

想先看結果長什麼樣子，讀 [examples/fictional-paper](examples/fictional-paper)：一篇虛構的論文，以及它的規格、門檻、模擬、[逐格判定](examples/fictional-paper/results/agreement.md)與[發現](examples/fictional-paper/results/README.md)。

## 判定工具

論文印的數字有模擬誤差，還經過四捨五入，所以「看起來差不多」不算證據。`replication` 替表格的每一格算出差距與它的標準誤，再給四種判定之一：

| | 能確定差距很小 | 不能確定 |
|---|---|---|
| **測不到差距** | 一致 | 精度不足 |
| **測得到差距** | 差距微小 | 不一致 |

定義、門檻怎麼訂、檔案的欄位見[比較方法](skills/paper-replicate/references/method.md)。

skill 會自己執行它。要手動執行時，clone 這個 repo，在 repo 的根目錄：

```bash
plugins/research-replication/scripts/replication write plugins/research-replication/examples/fictional-paper
```

第一次執行會先取得工具，之後直接使用：

| 系統 | 怎麼取得 | 需要先裝 |
|---|---|---|
| macOS 14 以上 | 從 GitHub release 下載簽章並公證過的執行檔，核對 SHA-256 與簽章之後才執行 | 不需要 |
| Linux | 從附的原始碼建置，約一到數分鐘 | [Swift](https://www.swift.org/install) 6.0 以上 |
| Windows | 同 Linux，在 Git Bash 裡執行。**沒有在 Windows 上測過** | Swift 6.0 以上、Git |

工具放在 `~/.cache/research-replication`（`XDG_CACHE_HOME` 或 `REPLICATION_CACHE` 可以換位置），每個版本、系統與處理器各一份，刪掉之後會重新取得。

下載不成而又不能建置時，它會停下來說明原因，不會略過判定。

## 不做的事

- 不收集、不下載論文全文。
- 不代為寄信，不到作者的 repo 開 issue。
- 不提供統計計算。模擬由你用自己的套件寫。

## Layout

```
skills/paper-replicate/        # 九個步驟、判定規則、落差的排除順序、範本
skills/paper-error-check/      # 五個步驟、四種結論
scripts/replication            # 取得判定工具並執行
scripts/release.sh             # 維護者用：建置、簽章、公證
ReplicationKit/                # 判定工具的原始碼與測試（Swift，沒有外部相依）
examples/fictional-paper/      # 虛構的論文與完整的重現
tests/                         # 檢查指令、skill 的文字與示範
```

`skills/*/evals/evals.json` 是 skill 的測試情境，比較有 skill 與沒有 skill 的回答。其中兩題用示範的 `PAPER.md`，答案就寫在示範的其他檔案裡。跑之前，從給測試者的副本刪掉 `SPEC.md`、`paper.json`、`results/` 與 `paper/`，只留 `PAPER.md`。

測試從 repo 根目錄跑。`tests` 需要 Swift 6.2 以上；有 R 時會多檢查一項：重跑示範的模擬，結果要相同。

```bash
swift test --package-path plugins/research-replication/ReplicationKit
swift test --package-path plugins/research-replication/tests
```
