# research-submission (plugin)

學術投稿須知的一手來源語料庫。完整說明見 [repo README](https://github.com/Academic-Toolkit/research-workflow)。

## 安裝

`research-submission` 依賴 `flow` 與 `propositions`，它們在 `manuscript-tools` marketplace。先註冊它，再安裝：

```
/plugin marketplace add ManuscriptTools/manuscript-tools
/plugin marketplace add Academic-Toolkit/research-workflow
/plugin install research-submission@research-workflow
```

更新時要自動補裝依賴，需要 Claude Code v2.1.319 以上。沒先註冊時新安裝會直接失敗（`Dependency "flow@manuscript-tools" … not found. Is the "manuscript-tools" marketplace added?`），註冊後重新安裝即可；已安裝舊版的人更新後若載入失敗，註冊後在 session 內執行 `/reload-plugins` 補裝。

**已經自己裝了 flow 或 propositions**：自己從 `manuscript-tools` 裝好並啟用、而且與 `research-submission` 在同一個 scope 的依賴，安裝 `research-submission` 時直接沿用，不會另外再裝一份（官方文件：已啟用的依賴不受 allowlist 限制）。還沒裝的依賴，裝的是 `manuscript-tools` 目前的版本。`research-submission` 沒有限制依賴的版本，這兩個 plugin 可以照常更新。

**先前從 `propositions-projects` 裝過的人**：那個 marketplace 在 2026-12-22 改名為 `manuscript-tools`。已經裝好的不必處理，更新 `research-submission` 之後三個 plugin 照常載入（2026-12-22 在隔離環境實測）。要換到新名稱時，先移除舊的再裝新的：

```
/plugin marketplace remove propositions-projects
/plugin marketplace add ManuscriptTools/manuscript-tools
/plugin install flow@manuscript-tools
```

## Skills

| Skill | 何時觸發 |
|---|---|
| `choose-venue` | 判斷哪本（或某一本）適合這篇稿件：用官方規定淘汰、看期刊實際刊了什麼判斷主題契合、比對最接近的前人結果，排序並給投稿順序 |
| `submit-to` | 查詢規定、跨刊對照單一規定、對照已選定期刊的稿件、投稿前驗證 |
| `choose-title` | 為已選定的期刊決定標題：讀該刊全部已刊標題、用腳本量寫法的比例、找前例，提出 2–3 個候選；可選擇把書目存進 Akashic |
| `venue-report` | `choose-venue` 跑完後，把結果做成 `.tex` 與 PDF 報告（逐刊優缺＋由腳本產生的比較表，含 IF 與分區） |
| `add-venue` | 場次尚未收錄 |
| `update-venue` | 場次已收錄、記錄要更動：`verify.py` 回報來源已變動、記錄有缺口或寫錯、重新驗證、每年的指標與研討會換屆 |
| `case-report` | 把病歷寫成去識別化、文獻有據、經對抗式驗證的病例報告（會議摘要或期刊稿）；投稿規定一律讀本語料庫 |

## Scripts

```bash
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/validate.py            # schema + 4 錯誤 / 3 警告 lint
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/verify.py <venue-id>   # 重抓、斷言、比對 hash
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/venue_topic_scan.py --venue <venue-id> --term "<主題>"   # 期刊實際刊了什麼（OpenAlex 標題掃描）
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/sample_review_times.py --issn <ISSN> --preset frontiers --journal-path journals/psychology --year 2025   # 自行估計投稿到接受（非官方）
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/title_census.py --issn <ISSN> --like <詞>   # 該刊全部標題的寫法與比例（Crossref，choose-title 用）
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/venue_table.py <venue-id> ...   # 比較表（IF、分區、接受率、速度、APC），讀記錄產生，不手抄
```

marketplace 維護者用的檢查（在本 repo clone 的根目錄執行；裝好的 plugin 底下沒有 `marketplace.json`）：

```bash
python3 plugins/research-submission/scripts/check_marketplace.py   # 跨 marketplace 依賴要在 allowlist、版本一致（`claude plugin validate` 看不出）
```

## Layout

```
venues/<publisher>/<venue>.yaml   # 語料庫
schema/venue.schema.json          # 形式契約
scripts/{validate,verify}.py
scripts/venue_topic_scan.py      # 期刊實際刊了什麼（OpenAlex 標題掃描，choose-venue 用）
scripts/venue_table.py           # 比較表產生器（venue-report 用）
scripts/title_census.py          # 期刊標題的寫法與比例（Crossref，choose-title 用）
scripts/sample_review_times.py   # 官方未公布審稿速度時，自行抽樣估計（只當估計）
skills/venue-report/templates/   # 報告 .tex 範本
```

依賴：`pyyaml`、`jsonschema`（validate.py）；`verify.py` 只用標準庫；`venue_topic_scan.py` 需要 `pyyaml` 與網路（OpenAlex）。
