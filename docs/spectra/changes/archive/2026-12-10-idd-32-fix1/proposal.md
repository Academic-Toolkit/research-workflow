## Why

The first verify round of #32 found behaviour the specs do not state (hidden entries, how the workbook is chosen) and defects in the import template and the conversion script: a wrong column letter when a table does not start in column A, an empty sheet written without a byte order mark, a marker failure that leaves no report, and two files with one stem sharing one Markdown output.

## What Changes

- The import template states and tests how it chooses the workbook, names an empty header after the sheet's own column, writes a byte order mark for an empty sheet, and writes date cells as their Excel serial number.
- The conversion script includes symbolic links to folders as categories, skips names starting with a dot, lists files placed directly in `references/`, keeps going when marker fails for one category and exits 3, marks inputs whose stem is shared as `CONFLICT`, sets the library path only when `brew --prefix` succeeds and keeps dyld's default fallback, and warns when `references/md/` is not ignored by git.
- Both SKILL.md files state the consequences the reviewers raised.
- Tests for every new Example; the skill-listing test file is renamed so it does not share a module name with the one in research-submission.

## Non-Goals

- The name of the `references-to-md` skill, which waits for the user.
- Archived artifacts are not edited.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `analysis-setup`: the import template's workbook choice, header letters, empty sheets and date cells; the statements of the skill.
- `references-to-md`: category discovery, marker failures, stem conflicts, the library path, the git warning and the statements of the skill.

## Impact

- Affected specs: `analysis-setup`, `references-to-md`
- Affected code:
  - Modified: plugins/research-analysis/skills/analysis-setup/templates/00_import_rawdata.R
  - Modified: plugins/research-analysis/skills/analysis-setup/SKILL.md
  - Modified: plugins/research-analysis/skills/references-to-md/scripts/convert_references.sh
  - Modified: plugins/research-analysis/skills/references-to-md/SKILL.md
  - Modified: plugins/research-analysis/tests/test_import_template.py
  - Modified: plugins/research-analysis/tests/test_convert_references.py
  - Renamed: plugins/research-analysis/tests/test_skills_listed.py to plugins/research-analysis/tests/test_analysis_skills.py
