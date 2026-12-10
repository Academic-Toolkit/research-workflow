# analysis-setup Specification

## Purpose

Defines the research-analysis plugin and its analysis-setup skill: how one analysis (one R project) lays out its folders and data layers, names its scripts and checks its results, and how the import template turns a workbook into raw CSV files. It exists so that every analysis starts from the same rules instead of rediscovering them.

## Requirements

### Requirement: The plugin is registered in the marketplace

The marketplace file SHALL list a plugin named `research-analysis` whose `source` is `./plugins/research-analysis` and whose `version` equals the `version` in `plugins/research-analysis/.claude-plugin/plugin.json`. The root `README.md` SHALL list `research-analysis` in its plugin table and give its install command.

#### Scenario: The marketplace entry matches the plugin manifest

- **WHEN** the marketplace file and the plugin manifest are read
- **THEN** the entry for `research-analysis` exists, points to `./plugins/research-analysis`, and has the manifest's version

##### Example: registration of research-analysis

| Checked value | Expected |
| --- | --- |
| marketplace entry `name` | `research-analysis` |
| marketplace entry `source` | `./plugins/research-analysis` |
| marketplace entry `version` | equal to `plugin.json` `version` |
| root README | contains `` [`research-analysis`] `` and `/plugin install research-analysis@research-workflow` |

---
### Requirement: Every skill is named after its directory and listed

Each directory under `plugins/research-analysis/skills/` SHALL hold a `SKILL.md` whose frontmatter `name` equals the directory name and whose `description` is not empty, and the plugin `README.md` SHALL contain a table row whose first cell is the skill name in backticks. The plugin SHALL contain the skills `analysis-setup` and `references-to-md`.

#### Scenario: A skill directory is checked

- **WHEN** the skill directories are read
- **THEN** each has a matching name, a description, and a README row

##### Example: the two skills of the plugin

| Skill directory | Frontmatter `name` | README table row whose first cell is |
| --- | --- | --- |
| `analysis-setup` | `analysis-setup` | `analysis-setup` in backticks |
| `references-to-md` | `references-to-md` | `references-to-md` in backticks |

---
### Requirement: The skill states the data layers as a closed list

The `analysis-setup` SKILL.md SHALL state the data layers as a table whose first cells are `data/<layer>/` in backticks, exactly five rows, in this order: `rawdata`, `raw_data`, `staged_data`, `transformed_data`, `processed_data`, each with what that layer is allowed to change, and SHALL say the list is closed. It SHALL state the verification checks: row counts against the source, a rerun leaving `git diff` empty, the byte order mark of every CSV, and Unicode NFC normalisation before matching file names. It SHALL state that templates are R by default, that Swift is the other preferred language, and that Python is used only when a project has a specific need.

#### Scenario: The rules of the skill are read

- **WHEN** the SKILL.md of `analysis-setup` is read
- **THEN** the five layer rows appear in order and the checks and the language rule are stated

##### Example: layer rows and stated rules

| Looked for in SKILL.md | Expected |
| --- | --- |
| table rows whose first cell is `data/<layer>/` in backticks | the five layers in the order above, and no other such row |
| the words `封閉列舉` | present |
| `git diff`, `BOM`, `NFC` | each present |
| `R`, `Swift`, `Python` in the language rule | each present |

---
### Requirement: The import template writes one raw CSV per sheet

`templates/00_import_rawdata.R`, run with `Rscript R/00_import_rawdata.R [workbook]` from the project root, SHALL read every sheet of the workbook with every cell as text and write `data/raw_data/<slug>.csv` per sheet, encoded as UTF-8 with a byte order mark, with column names unchanged except that an empty header becomes `unnamed_<column letter>`. With no argument it SHALL use the only `.xlsx` file in `data/rawdata/` and SHALL stop with a non-zero status and a message when there are none or several. The slug of a sheet name SHALL be: lowercase; `-` removed; every run of characters outside `a-z0-9` replaced by one `_`; leading and trailing `_` removed; an empty result replaced by `sheet_<position>`, the sheet's 1-based position. Two sheets with the same slug SHALL stop the script with a non-zero status before any file is written. Running the template twice SHALL produce byte-identical files.

#### Scenario: A workbook is imported

- **WHEN** the template runs on a workbook in `data/rawdata/`
- **THEN** one CSV per sheet appears in `data/raw_data/` as specified, and a second run changes no byte

##### Example: sheet names, cells and headers

| Workbook content | Result |
| --- | --- |
| sheet `08 Previous Reviews Cross-check` | file `08_previous_reviews_crosscheck.csv` |
| sheet `摘要` as the 2nd sheet | file `sheet_2.csv` |
| cell `007` in a text column | written as `007` |
| header row `Study`, (empty) in column B | header `Study,unnamed_B` |
| any written file | begins with the bytes `EF BB BF` |
| second run | every file byte-identical to the first run |

##### Example: the workbook cannot be chosen

| `data/rawdata/` holds | Exit status | Message mentions |
| --- | --- | --- |
| no `.xlsx` | non-zero | `data/rawdata` |
| two `.xlsx` files | non-zero | `data/rawdata` |
| one workbook whose sheets `A-B` and `AB` share a slug | non-zero, no CSV written | `ab` |
