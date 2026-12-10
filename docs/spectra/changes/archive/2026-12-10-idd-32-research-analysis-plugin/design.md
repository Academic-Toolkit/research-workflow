## Context

The repository ships four plugins as a Claude Code marketplace. Each plugin has `.claude-plugin/plugin.json`, a `README.md` that lists its skills in a table, and `skills/<name>/SKILL.md`; `research-submission` also has Python unittest files under `tests/`. The conventions this change writes down were used once, end to end, in a private review project (one workbook converted to layered CSVs, 63 reference files converted to Markdown). That project is not named in this public repository.

## Goals / Non-Goals

**Goals:**

- One plugin, `research-analysis`, whose unit is one analysis (one R project).
- The import template and the conversion script are copied into a project and run there unchanged.
- Every behaviour the specs state has a test that runs offline, with no network, no real marker and no fixture binaries in git.

**Non-Goals:**

- Scripts for `transformed_data` or `processed_data`.
- LLM-assisted conversion as a default, or the setup of a local LLM server.
- Python or Swift templates.

## Decisions

### Categories are discovered, not listed

The conversion script converts every immediate subdirectory of `references/` other than `md`, in sorted order. A fixed list (the four folders of the first project) would silently skip a fifth folder in the next project. Alternative considered: a configuration file listing categories; rejected because a folder that exists and is not converted is the failure this script exists to prevent.

### The project root is an argument with the current directory as default

`convert_references.sh [project-root]` and `Rscript R/00_import_rawdata.R [workbook]` both resolve paths from the project root. The first private version located the root from the script's own path (`dirname "$0"/..`), which ties the script to one place in the tree; an argument keeps the copy relocatable and makes the tests simple.

### The template reads the only workbook unless told otherwise

With no argument, `00_import_rawdata.R` uses the single `.xlsx` in `data/rawdata/` and stops with a message when there are zero or several. Guessing among several workbooks would write the wrong sheets without a word.

### Sheet names become file names by one fixed rule

Lowercase; `-` removed; every run of other characters outside `a-z0-9` becomes one `_`; leading and trailing `_` removed; an empty result becomes `sheet_<position>`; two sheets with the same result stop the script. The first private version produced `08_previous_reviews_crosscheck` from `08 Previous Reviews Cross-check`, and this rule keeps that.

### Tests use generated inputs and stand-in tools

The template test writes its workbook with writexl at run time and skips, naming what is missing, when Rscript, readxl, readr or writexl is absent. The conversion test puts a stand-in `marker` and `brew` first on `PATH`. The stand-in marker's interpreter is the test runner's own Python, not a system shell: macOS removes `DYLD_*` variables when it starts a protected system binary such as `/bin/sh`, so a shell stand-in could not show whether the library path was passed on.

## Implementation Contract

- **Behaviour**: after `/plugin install research-analysis@research-workflow`, the skills `analysis-setup` and `references-to-md` are listed and trigger on setting up an analysis folder or converting a review's references.
- **Interface**:
  - `Rscript R/00_import_rawdata.R [workbook]` run from the project root writes `data/raw_data/<sheet-slug>.csv` for every sheet; exit status non-zero with a message when the workbook cannot be chosen or two sheets share a slug.
  - `bash scripts/convert_references.sh [project-root]` runs `marker <references/category> --output_dir <references/md/category> --output_format markdown --skip_existing` per category, writes `references/md/_report.tsv` with columns `category`, `file`, `status`, `bytes`, `table_rows`, exits 0 when every input has a non-empty `.md`, 2 when any is missing (listed on stderr), 1 when `marker` or `references/` is missing.
- **Verification**: `python3 -m unittest discover -s plugins/research-analysis/tests` passes; `python3 plugins/research-submission/scripts/check_marketplace.py` passes; every spec Example has a test carrying `spec-example: <capability> / <Example title>`.
- **Scope**: in scope are the new plugin directory, `.claude-plugin/marketplace.json` and the root `README.md`. Out of scope are the other plugins and the marketplace dependency checker.
