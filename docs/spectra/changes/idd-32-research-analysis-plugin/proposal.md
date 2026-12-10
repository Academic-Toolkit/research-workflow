## Why

An analysis project (one R project) needs the same decisions every time: where the R project root goes, which data layer may change what, how scripts are named, what goes into git, and how to check the result. Converting the literature of a review to text with marker also hits the same environment problems every time. These rules exist only in one user's private notes and one private project, so anyone installing this marketplace cannot see them. Issue #32 asks for them as a plugin, one analysis as the unit.

## What Changes

- New plugin `plugins/research-analysis` (version 0.1.0) with `.claude-plugin/plugin.json` and `README.md`, registered in `.claude-plugin/marketplace.json` and in the plugin table and install commands of the root `README.md`.
- New skill `analysis-setup`: R project root choice, the five data layers (`rawdata`, `raw_data`, `staged_data`, `transformed_data`, `processed_data`) and what each may change, script numbering and header, paths from the project root, git and privacy, a verification checklist. Ships `templates/00_import_rawdata.R`, which reads every sheet of a workbook as text and writes one UTF-8 CSV with a byte order mark per sheet. Templates are R by default; Swift is the other preferred language; Python only when a project has a specific need.
- New skill `references-to-md`: converts every PDF and DOCX under `references/<category>/` to Markdown with marker into `references/md/<category>/`, writes a per-file report, and lists the known environment problems. Ships `scripts/convert_references.sh`.
- Tests under `plugins/research-analysis/tests/` that run offline: skill listing, the R template on a generated workbook, and the conversion script with a stand-in `marker`.

## Non-Goals

- No `transformed_data` or `processed_data` scripts: what they compute depends on each analysis.
- No LLM-assisted conversion by default, and no setup of a local LLM server.
- No download of files that a cloud-synced folder keeps online only; the skill says to download them first.
- No Python or Swift templates in this change.
- No change to the existing plugins or to the marketplace dependency checker.

## Capabilities

### New Capabilities

- `analysis-setup`: the folder layout, data layers, script conventions and verification checklist of one analysis, and the behaviour of the import template.
- `references-to-md`: converting a review's literature to Markdown with marker, the per-file report, and the exit status when a file is not converted.

### Modified Capabilities

(none)

## Impact

- Affected specs: new `analysis-setup`, new `references-to-md`
- Affected code:
  - New: plugins/research-analysis/.claude-plugin/plugin.json
  - New: plugins/research-analysis/README.md
  - New: plugins/research-analysis/skills/analysis-setup/SKILL.md
  - New: plugins/research-analysis/skills/analysis-setup/templates/00_import_rawdata.R
  - New: plugins/research-analysis/skills/references-to-md/SKILL.md
  - New: plugins/research-analysis/skills/references-to-md/scripts/convert_references.sh
  - New: plugins/research-analysis/tests/test_skills_listed.py
  - New: plugins/research-analysis/tests/test_import_template.py
  - New: plugins/research-analysis/tests/test_convert_references.py
  - Modified: .claude-plugin/marketplace.json
  - Modified: README.md
- Dependencies: R with readxl and readr for the template (the template test also uses writexl and is skipped with a reason when any is missing); marker-pdf for the conversion; Homebrew glib and pango for DOCX on macOS.
