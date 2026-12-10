# 00_import_rawdata.R — 0IM: workbook → one raw CSV per sheet
#
# Reads:  data/rawdata/<workbook>.xlsx   (the only workbook there, or the path given as the first argument;
#                                         .xlsx in any case, not starting with "~$" (Excel lock) or ".")
# Writes: data/raw_data/<sheet slug>.csv (UTF-8 with a byte order mark, every cell as text)
#
# Run from the project root (the folder holding the .Rproj):
#   Rscript R/00_import_rawdata.R                       # the only workbook in data/rawdata/
#   Rscript R/00_import_rawdata.R data/rawdata/new.xlsx # a named workbook
#
# raw_data changes the format only. Columns are read from column A of the sheet. Column names stay as
# they are, except that an empty header becomes unnamed_<column letter>, the letter of its column on
# the sheet; leading columns that hold nothing (an empty string counts as nothing) are dropped. Every cell is read as text:
# a number becomes its text form, a date becomes its Excel serial number (2020-01-02 -> 43832).
# A sheet with no cells becomes a file holding only the byte order mark. CSVs of sheets that no
# longer exist are not deleted. Renaming, dropping blank rows and splitting tables belong to the
# staging script (01_stage.R), not here.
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
  # list.files() leaves out names starting with "." (AppleDouble files such as ._a.xlsx)
  found <- list.files(RAWDATA_DIR, pattern = "\\.xlsx$", ignore.case = TRUE, full.names = TRUE)
  found <- found[!startsWith(basename(found), "~$")]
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

# Reading from column A (the row is left to readxl, which skips leading empty rows) makes a column's
# position its column on the sheet, so the letter of an empty header needs no second read. readxl
# keeps a leading column that holds only empty strings, and keeps none that holds no cell at all;
# dropping every leading column with nothing in it treats both the same.
read_sheet <- function(workbook, sheet) {
  d <- read_excel(
    workbook, sheet = sheet, range = cell_limits(c(NA, 1), c(NA, NA)),
    col_types = "text", .name_repair = "minimal"
  )
  if (ncol(d) == 0) return(d)
  nm <- names(d)
  empty <- is.na(nm) | !nzchar(nm)
  nm[empty] <- paste0("unnamed_", vapply(which(empty), column_letter, ""))
  names(d) <- nm
  blank <- empty & vapply(d, function(x) all(is.na(x) | !nzchar(x)), logical(1))
  lead <- cumprod(blank) == 1
  d[, !lead, drop = FALSE]
}

BOM <- as.raw(c(0xef, 0xbb, 0xbf))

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
  d <- read_sheet(workbook, sheets[[i]])
  out <- file.path(RAW_DATA_DIR, paste0(slugs[[i]], ".csv"))
  if (ncol(d) == 0) {
    writeBin(BOM, out)  # write_excel_csv writes nothing, not even the byte order mark, for a sheet with no cells
  } else {
    write_excel_csv(d, out, na = "", quote = "needed")
  }
  message(sprintf("%s -> %s (%d rows)", sheets[[i]], out, nrow(d)))
}
