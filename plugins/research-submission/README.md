# research-submission (plugin)

學術投稿須知的一手來源語料庫。完整說明見 [repo README](https://github.com/Academic-Toolkit/research-workflow)。

## 安裝

`research-submission` 依賴 `flow` 與 `propositions`，它們在 `propositions-projects` marketplace。先註冊它，再安裝：

```
/plugin marketplace add PsychQuantHsu/propositions-projects
/plugin marketplace add Academic-Toolkit/research-workflow
/plugin install research-submission@research-workflow
```

更新時要自動補裝依賴，需要 Claude Code v2.1.319 以上。沒先註冊時新安裝會直接失敗（`Dependency "flow@propositions-projects" … not found. Is the "propositions-projects" marketplace added?`），註冊後重新安裝即可；已安裝舊版的人更新後若載入失敗，註冊後在 session 內執行 `/reload-plugins` 補裝。

**已經自己裝了 flow 或 propositions**：自己從 `propositions-projects` 裝好並啟用、而且與 `research-submission` 在同一個 scope 的依賴，安裝 `research-submission` 時直接沿用，不會另外再裝一份（官方文件：已啟用的依賴不受 allowlist 限制）。版本仍要落在 `flow ^0.1.3`、`propositions ^0.24.3` 之內；超出範圍時，依官方文件 `research-submission` 不會載入，`claude plugin list` 會顯示 `Requires "propositions@propositions-projects" ^0.24.3, installed <版本>` 這類訊息（超出範圍的情境沒有實測），要等本 repo 發布放寬範圍的新版。

## Skills

| Skill | 何時觸發 |
|---|---|
| `choose-venue` | 判斷哪本（或某一本）適合這篇稿件：用官方規定淘汰、看期刊實際刊了什麼判斷主題契合、比對最接近的前人結果，排序並給投稿順序 |
| `submit-to` | 查詢規定、跨刊對照單一規定、對照已選定期刊的稿件、投稿前驗證 |
| `venue-report` | `choose-venue` 跑完後，把結果做成 `.tex` 與 PDF 報告（逐刊優缺＋由腳本產生的比較表，含 IF 與分區） |
| `add-venue` | 場次尚未收錄 |
| `update-venue` | 場次已收錄、記錄要更動：`verify.py` 回報來源已變動、記錄有缺口或寫錯、重新驗證、每年的指標與研討會換屆 |
| `case-report` | 把病歷寫成去識別化、文獻有據、經對抗式驗證的病例報告（會議摘要或期刊稿）；投稿規定一律讀本語料庫 |
| `venue-flow` | 想知道一本期刊**已刊出的文章**實際怎麼寫：抽樣、讀全文（章節與段落兩個層級），寫出這本期刊的 Ursatz；文件裡的數字都由腳本從逐篇的閱讀結果算出 |

## Scripts

Ursatz 的兩支腳本會**寫檔**（frame、樣本清單），所以從這個 repo 的工作目錄執行，不用 `${CLAUDE_PLUGIN_ROOT}`：那個路徑指向外掛的快取，寫進去的檔下次更新就不見了，`match` 也認不出全文資料夾是不是在 repo 裡。

```bash
python3 plugins/research-submission/scripts/ursatz_sample.py frame|draw|match <venue-id> ...   # Ursatz 的抽樣：frame（列出取樣窗、依種子排序）、draw（依額度抽）、match（比對下載的全文）
python3 plugins/research-submission/scripts/ursatz_check.py check|render|tabulate <venue-id>   # Ursatz 的檢查（check，加 --complete 檢查是否做完）、文件裡由腳本產生的區塊（render）、各種章節與想法順序的篇數（tabulate）
```

其餘腳本只讀語料庫：

```bash
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/validate.py            # schema + 4 錯誤 / 3 警告 lint
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/verify.py <venue-id>   # 重抓、斷言、比對 hash
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/venue_topic_scan.py --venue <venue-id> --term "<主題>"   # 期刊實際刊了什麼（OpenAlex 標題掃描）
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/sample_review_times.py --issn <ISSN> --preset frontiers --journal-path journals/psychology --year 2025   # 自行估計投稿到接受（非官方）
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
scripts/sample_review_times.py   # 官方未公布審稿速度時，自行抽樣估計（只當估計）
scripts/ursatz_{sample,check}.py   # Ursatz：已刊文章的結構（venue-flow 用）；ursatz_{core,readings,patterns,render}.py 是它們共用的模組
schema/ursatz*.{json,yaml}       # 樣本清單與閱讀結果的 schema、預設標籤表
scripts/venue_files.py           # 哪些 YAML 是 venue 記錄（Ursatz 檔不是）
skills/venue-report/templates/   # 報告 .tex 範本
```

依賴：`pyyaml`、`jsonschema`（validate.py）；`verify.py` 只用標準庫；`venue_topic_scan.py` 需要 `pyyaml` 與網路（OpenAlex）。
