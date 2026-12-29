# research-workflow

研究流程用的 Claude Code plugins，從研究會議紀錄、研究設計、資料分析、寫稿到投稿。共同原則是每個產出都指得回來源：會議紀錄指回逐字稿，投稿規定指回帶時間戳的一手來源快照。

| Plugin | 做什麼 |
|---|---|
| [`research-meetings`](plugins/research-meetings) | 研究會議錄音／逐字稿 → 可溯源的研究會議紀錄（標楷體 .tex → PDF；討論、結論、待辦），每一點指得回逐字稿 |
| [`research-design`](plugins/research-design) | 研究假設說明文件（研究假設一覽）：期刊句式且不宣稱因果、每條分研究假設／依據／統計三層，頁首說明受測者實際做了什麼 |
| [`research-analysis`](plugins/research-analysis) | 一個分析（一個 R 專案）的資料夾與五層資料規範、xlsx → 原樣 CSV 的 R 範本；用 marker 把文獻 PDF／DOCX 轉成 Markdown 並逐檔核對 |
| [`research-manuscript`](plugins/research-manuscript) | 現有材料（研究假設、分析輸出、表、圖、書目）→ 一份完整的 APA 7 稿件，Word 與 PDF 由同一份內容產生並核對；引用的文獻先收進 Akashic；選定期刊後搭配 `submit-to` 調整 |
| [`research-grants`](plugins/research-grants) | 研究計畫的申請書與報告：照補助單位的範本或表格寫並逐條核對（每一格只回答它問的事；縮寫、圖、預算、字型）；不含任何補助單位的規定，各單位的規定由專屬 skill 或專案的規定檔提供 |
| [`research-presentation`](plugins/research-presentation) | 海報／短講的備忘稿：30 秒、約 2 分鐘、4–5 分鐘導覽版（含〔動作〕指示），日文標「漢字（かな）」讀音並附數學記號念法表 |
| [`research-submission`](plugins/research-submission) | 投稿須知的一手來源語料庫（期刊與研討會），投稿前強制現場驗證 |

## Install

```
/plugin marketplace add Academic-Toolkit/research-workflow
/plugin install research-meetings@research-workflow
/plugin install research-design@research-workflow
/plugin install research-analysis@research-workflow
/plugin install research-manuscript@research-workflow
/plugin install research-grants@research-workflow
/plugin install research-presentation@research-workflow
```

`research-submission` 依賴 `flow` 與 `propositions` 兩個 plugin，它們在另一個 marketplace（`manuscript-tools`）。**先註冊那個 marketplace，再安裝 `research-submission`**：

```
/plugin marketplace add ManuscriptTools/manuscript-tools
/plugin install research-submission@research-workflow
```

- 需要 Claude Code v2.1.319 以上（更新時才會自動補裝依賴）。
- 沒先註冊的話，**新安裝會直接失敗**，訊息是 `Dependency "flow@manuscript-tools" … not found. Is the "manuscript-tools" marketplace added?`（2026-12-22 在隔離環境實測）。補救：註冊 `manuscript-tools` 後重新安裝。
- 已經裝了 `research-submission` 0.9.0 或更早版本、更新到 0.10.0 或之後版本的人：依官方文件，缺依賴時 plugin 會載入失敗並顯示 `Dependency "<依賴>" is not installed`；註冊 `manuscript-tools` 後在 session 內執行 `/reload-plugins` 會補裝（更新這個情境本次沒有實測）。
- 依賴的宣告方式與檢查見 `plugins/research-submission/scripts/check_marketplace.py`（`claude plugin validate` 看不出缺 allowlist）。

**已經自己裝了 flow 或 propositions**：自己從 `manuscript-tools` 裝好並啟用、而且與 `research-submission` 在同一個 scope 的依賴，安裝 `research-submission` 時直接沿用，不會另外再裝一份（官方文件：已啟用的依賴不受 allowlist 限制）。還沒裝的依賴，裝的是 `manuscript-tools` 目前的版本。`research-submission` 沒有限制依賴的版本，這兩個 plugin 可以照常更新。

**先前從 `propositions-projects` 裝過的人**：那個 marketplace 在 2026-12-22 改名為 `manuscript-tools`。已經裝好的不必處理，更新 `research-submission` 之後三個 plugin 照常載入（2026-12-22 在隔離環境實測）。要換到新名稱時，先移除舊的再裝新的：

```
/plugin marketplace remove propositions-projects
/plugin marketplace add ManuscriptTools/manuscript-tools
/plugin install flow@manuscript-tools
```

**從舊名遷移**：本 repo 原名 `live-submission-guidelines`，marketplace 原名 `live-submission-guidelines-marketplace`，`research-submission` 原名 `live-submission-guidelines`。GitHub 會把舊 repo URL 轉到新址，但 Claude Code 以 marketplace 的 `name` 識別，所以已安裝舊版的機器要移除舊 marketplace 再加新的：

```
/plugin marketplace remove live-submission-guidelines-marketplace
/plugin marketplace add Academic-Toolkit/research-workflow
/plugin marketplace add ManuscriptTools/manuscript-tools
/plugin install research-submission@research-workflow
```

## research-submission：投稿須知語料庫

學術投稿須知的**一手來源語料庫** —— 期刊與研討會。每筆記錄帶來源 URL、擷取日期、最後驗證日期，以及抽取後內容的 sha256。

投稿須知不該憑模型記憶回答：規定會改、各刊差異細碎，而錯誤的代價不對稱 —— **照著錯的字數上限寫完一整篇稿是不可逆的浪費**。

裝好之後照常問投稿問題即可（「Psychological Methods 字數上限多少」「幫我對照 IMPS 的規定」），`submit-to` skill 會自動接手；問「這篇該投哪」「A 跟 B 哪個適合這篇」時由 `choose-venue` 接手。要把病歷寫成病例報告投稿時，`case-report` skill 會從本語料庫讀該場次的規定。

### 跟 livedocs 的關係：哲學相同，機制相反

繼承 [livedocs](https://github.com/PsychQuant/livedocs) 的 primary-source-first 原則，但**存取策略相反**：

| | livedocs | 本專案 |
|---|---|---|
| 底層變動速度 | 快（套件版本天天動） | **慢**（投稿須知數年不變） |
| 一手來源可機讀？ | 是（25 個 docs host 約 88% 有 `llms.txt`） | **否**（6 家出版社 `llms.txt` **0/6**，半數擋 bot） |
| 策略 | **不存**，每次現查 | **存**，語料庫就是產品 |
| 「live」的意義 | 即時取得最新版 | **驗證存下來的還算不算數** |

livedocs 不能存，因為存了就過時；本專案必須存，因為底層本來就慢、而且抓取成本高。

### 兩種嚴格度

| 情境 | 政策 |
|---|---|
| 瀏覽 / 跨場次比較（「A 和 B 哪個字數寬」） | 讀快照。快、可離線 |
| 選期刊（`choose-venue`） | 排序讀快照；回報淘汰前、開始為第一志願改稿前現場驗證 |
| **實際準備投稿** | **強制現場驗證**；記錄過期不得靜默通過 |

投稿前是唯一「錯了會很貴」的時刻。平常寬鬆、關鍵時刻嚴格，優於一律嚴格（難用）或一律寬鬆（危險）。

### 為什麼 provenance 這麼囉嗦

因為天真的做法會**安靜地說謊**。實測 APA：

```
200      212 bytes  sha256:8bd329e5869bd8e0  /pubs/journals/met/submit
200      212 bytes  sha256:8bd329e5869bd8e0  /pubs/journals/met
200      212 bytes  sha256:8bd329e5869bd8e0  apastyle.apa.org/jars/quantitative
```

三個不同頁面回**同一個 hash**，內容是 Incapsula bot 挑戰頁，狀態碼是 **200 而非 403**。對 HTTP body 取 hash 做 freshness 檢查，會永遠回報「沒變動、仍然新鮮」，而它監看的是一個空殼 —— **比沒有檢查更危險，因為它製造虛假信心**。

所以 schema 強制：hash 算在**抽取後純文字**上、每個權威來源必須有 `fetch.validity` 斷言、跨來源 hash 相同視為**故障**。

### 已收錄

| ID | 類型 | 狀態 |
|---|---|---|
| `apa/psychological-methods` | journal | 4 來源，2026-08-03 |
| `psychometric-society/imps` | conference | 3 來源，2026-08-03（cycle 2026 已辦畢） |
| `sage/global-spine-journal` | journal | 2 來源，2026-10-05（已不收病例報告） |
| `toa/spring-meeting` | conference | 6 來源，2026-10-05（中華民國骨科醫學會春季會；cycle 2026 已辦畢；摘要字數只在登入後表單） |
| `tpa/annual-meeting` | conference | 4 來源，2026-08-08 |
| `asa/jasa` | journal | 10 來源，2026-10-08 |
| `rss/jrss-series-b` | journal | 10 來源，2026-10-08 |
| `rss/jrss-series-c` | journal | 10 來源，2026-10-08 |
| `biometrika-trust/biometrika` | journal | 8 來源，2026-10-08 |
| `ims/annals-of-statistics` | journal | 17 來源，2026-10-08 |
| `psychometric-society/psychometrika` | journal | 25 來源，2026-10-08 |

需求驅動 —— 有人要投才加。收錄新場次用 `add-venue` skill；更新已收錄的記錄用 `update-venue` skill。

### 開發

```bash
python3 plugins/research-submission/scripts/validate.py          # schema + lint
python3 plugins/research-submission/scripts/verify.py [venue-id] # 新鮮度驗證
```

設計理由、實測發現與未決事項見 [`SCHEMA.md`](SCHEMA.md)。

### 維護：依賴的版本

`research-submission` 沒有設 `flow` 與 `propositions` 的版本範圍：還沒裝的，裝的是 `manuscript-tools` 目前的版本；已經裝好的，沿用原本的版本。這是刻意的（#49，2026-12 以 Claude Code 2.1.353 實測）：

- 範圍寫在 `.claude-plugin/marketplace.json` 的條目裡沒有作用，所以不寫。
- 範圍寫在 `plugin.json` 才有作用，但也會限制使用者自己裝的 `flow` 與 `propositions`，例如 `^0.24.3` 會讓 `propositions` 停在 0.24.x。

`flow` 或 `propositions` 出了不相容的版本時，修 `research-submission` 並發新版：

1. 用出問題的那一版依賴，在隔離的設定目錄（`CLAUDE_CONFIG_DIR`）試過修好的 `research-submission`；測試套件不會載入依賴，跑測試看不出相容性。
2. 同時升 `.claude-plugin/marketplace.json` 條目與 `plugins/research-submission/.claude-plugin/plugin.json` 的版本。
3. 跑 `python3 plugins/research-submission/scripts/check_marketplace.py` 與 `python3 -m unittest discover -s plugins/research-submission/tests`。
4. 在發版說明請使用者一起更新 `flow` 與 `propositions`：更新 `research-submission` 不會連帶更新已經裝好的依賴（同樣實測過）。

真的需要範圍時，先看 #49 的實測結果。

### 現況（v0.5.0）

**可用，但年輕。** 一個 schema、三支腳本（`validate.py`、`verify.py`、`venue_topic_scan.py`）、四個 skill（`choose-venue`、`submit-to`、`add-venue`、`case-report`），全部驗證過（含反例測試）。尚未決定的事誠實列在 `SCHEMA.md` 末尾 —— 主要是抽取器尚未定版（故 `extracted_sha256` 目前為 `null`）、以及是否需要 MCP server（目前判斷不需要）。

MIT License.
