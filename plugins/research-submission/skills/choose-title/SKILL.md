---
name: choose-title
description: Use when choosing or judging the title of a manuscript for a named journal — "標題怎麼取", "這個標題好嗎", "幫我想標題", "標題會上嗎", "這本期刊的標題都怎麼寫", "what should the title be for <journal>", "is this title typical for <journal>". Reads every title the journal has published (Crossref, all years) with scripts/title_census.py, measures the forms the titles take with closed-list rules, finds the closest published precedents, and proposes two or three titles that each state their form, that form's share in the journal, a precedent and how the venue's title rules are met. Optionally saves the journal's records to an Akashic library (dry run first). Not for choosing the journal — that is choose-venue; checking the rest of a draft against the venue is submit-to.
---

# choose-title

標題要照**目標期刊實際刊過的標題**決定，不照通用建議：同一種寫法在一本期刊常見，在另一本可能很少見。2026-12-12 的實例：沒看該刊標題就給的建議，是兩種在該刊都屬少數的寫法疊在一起；把該刊兩年來全部標題讀過一遍之後，才換成有前例的句型。

要回答的問題與來源：

| 問題 | 唯一來源 |
|---|---|
| 期刊對標題的**規定**（字數、前三字要有主題、縮寫） | 語料庫的 venue 記錄（`submit-to` 讀的那一份），不憑記憶 |
| 該刊標題**實際怎麼寫**、某種寫法占多少 | `scripts/title_census.py` 量出來的數字，不憑印象估 |
| 哪個標題最好 | 你的判斷：寫成判斷，與上面兩種事實分開 |

## Step 0 — 稿件與期刊

- 讀稿件：主要結果是什麼、研究設計、主要比較的兩組（或一組）、結論能說到多強（觀察性研究只能說 associated with）。
- 確認目標期刊有 venue 記錄；沒有就先跑 `add-venue`。從記錄讀出對標題的規定與 ISSN。

## Step 1 — 量該刊的標題

```bash
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/title_census.py --issn <ISSN> --json > census.json
python3 ${CLAUDE_PLUGIN_ROOT}/scripts/title_census.py --issn <ISSN> --like <主題詞> --like <比較的術式>
```

- 預設抓**全部年份**（Crossref，每頁 1000 筆，請求之間至少停 1 秒，最多 50 頁）。同一 ISSN 第二次跑讀本機快取；要更新加 `--refresh`。超過頁數上限時腳本會警告「不完整」，要照實告訴使用者。
- 不能直接連 Crossref 的環境：把經瀏覽器取回的頁存成檔，用 `--from-file`（可重複）讀。有 Akashic 時照 akashic-bootstrap 的 `web-access.md` 取。
- 腳本先排除非研究文章（封閉列舉七類：correction、retraction、letter、announcement、editorial、in-memoriam、untitled），再對每個研究標題判定六種寫法（可多種或沒有）：`colon`、`design-suffix`（冒號後「a … study／analysis／trial／review…」結尾）、`question`、`declarative`（有動詞的陳述句，例如 is associated with、reduces、predicts）、`topic-colon`（冒號前四個字以內的主題）、`versus`。
- `--like` 列出含所有指定字詞的已刊標題，新的在前，是找前例的地方。

**限制要連同數字一起說**：規則是英文標題的規則（English titles only），非英文期刊的比例不可靠；`declarative` 靠動詞清單，會漏也會誤判，看例句核對；只看標題。

## Step 2 — 提出 2–3 個候選

每個候選寫出：

1. 標題本身與字數。
2. 它屬於哪幾種寫法，各寫法在該刊的比例（照 census 的數字）。
3. 最接近的已刊前例（`--like` 找到的實際標題，照抄）。
4. 對照 venue 記錄的標題規定：每一條過或不過。
5. 誇大的風險：標題的說法不能比稿件的結論強。

先給推薦的那一個與理由，再列其他候選；理由區分「該刊的事實」與「你的判斷」。常見取捨：多數寫法（例如「A versus B for C: a … study」）穩，但不顯眼；寫出結果的陳述句在多數期刊是少數，有前例時才用。

## Step 3 — 選用：存進 Akashic

使用者要把該刊書目存進文獻庫時才做；`command -v akashic` 找不到就跳過這一步，不中止。照 akashic-bootstrap 的流程：

1. 先查 store 是否已有該刊與各篇（DOI 已在庫的跳過）。
2. 把 census 讀到的條目組成 `create-entry` 的 JSON，先 **dry run**（`akashic create-entry --file … --dry-run`），把要寫入的筆數與命中的既有 DOI 給使用者看，同意才寫。
3. 只為這一本刊建 venue：`akashic bootstrap-venues --min-occurrences <比這本刊篇數少、又比其他刊名多的數>`，乾跑確認候選只有它。
4. 作者歸戶只用 **exact** 層（`akashic resolve-people` 先看候選，再 `--apply` exact 層）；寬鬆層的配對交給人判斷，不放進批次。
5. `akashic validate`，只提交這次新增的檔案。

## 輸出

- 一段 census 摘要：讀了幾篇、排除幾篇（各類）、字數中位數與四分位、六種寫法的比例。
- 2–3 個候選（Step 2 的五項）與推薦。
- 有做 Step 3 時：寫入幾筆、新建的 venue、歸戶了幾個作者、commit。
