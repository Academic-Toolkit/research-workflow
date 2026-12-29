一張表一個 JSON，檔名就是正文裡的名字：`fit.json` → `::: table fit`、`{{ref:fit}}`。由分析程式寫出，R 用 `write_table()`。

```json
{
  "title": "Fit of the Two Models",
  "header": ["Model", "*df*", "*b*|[95% CI]"],
  "rows": [["One", "5", "−0.10\\* [−0.20, −0.01]"], ["> Two", "120", "Reference"]],
  "note": "CI = confidence interval. \\**p* < .05.",
  "supplement": false
}
```

- `header` 裡的 `|` 把欄標題分成兩行；格子開頭的 `> ` 是縮排一層；`\\*`（JSON 裡寫兩個反斜線）是印出來的星號。
- 每一列的格數要和 `header` 相同；沒有值的格子寫 `""`。
- `note` 可以不寫；「Note.」由程式加上。`supplement` 是 `true` 時編成 Table S1、S2。
