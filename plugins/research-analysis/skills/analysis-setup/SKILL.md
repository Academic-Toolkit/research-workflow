---
name: analysis-setup
description: Use when setting up or tidying the folder of one data analysis (one R project) — "整理資料", "資料夾怎麼放", "建分析專案", "把 xlsx 轉成 CSV", "raw data 跟整理後的資料要分開", "data 要放哪", "set up the analysis folder", "organise the data layers". Decides where the R project root goes, lays out the five data layers (rawdata, raw_data, staged_data, transformed_data, processed_data) and what each may change, names scripts by stage with a header stating what they read and write, says what goes into git, and gives the checks to run afterwards. Ships 00_import_rawdata.R, which turns every sheet of a received workbook into a raw CSV. Does not decide what the analysis computes.
---

# analysis-setup

一個 analysis（一個 R 專案）的資料夾、資料分層、腳本與驗證。目標是任何人打開這個資料夾，都說得出每個檔案從哪裡來、能不能改、怎麼重跑。

本 skill 只管結構與轉檔規則，**不決定分析要算什麼**。`transformed_data` 與 `processed_data` 的內容由分析本身決定。

## Step 0 — 建任務清單

動手前用 TaskCreate 建下面五項，做完一項就標 completed：

| # | 任務 | 類型 | 可略過的情況 |
|---|---|---|---|
| 1 | 決定 R 專案根目錄 | 判斷 | 已有 `.Rproj` |
| 2 | 建資料夾、把原檔放進 `data/rawdata/` | 機械 | — |
| 3 | 複製範本、寫各層腳本 | 機械＋判斷 | — |
| 4 | 設 `.gitignore`、確認 repo 可見度 | 機械 | — |
| 5 | 跑 Step 5 的四項驗證並寫進 CHANGELOG | 驗證 | — |

**為什麼要清單**：最常漏的是第 5 項。轉檔跑完就以為做完了，筆數沒對、重跑沒試，錯在下一層才被發現。

## Step 1 — R 專案的根目錄放哪裡

先決定 `.Rproj` 放在哪一層，`data/`、`R/`、`output/` 都放在那一層底下。

| 資料夾的性質 | R 專案根目錄 |
|---|---|
| 整個資料夾就是這份分析 | 最上層 |
| 以文件為主（論文、計畫書、通信），分析只是其中一部分 | `analysis/` |

路徑一律從 R 專案根目錄寫起（`data/raw_data/…`），不寫 `../`、`setwd()` 或絕對路徑。

## Step 2 — 五層資料（封閉列舉）

資料夾名就是層名。下表是**封閉列舉**：只有這五層，不得依性質相似類推第六層；不知道該放哪一層的檔，先問。

| 資料夾 | 放什麼 | 能改什麼 |
|---|---|---|
| `data/rawdata/` | 收到的原檔（xlsx、問卷匯出檔） | 什麼都不改；拿到新版就直接覆蓋，再重跑腳本 |
| `data/raw_data/` | 原樣匯入：一張工作表一個 CSV | 只換格式，內容原樣；欄名照舊，只有空白欄名改成 `unnamed_<欄字母>` |
| `data/staged_data/` | 整理後的表 | 只改欄名（snake_case）、去掉整列空白的列與整欄空白的無名欄、把一張工作表裡的兩張表拆開；不合併、不計算 |
| `data/transformed_data/` | 套上分析邏輯的表 | 定最終欄位、做計算，仍是一列一筆 |
| `data/processed_data/` | 衍生結果 | 模型結果、彙總表；圖表與報告放 `output/` |

還沒用到的層不必先建資料夾。

## Step 3 — 腳本

- 放在 `R/`，依階段編號：`00_import_rawdata.R`（rawdata → raw_data）、`01_stage.R`（raw_data → staged_data）、`02_transform.R`……
- 每支腳本開頭寫明它讀什麼、寫什麼（`# Reads:` 與 `# Writes:` 兩行），讀者不必讀程式就知道資料怎麼流。
- 一支腳本只寫自己那一層，不回頭改上一層。
- `00_import_rawdata.R` 用本 skill 的範本（`templates/00_import_rawdata.R`），複製到 `R/` 後從 R 專案根目錄執行：

  ```bash
  Rscript R/00_import_rawdata.R                        # data/rawdata/ 裡唯一的 xlsx
  Rscript R/00_import_rawdata.R data/rawdata/new.xlsx  # 指定檔案
  ```

  它把每張工作表全部讀成文字，寫成 UTF-8 加 BOM 的 CSV（Excel 開中文不亂碼）。讀成文字的意思：文字格原樣（`007` 不會變成 `7`），數字格變成它的文字寫法，日期格變成 Excel 的序號（2020-01-02 寫成 `43832`），要日期就在 staged 那一層轉。空的工作表寫出只有 BOM 的檔。沒給引數時，它只認 `data/rawdata/` 裡副檔名是 `.xlsx`（大小寫都算）、檔名不以 `~$`（Excel 開著時的鎖定檔）或 `.` 開頭的檔。工作表名轉檔名的規則：轉小寫、去掉 `-`、其他非英數字元變成 `_`；轉完是空的（例如全中文的工作表名）就用 `sheet_<第幾張>`；兩張工作表轉成同一個檔名時，什麼都不寫就停下。原檔裡改名或刪掉的工作表，舊的 CSV 不會自動刪：重跑前自己清掉 `data/raw_data/`，再看 `git diff`。

**範本的語言**：預設給 R。Swift 是另一個偏好的語言；Python 只在專案有特殊必要時才用（例如合作者只會 Python，或某個套件只有 Python 版）。

## Step 4 — git 與隱私

| 進 git | 不進 remote |
|---|---|
| `R/` 的腳本、`raw_data` 以下各層的 CSV、`.Rproj`、README、CHANGELOG | `data/rawdata/` 的原檔、文獻全文與它的轉檔、含個資的檔 |

- 用 `.gitignore` 擋：`*.xlsx`、`*.pdf`、`*.docx`、`references/`（文獻全文與轉檔）、`.Rproj.user/`、`.Rhistory`、`.RData`。
- `raw_data` 的 CSV 是原檔的**逐格複本**：原檔不能公開的地方，`raw_data` 也不能。原檔只因為是 xlsx 才擋，內容可以公開時，CSV 才進 remote。
- 推之前確認 repo 的可見度。CSV 若含受試者或病人的個資，私有 repo 也不放。
- 收到的資料原樣寫進 CSV：開頭是 `=`、`+`、`-`、`@` 的格子，用 Excel 直接開時會被當成公式執行。來源不明的資料用 Excel 的「匯入」並指定欄位為文字，或先在 R 裡看過。

## Step 5 — 驗證

每改一層就跑這四項，結果寫進 CHANGELOG：

1. **筆數**：每個 CSV 的列數對照原檔（工作表的非空列數、整理後各表的筆數）。
2. **重跑結果不變**：從 `00_` 依序重跑全部腳本，`git diff` 應該是空的。不空就是腳本不穩定，先查原因。
3. **BOM**：每個 CSV 開頭是 `EF BB BF`（`head -c 3 file.csv | xxd`）。
4. **檔名對檔案**：用表格裡的檔名去對資料夾裡的檔案（例如對 PDF）時，兩邊都先做 Unicode NFC 正規化。macOS 的檔名常是拆開的形式（NFD），`é` 這類字直接比對會對不上。

## 不做的事

- 不決定 `transformed_data` 要算什麼、用什麼模型。
- 不改 `data/rawdata/` 的原檔。
- 不替使用者決定要不要把資料推上 remote。
