## MODIFIED Requirements

### Requirement: The import template writes one raw CSV per sheet

`templates/00_import_rawdata.R`, run with `Rscript R/00_import_rawdata.R [workbook]` from the project root, SHALL read every sheet of the workbook with every cell as text and write `data/raw_data/<slug>.csv` per sheet, encoded as UTF-8 with a byte order mark.

- Columns are read from column A of the sheet. Column names stay unchanged, except that an empty header becomes `unnamed_<column letter>`, the header's column on the sheet. Leading columns that hold nothing, header included, are dropped; a cell holding an empty string counts as nothing.
- Every cell is read as text: a text cell keeps its characters, a number becomes its shortest text form, and a date becomes the text of its Excel serial number.
- A sheet with no cells is written as a file holding only the byte order mark.
- With no argument the template SHALL use the only file in `data/rawdata/` whose name ends in `.xlsx` (case not significant) and does not start with `~$` or `.`, and SHALL stop with a non-zero status and a message naming `data/rawdata` when there are none or several. An argument naming a file that does not exist SHALL stop the template with a non-zero status and a message naming that file.
- The slug of a sheet name SHALL be: lowercase; `-` removed; every run of characters outside `a-z0-9` replaced by one `_`; leading and trailing `_` removed; an empty result replaced by `sheet_<position>`, the sheet's 1-based position. Two sheets with the same slug SHALL stop the script with a non-zero status, before any file is written, with a message naming the shared slug.
- Running the template twice SHALL produce byte-identical files.

#### Scenario: A workbook is imported

- **WHEN** the template runs on a workbook in `data/rawdata/`
- **THEN** one CSV per sheet appears in `data/raw_data/` as specified, and a second run changes no byte

##### Example: sheet names, cells and headers

| Workbook content | Result |
| --- | --- |
| sheet `08 Previous Reviews Cross-check` | file `08_previous_reviews_crosscheck.csv` |
| sheet `摘要` as the 2nd sheet | file `sheet_2.csv` |
| cell `007` in a text column | written as `007` |
| header row `Study`, (empty) in columns A and B | header `Study,unnamed_B` |
| any written file | begins with the bytes `EF BB BF` |
| second run | every file byte-identical to the first run |

##### Example: cells that are not text

| Cell | Written as |
| --- | --- |
| the date 2020-01-02 | `43832` |
| a sheet with no cells | a 3-byte file holding `EF BB BF` |
| a table whose header row is `Study` in B1 and empty in C1, column A empty | header `Study,unnamed_C` |
| the same table with an empty string in A1 and nothing else in column A | header `Study,unnamed_C` |
| the numbers 12, 0.1 and 1e20 | `12`, `0.1`, `1E+20` |

##### Example: the workbook cannot be chosen

| `data/rawdata/` holds, or the argument is | Exit status | Message mentions |
| --- | --- | --- |
| no `.xlsx` | non-zero | `data/rawdata` |
| two `.xlsx` files | non-zero | `data/rawdata` |
| one workbook whose sheets `A-B` and `AB` share a slug | non-zero, no CSV written | `ab` |
| argument `data/rawdata/missing.xlsx` | non-zero | `missing.xlsx` |

##### Example: files that are not counted as workbooks

| `data/rawdata/` holds | Workbook used |
| --- | --- |
| `a.xlsx` and `~$a.xlsx` | `a.xlsx` |
| `A.XLSX` | `A.XLSX` |
| `a.xlsx` and `._a.xlsx` | `a.xlsx` |
