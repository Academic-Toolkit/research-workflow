## Why

研究計畫的申請書與報告多半照補助單位的範本或表格填，常見的錯是寫的內容與表格要的不一樣（成果格混進過程、多寫表格沒問的類別、字型落到表格預設值、縮寫前後不一致）。這個 marketplace 沒有管這類文件的 plugin，通用的做法也不該綁在單一機構上（issue #45）。

## What Changes

- 新增 plugin research-grants，內含 skill grant-documents：研究計畫的申請書、進度報告、結案報告與成果報告怎麼照範本寫與核對，不含任何補助單位的數字或表格引文。
- skill 規定兩層的分工：全域的 grant-documents 管做法，各補助單位的專屬 skill 只放該單位的範本規定；兩個一起看，指示是雙向的。
- 新增「貼合每一格的要求」：章節對照表多一欄「這一格問什麼」，每一格只回答它問的，核對表有逐格對照。
- 新增 Swift 測試套件，檢查 skill 的規則文字；這是這個 repo 的第一個 Swift 套件。
- marketplace 新增一個項目；repo 的 README 的 plugin 表新增一列。

## Non-Goals (optional)

- 不放任何補助單位的範本規定（頁數、字數、邊界、表格引文）；那些屬於各單位的專屬 plugin。
- 不改任何專屬 plugin；它們補上「先載入全域 skill」的指示由各自的 repo 追蹤。
- 不做量測工具（版心佔比、縮寫計次、逐格對照的自動化）。
- 不寫 design：做法已在 issue 的 Decision 留言定案，沒有待選的方案。

## Capabilities

### New Capabilities

- `grant-documents`: the grant-documents skill of the research-grants plugin — what its text SHALL contain (workflow, where template rules come from, reports, field fit, body-text rules, fonts, check table), that it carries no funder-specific facts, and how the plugin is registered in the marketplace.

### Modified Capabilities

(none)

## Impact

- Affected specs: grant-documents
- Affected code:
  - New: plugins/research-grants/.claude-plugin/plugin.json
  - New: plugins/research-grants/README.md
  - New: plugins/research-grants/skills/grant-documents/SKILL.md
  - New: plugins/research-grants/tests/Package.swift
  - New: plugins/research-grants/tests/Tests/GrantDocumentsTests/GrantDocumentsTests.swift
  - New: plugins/research-grants/tests/fixtures/report-with-process-item.md
  - New: plugins/research-grants/tests/fixtures/report-with-process-item.expected.md
  - Modified: .claude-plugin/marketplace.json
  - Modified: README.md
  - Modified: .gitignore
