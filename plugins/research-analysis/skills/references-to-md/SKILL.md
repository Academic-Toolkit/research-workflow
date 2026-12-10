---
name: references-to-md
description: Use when the full texts of a review or meta-analysis (PDF, DOCX) need to become text before data extraction — "把文獻轉成 md", "PDF 轉 markdown", "用 marker 轉文獻", "全文轉文字好抽數據", "convert the references to markdown", "marker the PDFs". Converts every file under references/<category>/ with marker into references/md/<category>/, writes a per-file report of what was converted and how many table lines each has, and lists the environment problems met before (files kept online only, the library path DOCX needs). Does not extract the data itself.
---

# references-to-md

把一份整合分析或文獻回顧的全文（PDF、DOCX）轉成 Markdown，一個類別資料夾對應一個輸出資料夾，並逐檔確認有沒有轉出。轉成文字之後，抽數據、檢索、核對才能重做、能比對。

本 skill 只管轉檔，**不抽數據**。抽數據時仍以原文為準：轉檔錯的地方（特別是表格）只能對照 PDF 發現。

## Step 0 — 建任務清單

動手前用 TaskCreate 建下面五項，做完一項就標 completed：

| # | 任務 | 類型 | 可略過的情況 |
|---|---|---|---|
| 1 | 確認 `references/` 的類別資料夾與 `.gitignore` | 機械 | — |
| 2 | 確認檔案都在本機（不是只在線上） | 機械 | 檔案不在雲端同步資料夾裡 |
| 3 | 跑轉檔腳本 | 機械 | — |
| 4 | 讀報告，處理沒轉出的檔 | 驗證 | 報告每一列都是 `ok` |
| 5 | 抽查 `table_rows` 為 0 與表格多的檔 | 驗證 | — |

**為什麼要清單**：轉檔跑完印出「converted」不代表每篇都可用。沒轉出的檔、沒抓到表格的檔，要到抽數據時才會發現，那時已經在用錯的文字了。

## Step 1 — 資料夾與 git

```
references/
├── <類別 A>/   ← 例如納入的研究
├── <類別 B>/   ← 例如既有的回顧
└── md/         ← 轉檔輸出，腳本自己建
    ├── <類別 A>/<檔名>/<檔名>.md
    └── _report.tsv
```

- `references/` 底下每個子資料夾（`md` 與 `.` 開頭的除外；指向資料夾的符號連結也算）都會轉，不寫死類別名，新增類別不必改腳本。直接放在 `references/` 的檔不轉，類別底下子資料夾裡的檔也不轉（marker 只讀它拿到的那一層），腳本會在 stderr 逐一列出來，類別裡指向資料夾的連結只點名、不往下找；要轉就把檔移到類別資料夾的第一層。指向檔案的符號連結照一般檔處理。
- 轉出的 Markdown 與抽出的圖，和 PDF 一樣是著作權內容：`references/` 整個放進 `.gitignore`，不進 remote。私有 repo 也一樣。

## Step 2 — 檔案要先在本機

檔案放在 Dropbox 這類雲端同步資料夾時，可能只是**僅線上**的佔位檔：大小看起來正常，內容還在雲端。直接轉會邊下載邊轉，中途失敗或卡住。

- 先確認、必要時先下載。在 Finder 對 `references` 設「離線存取」，之後也不會被系統收回成僅線上。
- 下載很慢時（一個檔幾分鐘）不要硬等，請使用者在 Finder 設離線存取。

## Step 3 — 跑轉檔

把本 skill 的 `scripts/convert_references.sh` 複製到專案的 `scripts/`，從專案根目錄執行：

```bash
bash scripts/convert_references.sh          # 目前目錄就是專案根目錄
bash scripts/convert_references.sh <專案路徑>
```

- 安裝：`uv tool install 'marker-pdf[full]'`。只裝 `marker-pdf` 轉不了 DOCX。動手前先看是不是最新版（`uv tool upgrade marker-pdf`），版本記進 CHANGELOG。
- 用 marker 自己的模型，**預設不開 LLM 輔助**。使用者要求時才在腳本的 marker 指令加 `--use_llm`。用本機模型時接 Ollama：`--use_llm --llm_service marker.services.ollama.OllamaService --ollama_model <模型>`，先 `ollama serve`、`ollama pull` 一個能看圖並輸出 JSON 的通用模型（只做 OCR 的模型不行）。開 LLM 會讓轉檔變慢，也可能改寫數字，要另外抽查。
- 加了 `--skip_existing`：中斷後重跑，只轉還沒轉的檔。反過來說，換過的原檔不會重轉：先刪掉 `references/md/<類別>/<檔名>/` 再跑。
- macOS 上 DOCX 轉檔要用 WeasyPrint，它找不到 Homebrew 的 glib 時會報 `cannot load library 'libgobject-2.0-0'`。腳本在 `brew --prefix` 成功時把 `<prefix>/lib` 放在 `DYLD_FALLBACK_LIBRARY_PATH` 最前面（原本沒設就補上 dyld 預設的 `/usr/local/lib:/usr/lib`）；Homebrew 沒裝 `glib`、`pango` 時先 `brew install pango`。在 shell 裡自己設的 `DYLD_*` 變數到不了腳本：macOS 的 SIP 會在啟動 `/bin/bash` 這類系統程式時拿掉它們。其他平台未驗證。
- 專案在 git 裡時，腳本會先在 stderr 逐一列出 git 沒忽略的路徑（`references/md` 與每個輸入檔）。只忽略 `references/md/` 不夠，PDF 本身也會被列出；`.gitignore` 寫 `references/` 才會整個擋住。

## Step 4 — 讀報告

`references/md/_report.tsv` 一列一個輸入檔：

| 欄位 | 意思 |
|---|---|
| `category` | 類別資料夾 |
| `file` | 檔名 |
| `status` | `ok` 有轉出非空的 `.md`；`MISSING` 沒有；`CONFLICT` 同一類別裡有別的檔主檔名相同（例如 `.pdf` 與 `.docx`、`.png`），marker 會把它們寫進同一個資料夾（主檔名不分大小寫比對；`.bib`、`.txt` 這類 marker 不讀的檔不算） |
| `bytes` | `.md` 的大小 |
| `table_rows` | `.md` 裡以直線符號（pipe）開頭的行數，也就是表格的行數 |

- 結束碼 2 表示有 `MISSING` 或 `CONFLICT`，stderr 會列出是哪些檔。先看錯誤訊息（例如 DOCX 的函式庫路徑），修好之後重跑，已轉好的不會重轉。
- `CONFLICT` 的處理：先改其中一個檔的檔名，再刪掉 `references/md/<類別>/<主檔名>/`，然後重跑。只改檔名不刪輸出，`--skip_existing` 會沿用被覆蓋過的 `.md`，報告列 `ok`，內容卻可能是另一個檔的文字。
- 結束碼 3 表示某些類別 marker 本身失敗（其他類別照轉、報告照寫），stderr 列出是哪幾類。
- `table_rows` 為 0 的檔，抽數據前要對照原文：有時原文本來就沒有表格（結果寫在內文），有時是 marker 沒認出表格。
- 檔案很短的（例如只有幾百 bytes）先打開看，常是只有一頁的聲明或補充材料。

## Step 5 — 記錄

在專案的 CHANGELOG 記：marker 版本、轉了幾個檔、幾個 `ok`、哪些檔抽查過、抽查發現什麼。轉出的檔本身不進 git，所以這份紀錄是唯一留在 repo 裡的證據。

## 不做的事

- 不抽數據、不判斷哪篇該納入。
- 不預設開 LLM，也不架本機 LLM 伺服器。
- 不替使用者下載雲端同步資料夾裡只在線上的檔。
- 不把轉出的文字推上 remote。
