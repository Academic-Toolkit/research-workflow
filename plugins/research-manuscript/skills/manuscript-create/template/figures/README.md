一張圖一個 PNG 與一個 JSON，檔名就是正文裡的名字：`roc.json` → `::: figure roc`、`{{ref:roc}}`。由分析程式寫出，R 用 `write_figure()`。

```json
{
  "title": "Accuracy of the Two Models",
  "file": "roc.png",
  "alt": "What a reader who cannot see the figure needs to know.",
  "note": "The dashed line is chance.",
  "supplement": false
}
```

`note` 可以不寫；「Note.」由程式加上。`supplement` 是 `true` 時編成 Figure S1、S2。
