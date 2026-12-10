# 00_import_rawdata.R — 0IM: workbook → one raw CSV per sheet
#
# Reads:  data/rawdata/<workbook>.xlsx   (the only .xlsx there, or the path given as the first argument)
# Writes: data/raw_data/<sheet slug>.csv (UTF-8 with a byte order mark, every cell as text)
#
# Run from the project root (the folder holding the .Rproj):
#   Rscript R/00_import_rawdata.R                       # the only workbook in data/rawdata/
#   Rscript R/00_import_rawdata.R data/rawdata/new.xlsx # a named workbook
#
# raw_data changes the format only. Column names stay as they are, except that an empty header
# becomes unnamed_<column letter>. Renaming, dropping blank rows and splitting tables belong to
# the staging script (01_stage.R), not here.
#
# Sheet name → file name: lowercase; "-" removed; every other run of characters outside a-z0-9
# becomes one "_"; leading and trailing "_" removed; an empty result becomes sheet_<position>.
# Two sheets that end up with the same name stop the script before anything is written.

suppressPackageStartupMessages({
  library(readxl)
  library(readr)
})

RAWDATA_DIR <- "data/rawdata"
RAW_DATA_DIR <- "data/raw_data"

choose_workbook <- function(args) {
  if (length(args) >= 1) {
    if (!file.exists(args[[1]])) stop("workbook not found: ", args[[1]], call. = FALSE)
    return(args[[1]])
  }
  found <- list.files(RAWDATA_DIR, pattern = "^[^~].*\\.xlsx$", full.names = TRUE)
  if (length(found) != 1) {
    stop(
      sprintf("expected exactly one .xlsx in %s, found %d; pass the workbook as the first argument",
              RAWDATA_DIR, length(found)),
      call. = FALSE
    )
  }
  found
}

sheet_slug <- function(name, position) {
  s <- tolower(name)
  s <- gsub("-", "", s, fixed = TRUE)
  s <- gsub("[^a-z0-9]+", "_", s, perl = TRUE)
  s <- gsub("^_+|_+$", "", s, perl = TRUE)
  if (!nzchar(s)) s <- paste0("sheet_", position)
  s
}

column_letter <- function(i) {
  out <- character(0)
  while (i > 0) {
    r <- (i - 1) %% 26
    out <- c(LETTERS[r + 1], out)
    i <- (i - 1) %/% 26
  }
  paste(out, collapse = "")
}

name_empty_headers <- function(d) {
  nm <- names(d)
  empty <- is.na(nm) | !nzchar(nm)
  nm[empty] <- paste0("unnamed_", vapply(which(empty), column_letter, ""))
  names(d) <- nm
  d
}

workbook <- choose_workbook(commandArgs(trailingOnly = TRUE))
sheets <- excel_sheets(workbook)
slugs <- vapply(seq_along(sheets), function(i) sheet_slug(sheets[[i]], i), "")

dup <- unique(slugs[duplicated(slugs)])
if (length(dup) > 0) {
  stop(
    sprintf("sheets share the file name %s: %s",
            paste(dup, collapse = ", "),
            paste(sheets[slugs %in% dup], collapse = ", ")),
    call. = FALSE
  )
}

dir.create(RAW_DATA_DIR, recursive = TRUE, showWarnings = FALSE)
for (i in seq_along(sheets)) {
  d <- read_excel(workbook, sheet = sheets[[i]], col_types = "text", .name_repair = "minimal")
  d <- name_empty_headers(d)
  out <- file.path(RAW_DATA_DIR, paste0(slugs[[i]], ".csv"))
  write_excel_csv(d, out, na = "", quote = "needed")
  message(sprintf("%s -> %s (%d rows)", sheets[[i]], out, nrow(d)))
}
