# references-to-md Specification

## Purpose

Defines the references-to-md skill and its conversion script: how the PDF and DOCX files of a review are converted to Markdown with marker, one folder per category, and how every input file is accounted for in a report. It exists so that data extraction can start from text whose completeness is checked rather than assumed.

## Requirements

### Requirement: Every category folder is converted

`scripts/convert_references.sh [project-root]` SHALL, with the project root defaulting to the current directory, run `marker references/<category> --output_dir references/md/<category> --output_format markdown --skip_existing` once for every category, in sorted order, creating `references/md/<category>/` first. A category is an immediate entry of `references/` that is a directory or a symbolic link to a directory, other than `md` and other than a name starting with `.`. The script SHALL stop with status 1 and a message, before converting anything, when `marker` is not on `PATH` or `references/` does not exist. The script SHALL name on stderr as not converted every file, or link to a file, placed directly in `references/` or inside a subfolder of a category, other than a name starting with `.`; marker reads only the top level of a category. When marker exits non-zero for a category, the script SHALL go on with the other categories, write the report, name the failed categories on stderr and exit 3.

#### Scenario: Category folders are found

- **WHEN** the script runs on a project whose `references/` has category folders and an `md` folder
- **THEN** marker runs once per category folder, never on `md`

##### Example: marker calls for three folders

| `references/` holds | marker is called for |
| --- | --- |
| `reviews/`, `rct/`, `md/` | `references/rct`, then `references/reviews` |

##### Example: entries that are and are not categories

| `references/` holds | marker is called for | stderr names |
| --- | --- | --- |
| `rct/`, `.cache/`, a link `linked` to a folder | `references/linked`, then `references/rct` | (nothing) |
| `rct/` and a file `loose.pdf` | `references/rct` | `loose.pdf` |

##### Example: files that are not converted

| `references/` holds | stderr names |
| --- | --- |
| `rct/a.pdf`, `.DS_Store` and `loose.pdf` | `loose.pdf`, and not `.DS_Store` |
| `rct/a.pdf` and `rct/2020/Nested.pdf` | `rct/2020/Nested.pdf` |
| `rct/a.pdf` and a link `Linked.pdf` to a PDF | `Linked.pdf` |

##### Example: missing tool or folder

| Situation | Exit status | Message mentions |
| --- | --- | --- |
| no `marker` on `PATH` | 1 | `marker` |
| no `references/` folder | 1 | `references` |

##### Example: marker fails for one category

| Situation | Result |
| --- | --- |
| marker exits 1 for `aa/` and succeeds for `bb/` | marker is called for both; the report has rows for both; stderr names `aa`; exit status 3 |

---
### Requirement: Every input file is accounted for in the report

After conversion the script SHALL write `references/md/_report.tsv` with the header `category`, `file`, `status`, `bytes`, `table_rows` and one row per `.pdf` or `.docx` file, or link to such a file (extension matched without regard to case, name not starting with `.`), directly inside a category. `status` SHALL be `CONFLICT` when another file in the same category whose extension marker reads (`pdf`, `docx`, `pptx`, `xlsx`, `epub`, `html`, `htm`, `png`, `jpg`, `jpeg`, `gif`, `webp`, `tif`, `tiff`, `bmp`, case not significant), other than a name starting with `.`, has the same name without its extension compared without regard to case, because marker writes both to one output folder and a macOS volume does not tell the cases apart; otherwise `ok` when `references/md/<category>/<stem>/<stem>.md` exists and is not empty, with `bytes` its size and `table_rows` its count of lines starting with the pipe character; otherwise `MISSING`. `CONFLICT` and `MISSING` rows have `bytes` and `table_rows` 0. Unless a marker run failed, the script SHALL exit 0 when every row is `ok`, and otherwise exit 2 and list every row that is not `ok` on stderr as `<category>/<file>: <status>`.

#### Scenario: One file is not converted

- **WHEN** marker writes Markdown for some inputs and not for others
- **THEN** the report lists every input, and the script exits 2 naming the missing ones

##### Example: two inputs, one converted

| Input | Markdown written by marker | Report row |
| --- | --- | --- |
| `rct/Trial 2020.pdf` | 3 lines, 2 of them table lines | `rct`, `Trial 2020.pdf`, `ok`, its size, `2` |
| `rct/Supplement.DOCX` | none | `rct`, `Supplement.DOCX`, `MISSING`, `0`, `0` |
| exit status | | 2, stderr lists `rct/Supplement.DOCX: MISSING` |

##### Example: two inputs with one stem

| Input | Report row |
| --- | --- |
| `rct/Smith 2020.pdf` with `rct/Smith 2020.docx` beside it | both rows `CONFLICT`, `0`, `0`; exit status 2 |
| `rct/Jones 2021.pdf` with `rct/Jones 2021.png` beside it | `CONFLICT` |

##### Example: stems that are and are not shared

| Input | Report row |
| --- | --- |
| `rct/jones.pdf` with `rct/Jones.docx` beside it | both rows `CONFLICT` |
| `rct/Smith 2020.pdf`, converted, with `rct/Smith 2020.bib` beside it | `ok`, and no row for the `.bib` |
| `rct/Notes.pdf`, converted, with a file `rct/Notes` that has no extension | `ok` |
| a link `rct/Linked.pdf` to a PDF, converted | `ok` |

---
### Requirement: DOCX conversion gets Homebrew's libraries

When `brew --prefix` succeeds and prints a non-empty prefix, the script SHALL put `<prefix>/lib` first in `DYLD_FALLBACK_LIBRARY_PATH` before running marker, followed by the value already set or, when none is set, by `/usr/local/lib:/usr/lib`, dyld's default fallback that setting the variable would otherwise replace. When `brew` is missing or `brew --prefix` fails, the variable SHALL be left as it was.

#### Scenario: Homebrew is present

- **WHEN** `brew --prefix` prints a prefix and marker runs
- **THEN** marker sees `DYLD_FALLBACK_LIBRARY_PATH` beginning with `<prefix>/lib`

##### Example: library path passed to marker

| `brew --prefix` | `DYLD_FALLBACK_LIBRARY_PATH` before | seen by marker |
| --- | --- | --- |
| prints `/opt/fakebrew` | (unset) | `/opt/fakebrew/lib:/usr/local/lib:/usr/lib` |
| prints `/opt/fakebrew` | `/usr/local/lib` | `/opt/fakebrew/lib:/usr/local/lib` |
| exits 1 | (unset) | (unset) |

---
### Requirement: The skill states what stays out of git and what to do first

The `references-to-md` SKILL.md SHALL state that the converted Markdown and images stay out of the remote like the PDFs, that files a cloud-synced folder keeps online only are downloaded before conversion, that conversion uses marker's own models unless the user asks for LLM assistance and how a local model is used then, that rows with `table_rows` 0 are compared with the source before data are extracted from them, that DOCX needs `marker-pdf[full]`, that a replaced source file keeps its old Markdown until its output folder is deleted, that on macOS a library path set in the calling shell does not reach the script, that a `CONFLICT` is resolved by renaming the file, deleting `references/md/<category>/<stem>/` and running again, and that files in a subfolder of a category are not converted.

#### Scenario: The skill is read

- **WHEN** the SKILL.md of `references-to-md` is read
- **THEN** each of the statements is present

##### Example: stated rules of the conversion skill

| Looked for in SKILL.md | Expected |
| --- | --- |
| `.gitignore` | present |
| `僅線上` (online only) | present |
| `--use_llm` and `OllamaService` | present |
| `table_rows` | present |
| `marker-pdf[full]` | present |
| `刪掉` with `--skip_existing` in the same paragraph | present |
| `SIP` | present |
| `CONFLICT` with `references/md/<類別>/<主檔名>/` in the same paragraph | present |
| `子資料夾` | present |

---
### Requirement: The script warns when the conversions are not ignored

When the project root is inside a git work tree and git does not ignore `references/md/` or one of the input files, the script SHALL print a warning on stderr before converting that names each such path, and SHALL NOT change its exit status for this reason.

#### Scenario: The output is not ignored

- **WHEN** the script runs in a git work tree without a `.gitignore` entry for `references/`
- **THEN** stderr warns about `references/md` and the exit status is the one the other rules give

##### Example: git warning

| Project | stderr | Exit status |
| --- | --- | --- |
| git work tree, no `.gitignore` | contains `references/md` and `.gitignore` | 0 when every input converts |
| git work tree, `.gitignore` lists `references/` | no such warning | 0 when every input converts |

##### Example: input files that are not ignored

| `.gitignore` lists | stderr warning names |
| --- | --- |
| `references/md/` only | `references/rct/Trial 2020.pdf`, and not `references/md` |
