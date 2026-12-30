## Why

分析做完之後，要把假設、分析輸出、表、圖與書目寫成一篇完整的 APA 稿件，目前這個 marketplace 沒有 skill 做這件事：`research-submission` 從選定期刊之後才開始，`flow` 與 `propositions` 管論證與段落，不產生 Word 或 PDF。手做時常見的錯是 Word 與 PDF 內容不同步、數字手抄抄錯、書目與正文的軟體版本不同、沒有材料的章節被寫成看起來完成的段落（issue #58）。

## What Changes

- 新增 plugin research-manuscript，內含 skill manuscript-create：從盤點材料到產生、核對一份 APA 7 稿件，Word 與 PDF 由同一份內容產生。
- 新增一支 Swift 程式：讀稿件資料夾，從 Akashic 匯出引用的書目，用 biblatex-apa 產生 PDF、用 macdoc 產生 Word，核對兩份相同，並比對共同作者交回的 Word。
- 新增空白稿件的範本，包含給 R 分析程式用的寫檔函式。
- 選定期刊之後，`submit-to` 只核對，改稿與期刊格式由 manuscript-create 做。
- marketplace 新增一個項目；repo 的 README 的 plugin 表新增一列。

## Non-Goals (optional)

- 不投稿，不代寫只有作者能聲明的事。
- 不改 `submit-to`；兩者的分工寫在 manuscript-create。
- 不支援 APA 以外的 Word 引用格式、條列、方程式、註腳、橫放的表、中文稿件。
- 不發布簽章過的執行檔；第一版由使用者的 Swift 編譯。
- 不寫 design：做法已在 issue 的 Decision 留言定案。

## Capabilities

### New Capabilities

- `manuscript-create`: the manuscript-create skill of the research-manuscript plugin and its program — how a manuscript folder is started and written, how its references come from Akashic, how the Word file and the PDF are made from one source and compared, how a returned Word file is compared, how a journal format is added, and how the plugin is registered in the marketplace.

### Modified Capabilities

(none)

## Impact

- Affected specs: manuscript-create
- Affected code:
  - New: plugins/research-manuscript/.claude-plugin/plugin.json
  - New: plugins/research-manuscript/README.md
  - New: plugins/research-manuscript/bin/research-manuscript
  - New: plugins/research-manuscript/cli/Package.swift
  - New: plugins/research-manuscript/cli/Sources/ManuscriptKit
  - New: plugins/research-manuscript/cli/Sources/research-manuscript/Main.swift
  - New: plugins/research-manuscript/cli/Tests/ManuscriptKitTests
  - New: plugins/research-manuscript/skills/manuscript-create/SKILL.md
  - New: plugins/research-manuscript/skills/manuscript-create/template
  - Modified: .claude-plugin/marketplace.json
  - Modified: README.md
