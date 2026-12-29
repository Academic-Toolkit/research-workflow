# 分析結果 → 稿件讀的檔案。在分析程式裡 source() 這個檔，數字就不必手打。
#   write_value("NBoys", 412)                       → values/values.csv，正文寫 {{NBoys}}
#   write_table("fit", title, header, rows, note)    → tables/fit.json，正文放 ::: table fit，提到它寫 {{ref:fit}}
#   write_figure("roc", title, "roc.png", alt, note) → figures/roc.json，圖檔另外存成 figures/roc.png
# 文字裡的標記：*p* 是斜體，\\* 是印出來的星號（R 字串裡寫兩個反斜線）。"-" 開頭的負數會換成 −。
# 需要 jsonlite。路徑相對於 MANUSCRIPT_DIR，預設是工作目錄底下的 manuscript/。

MANUSCRIPT_DIR <- Sys.getenv("MANUSCRIPT_DIR", "manuscript")

# 數字不寫成 1e+05；負號換成 U+2212；0.1--0.3 這種範圍的第二個負號也換。
.number <- function(x) if (is.numeric(x)) vapply(x, function(v) format(v, scientific = FALSE, trim = TRUE, digits = 15), "") else as.character(x)
.minus <- function(x) {
  x <- gsub("(?<=[0-9])--(?=[0-9.])", "\u2013-", .number(x), perl = TRUE)
  gsub("(^|[ (\\[=<>,\u2013])-(?=[0-9.])", "\\1\u2212", x, perl = TRUE)
}
.quoted <- function(x) paste0('"', gsub('"', '""', x, fixed = TRUE), '"')

.read_values <- function(path) {                                              # read.csv(path) drops rows with "\u2212" in a C locale
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  utils::read.csv(text = sub("^\ufeff", "", lines), colClasses = "character", encoding = "UTF-8")
}

write_value <- function(name, value, file = "values.csv") {
  stopifnot(length(name) == 1, length(value) == 1, grepl("^[A-Za-z][A-Za-z0-9_]*$", name), !is.na(value))
  path <- file.path(MANUSCRIPT_DIR, "values", file)
  old <- if (file.exists(path)) .read_values(path) else data.frame(name = character(), value = character())
  new <- rbind(old[old$name != name, ], data.frame(name = name, value = .minus(value)))
  new <- new[order(new$name), ]
  writeLines(enc2utf8(c('"name","value"', paste(.quoted(new$name), .quoted(new$value), sep = ","))), path, useBytes = TRUE)
}

write_table <- function(name, title, header, rows, note = NULL, supplement = FALSE) {
  if (!is.data.frame(rows) && !is.matrix(rows)) stop("rows 要是 data.frame 或 matrix")
  named <- if (is.data.frame(rows)) is.character(attr(rows, "row.names")) else !is.null(rownames(rows))
  if (named) stop("列名不會印出來，把它放進第一欄")
  stopifnot(!anyNA(rows))
  # as.matrix() would pad numbers with spaces.
  rows <- if (is.data.frame(rows)) do.call(cbind, lapply(unname(as.list(rows)), .minus)) else matrix(.minus(rows), nrow = nrow(rows))
  stopifnot(length(header) == ncol(rows))
  body <- lapply(seq_len(nrow(rows)), function(i) as.list(rows[i, ]))
  .write_json(file.path("tables", paste0(name, ".json")),
              list(title = title, header = as.list(header), rows = body, note = note, supplement = supplement))
}

write_figure <- function(name, title, file, alt, note = NULL, supplement = FALSE) {
  .write_json(file.path("figures", paste0(name, ".json")),
              list(title = title, file = file, alt = alt, note = note, supplement = supplement))
}

.write_json <- function(path, x) {
  x <- x[!vapply(x, is.null, TRUE)]
  writeLines(jsonlite::toJSON(x, auto_unbox = TRUE, pretty = TRUE), file.path(MANUSCRIPT_DIR, path), useBytes = TRUE)
}
