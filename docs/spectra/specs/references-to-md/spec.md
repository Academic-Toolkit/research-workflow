# references-to-md Specification

## Purpose

Defines the references-to-md skill and its conversion script: how the PDF and DOCX files of a review are converted to Markdown with marker, one folder per category, and how every input file is accounted for in a report. It exists so that data extraction can start from text whose completeness is checked rather than assumed.

## Requirements

### Requirement: Every category folder is converted

`scripts/convert_references.sh [project-root]` SHALL, with the project root defaulting to the current directory, run `marker references/<category> --output_dir references/md/<category> --output_format markdown --skip_existing` once for every immediate subdirectory of `references/` other than `md`, in sorted order, creating `references/md/<category>/` first. It SHALL stop with status 1 and a message, before converting anything, when `marker` is not on `PATH` or `references/` does not exist.

#### Scenario: Category folders are found

- **WHEN** the script runs on a project whose `references/` has category folders and an `md` folder
- **THEN** marker runs once per category folder, never on `md`

##### Example: marker calls for three folders

| `references/` holds | marker is called for |
| --- | --- |
| `reviews/`, `rct/`, `md/` | `references/rct`, then `references/reviews` |

##### Example: missing tool or folder

| Situation | Exit status | Message mentions |
| --- | --- | --- |
| no `marker` on `PATH` | 1 | `marker` |
| no `references/` folder | 1 | `references` |

---
### Requirement: Every input file is accounted for in the report

After conversion the script SHALL write `references/md/_report.tsv` with the header `category`, `file`, `status`, `bytes`, `table_rows` and one row per `.pdf` or `.docx` file (extension matched without regard to case) directly inside a category folder. `status` SHALL be `ok` when `references/md/<category>/<stem>/<stem>.md` exists and is not empty, with `bytes` its size and `table_rows` its count of lines starting with `|`; otherwise `status` SHALL be `MISSING` with `bytes` and `table_rows` 0. The script SHALL exit 0 when no row is `MISSING`, and otherwise exit 2 and list every missing file on stderr as `<category>/<file>`.

#### Scenario: One file is not converted

- **WHEN** marker writes Markdown for some inputs and not for others
- **THEN** the report lists every input, and the script exits 2 naming the missing ones

##### Example: two inputs, one converted

| Input | Markdown written by marker | Report row |
| --- | --- | --- |
| `rct/Trial 2020.pdf` | 3 lines, 2 of them table lines | `rct`, `Trial 2020.pdf`, `ok`, its size, `2` |
| `rct/Supplement.DOCX` | none | `rct`, `Supplement.DOCX`, `MISSING`, `0`, `0` |
| exit status | | 2, stderr lists `rct/Supplement.DOCX` |

---
### Requirement: DOCX conversion gets Homebrew's libraries

When `brew` is on `PATH`, the script SHALL prepend `$(brew --prefix)/lib` to `DYLD_FALLBACK_LIBRARY_PATH` before running marker, keeping any value already set after it, because WeasyPrint, which marker uses for DOCX, does not otherwise find glib on macOS.

#### Scenario: Homebrew is present

- **WHEN** `brew --prefix` prints a prefix and marker runs
- **THEN** marker sees `DYLD_FALLBACK_LIBRARY_PATH` beginning with `<prefix>/lib`

##### Example: library path passed to marker

| `brew --prefix` | `DYLD_FALLBACK_LIBRARY_PATH` before | seen by marker |
| --- | --- | --- |
| `/opt/fakebrew` | (unset) | `/opt/fakebrew/lib` |
| `/opt/fakebrew` | `/usr/local/lib` | `/opt/fakebrew/lib:/usr/local/lib` |

---
### Requirement: The skill states what stays out of git and what to do first

The `references-to-md` SKILL.md SHALL state that the converted Markdown and images stay out of the remote like the PDFs, that files a cloud-synced folder keeps online only are downloaded before conversion, that conversion uses marker's own models unless the user asks for LLM assistance, and that rows with `table_rows` 0 are compared with the source before data are extracted from them.

#### Scenario: The skill is read

- **WHEN** the SKILL.md of `references-to-md` is read
- **THEN** each of the four statements is present

##### Example: stated rules of the conversion skill

| Looked for in SKILL.md | Expected |
| --- | --- |
| `.gitignore` | present |
| `僅線上` (online only) | present |
| `--use_llm` | present |
| `table_rows` | present |
