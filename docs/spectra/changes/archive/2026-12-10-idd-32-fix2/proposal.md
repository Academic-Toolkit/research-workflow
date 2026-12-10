## Why

The second verify round of #32 found files the conversion script passes over in silence (names starting with a dot directly in `references/`, files in subfolders of a category, links to files), a stem-conflict rule that misses a case-only difference on macOS and flags companion files marker never reads, a CONFLICT remedy that leaves the overwritten Markdown in place, a git warning that checks only the output folder, and a header letter that shifts by one when a leading column holds only empty strings.

## What Changes

- The import template reads every sheet from column A, so a header's position is its sheet column, and drops leading columns that hold nothing, header included; number cells get an Example and a test.
- The conversion script names on stderr every file directly in `references/` or in a subfolder of a category that it does not convert, follows links to files, compares stems without regard to case and only among the extensions marker reads, prints each non-ok row as `<category>/<file>: <status>`, and warns when git ignores neither `references/md/` nor every input file.
- The references-to-md SKILL.md states how a CONFLICT is resolved (rename, delete the output folder, rerun) and that subfolders are not converted; its task table skips the report step only when every row is `ok`. The plugin README names `marker-pdf[full]`.
- Tests for every new Example; the test of `entries that are and are not categories` checks its stderr column.

## Non-Goals

- File names holding a newline or a tab (filed as a follow-up).
- Archived artifacts are not edited.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `analysis-setup`: how the import template places columns and which leading columns it drops.
- `references-to-md`: which files are named as not converted, the stem-conflict rule, the stderr form, the git warning and the statements of the skill.

## Impact

- Affected specs: `analysis-setup`, `references-to-md`
- Affected code:
  - Modified: plugins/research-analysis/skills/analysis-setup/templates/00_import_rawdata.R
  - Modified: plugins/research-analysis/skills/references-to-md/scripts/convert_references.sh
  - Modified: plugins/research-analysis/skills/references-to-md/SKILL.md
  - Modified: plugins/research-analysis/README.md
  - Modified: plugins/research-analysis/tests/test_import_template.py
  - Modified: plugins/research-analysis/tests/test_convert_references.py
  - Modified: plugins/research-analysis/tests/test_analysis_skills.py
