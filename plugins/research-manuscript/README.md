# research-manuscript

寫稿階段：把現有的材料寫成一份完整的 APA 7 稿件，Word 與 PDF 由同一份內容產生。完整說明見 [repo README](https://github.com/Academic-Toolkit/research-workflow)。

## Skills

| Skill | 做什麼 |
|---|---|
| `manuscript-create` | 分析做完要寫稿時使用。先盤點每一節有什麼材料，再寫正文；沒有材料的節只寫綱要，只有某人知道的內容留白給他。數字、表、圖由分析程式寫出，引用的文獻先收進 Akashic。產生 Word 與 PDF 後核對兩份相同；共同作者交回 Word 時列出改了哪裡；選定期刊後依 `submit-to` 的核對結果改稿或另出期刊格式。不代為投稿。 |

## 需要的工具

| 工具 | 用途 | 來源 |
|---|---|---|
| Swift 6 | 第一次執行時編譯程式 | macOS：`xcode-select --install`；Linux 與 Windows：[swift.org](https://www.swift.org/install) |
| `akashic` | 書目的來源 | `akashic-mcp` plugin |
| `macdoc` | 產生 Word、排 Word 的引用 | `macdoc` plugin |
| `xelatex`、`biber`、biblatex-apa 套件 | 產生 PDF | TeX Live 或 MacTeX |
| `pdftotext`、`pdfinfo` | 核對 PDF | poppler |
| `soffice`（選用） | 把 Word 轉成 PDF 看版面；沒有時用 Word 看 | LibreOffice |
| `che-axiom-systems:apa7-style` | APA 的文字規則 | `che-axiom-systems` plugin |

這些不宣告成 plugin 的依賴。skill 的第一步是 `research-manuscript doctor`，再確認 `apa7-style` 載得到；除了選用的，缺了哪一個就停下來說明。版面檔用 Times New Roman；電腦沒有這個字型時，改 `layout/apa.tex` 的字型。

整個流程只在 macOS 上測過。Linux 上（Swift 6.1）測過編譯與不產生稿件的測試，沒有測過真的產生 PDF 與 Word；Windows 沒有測過。

## 程式

```
bin/research-manuscript doctor                              # 檢查工具
bin/research-manuscript init <資料夾> --template <範本>       # 建稿件資料夾
bin/research-manuscript references <資料夾>                   # 從 Akashic 匯出正文用到的書目
bin/research-manuscript build <資料夾> [--format <名稱>]       # 產生 PDF；apa 另外產生 Word
bin/research-manuscript check <資料夾> [--final]              # 核對
bin/research-manuscript compare <Word> --snapshot <檔>       # 列出共同作者改了哪裡
```

測試：

```
swift test --package-path plugins/research-manuscript/cli
```

三組測試在缺工具時自動略過：`WholeManuscript` 真的產生稿件，要上面的全部工具；`FilesFromOthers` 要 `zip` 與 `unzip`；`TemplateRFunctions` 要 R 與 `jsonlite`。這個 repo 的 CI 不跑這些測試。測試用的稿件（`cli/Tests/ManuscriptKitTests/Fixtures/sample`）裡，人、數字與研究都是虛構的；參考文獻是真實的文獻。

## 已知的限制

- 只有英文稿件。
- Word 只有 APA 的引用格式。
- 參考文獻在兩邊都排得對的：期刊文章（20 位作者以內）、書、再版的書、一位主編的專書章節、學位論文、有 DOI 的、軟體、沒有日期的。
- macdoc 還排不對、要在 `references/word.json` 更正 Word 的（[PsychQuant/macdoc#394](https://github.com/PsychQuant/macdoc/issues/394)）：兩位以上主編的章節、整本編著、報告的編號、沒有作者的、翻譯書、編印中、21 位以上作者、會議論文集、雜誌、出版者就是作者的、寫了機構的網頁、冒號後面以重音字母開頭的標題、只有兩個字母的名字。
- 同一位作者同一年的兩篇（2020a、2020b）會停下來。同姓的不同作者會被 `check` 擋下，在 `references/word.json` 的 `authors` 加名字縮寫就能通過。縮成「et al.」之後看起來相同的兩篇，在同一個括號裡的順序 Word 與 PDF 可能不同，目前沒有更正的辦法，分成兩個括號寫。
- 每一種格式各有自己的正文時，引用寫在哪一種都會匯出；期刊格式的 PDF 只核對是不是現在的原稿產生的，不核對內容。
- 沒有條列、方程式、註腳與橫放的表。第四個單位以後的上標數字，Times New Roman 沒有那個字。
- 期刊格式的書目只由 biblatex 排，`.bst`、natbib 與 BibTeX 不支援。
- 圖只收 PNG。比一頁高的表會停下來，要拆成兩張。
- 圖、頁首、表格的線是產生 Word 之後補上的，因為 macdoc 還寫不出來（[PsychQuant/macdoc#324](https://github.com/PsychQuant/macdoc/issues/324)）；文章編號與軟體版本也由本程式補。

## Layout

```
bin/research-manuscript                     # 啟動檔：第一次執行時編譯
cli/                                        # Swift 程式與測試
skills/manuscript-create/SKILL.md           # 八個步驟
skills/manuscript-create/template/          # init 複製出去的空白稿件：版面、Word 樣式、各節、給 R 用的函式
```
