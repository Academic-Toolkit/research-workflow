# research-analysis

資料分析階段的工作，以一個 analysis（一個 R 專案）為單位。完整說明見 [repo README](https://github.com/Academic-Toolkit/research-workflow)。

## Skills

| Skill | 做什麼 |
|---|---|
| `analysis-setup` | 建分析專案或整理資料時使用：R 專案根目錄放哪裡、五層資料各自能改什麼、腳本依階段編號、什麼進 git、做完怎麼驗證。附 `00_import_rawdata.R` 範本：把收到的 xlsx 每張工作表原樣轉成一個 CSV。 |
| `references-to-md` | 把整合分析或文獻回顧的全文（PDF、DOCX）用 marker 轉成 Markdown，一個類別資料夾對應一個輸出資料夾，逐檔報告有沒有轉出、轉出幾列表格。 |

## Layout

```
skills/analysis-setup/SKILL.md                         # 資料夾、分層、腳本、git、驗證
skills/analysis-setup/templates/00_import_rawdata.R    # xlsx → data/raw_data/<工作表>.csv
skills/references-to-md/SKILL.md                       # 轉檔流程與已知問題
skills/references-to-md/scripts/convert_references.sh  # references/<類別>/ → references/md/<類別>/
tests/                                                 # python3 -m unittest discover -s tests
```

依賴：R（readxl、readr）；轉檔要 `marker-pdf[full]`（只裝 `marker-pdf` 轉不了 DOCX），DOCX 在 macOS 要 Homebrew 的 glib 與 pango。測試另外用 R 的 writexl 與 openxlsx（只有一個測試要 openxlsx），沒有時那幾個測試會略過並寫出缺什麼。

## 不做的事

- 不寫 `transformed_data` 與 `processed_data` 的腳本：算什麼由每個分析決定。
- 不預設開 LLM 輔助轉檔，也不架本機 LLM。
- 不替使用者下載雲端同步資料夾裡只在線上的檔。
