## Why

統計論文常以模擬研究支持主張，但重做一次時，論文漏寫設定、表格只印兩三位小數、兩邊都有模擬誤差，「看起來差不多」不算證據；數字對不上時，又容易太快說論文有錯。這個 marketplace 沒有管這件事的 plugin（issue #61）。

## What Changes

- 新增 plugin research-replication，內含兩個 skill：paper-replicate（重現一篇論文的模擬研究）與 paper-error-check（在說「論文有錯」之前核對說法）。不依賴特定的統計套件。
- 新增判定工具 replication（Swift）：讀 `paper.json` 與 `results/comparison.csv`，逐格給出一致、差距微小、精度不足或不一致，產生報告。
- 新增指令 `scripts/replication`：macOS 下載簽章並公證過的執行檔，核對後才執行；Linux 與 Windows 從附的原始碼建置。
- 附判定規則、`paper.json` 與規格的範本，以及一篇虛構的論文和它完整的重現。
- marketplace 新增一個項目；repo 的 README 的 plugin 表新增一列；CI 多跑兩組 Swift 測試。

## Non-Goals (optional)

- 不收集或下載論文全文，不代為聯絡作者，不到作者的 repo 開 issue。
- 不提供任何統計計算；模擬由使用者用自己的語言與套件寫。
- plugin 的內容不點名任何一篇真實論文有錯。
- 不做英文版。

## Capabilities

### New Capabilities

- `replication-tool`: the `replication` command of the research-replication plugin — which folders it handles, which input files it reads, how it fails, what the four verdicts mean, and how the command is obtained on each platform.
- `paper-replicate`: the skill that reproduces the simulation study of one paper, the rules and templates it ships with, and the fictional paper that demonstrates it.
- `paper-error-check`: the skill that checks a claim that a paper is wrong before anyone is told.

### Modified Capabilities

(none)

## Impact

- Affected specs: replication-tool, paper-replicate, paper-error-check
- Affected code:
  - New: plugins/research-replication/.claude-plugin/plugin.json
  - New: plugins/research-replication/README.md
  - New: plugins/research-replication/ReplicationKit/
  - New: plugins/research-replication/scripts/replication
  - New: plugins/research-replication/scripts/release.sh
  - New: plugins/research-replication/skills/paper-replicate/
  - New: plugins/research-replication/skills/paper-error-check/
  - New: plugins/research-replication/examples/fictional-paper/
  - New: plugins/research-replication/tests/
  - Modified: .claude-plugin/marketplace.json
  - Modified: README.md
  - Modified: .gitignore
  - Modified: .github/workflows/tests.yml
