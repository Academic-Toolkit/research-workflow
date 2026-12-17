# research-grants

研究計畫的申請書與報告：照補助單位發的範本或表格寫，並逐條核對。完整說明見 [repo README](https://github.com/Academic-Toolkit/research-workflow)。

## Skills

| Skill | 做什麼 |
|---|---|
| `grant-documents` | 寫或核對計畫申請書、計畫書、進度報告、結案報告、成果報告時使用。先把範本的規定逐字落檔，列出每一格問什麼、誰寫；每一格只回答它問的事；縮寫、圖、預算、字型各有規則；最後交出逐條核對表，填表型的文件另交逐格對照。準備到可以交給主持人為止，不代為送出，不代簽名。 |

## 兩層：做法在這裡，規定在別處

這個 plugin 只寫做法，不含任何補助單位的規定（頁數、字數、邊界、表格的欄位）。規定有兩個來源：

- 該補助單位的專屬 skill。它只放那個單位的範本規定，並在開頭指示先載入 `research-grants:grant-documents`。寫文件時兩個一起看：範本明訂的事實以專屬 skill 的規定檔為準，做法以 `grant-documents` 為準。
- 沒有專屬 skill 時，照 `grant-documents` 的 Step 1 在專案資料夾建一份規定檔。

要替一個補助單位做專屬 skill：把每個計畫的範本規定寫成規定檔（逐字引文、出處、查證日期），skill 的描述寫明補助單位的名稱，開頭寫先載入 `research-grants:grant-documents`，不重寫這裡的規則。公開的專屬 plugin 可以加進 `grant-documents` Step 1 的表。

## Layout

```
skills/grant-documents/SKILL.md                         # 八個步驟、各節的規則、踩過的錯
tests/Package.swift                                     # 測試套件（Swift Testing）
tests/Tests/GrantDocumentsTests/                        # 每條規格一個測試，檢查 skill 的規則文字
tests/fixtures/report-with-process-item.md              # 虛構的報告，驗收「逐格對照」用
tests/fixtures/report-with-process-item.expected.md     # 那次驗收預期的結果，不給讀者看
```

測試從 repo 根目錄跑，需要 Swift 6.2 以上的工具鏈（測試用了這一版才有的寫法）：

```
swift test --package-path plugins/research-grants/tests
```

## 不做的事

- 不放任何補助單位的範本或規定。
- 不代為在線上系統送出，不代簽名。
- 不量版面：頁數、字型、字級由寫的人用文書軟體匯出 PDF 後量，量法寫在 skill 裡。
