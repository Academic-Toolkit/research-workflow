## 1. analysis-setup

- [ ] 1.1 Requirement: The import template writes one raw CSV per sheet. Add rows to the test carrying `spec-example: analysis-setup / cells that are not text` for number cells and for a leading column holding only an empty string; the empty-string row fails on the current template, as intended. Verified by running `plugins/research-analysis/tests/test_import_template.py` and seeing that failure.
- [ ] 1.2 Requirement: The import template writes one raw CSV per sheet. Change `00_import_rawdata.R` to read every sheet from column A, name an empty header by its position, and drop leading columns that hold nothing, header included. Verified by the 1.1 tests and the earlier template tests passing. [after: 1.1]

## 2. references-to-md

- [ ] 2.1 Requirements: Every category folder is converted; Every input file is accounted for in the report; The script warns when the conversions are not ignored. Add the tests carrying `spec-example: references-to-md / files that are not converted`, `spec-example: references-to-md / stems that are and are not shared` and `spec-example: references-to-md / input files that are not ignored`, and check the stderr column in the test carrying `spec-example: references-to-md / entries that are and are not categories`; the new tests fail on the current script, as intended. Verified by running `plugins/research-analysis/tests/test_convert_references.py` and seeing those failures.
- [ ] 2.2 Requirements: Every category folder is converted; Every input file is accounted for in the report; The script warns when the conversions are not ignored. Change `convert_references.sh` to name loose and nested files, follow links to files, compare stems without regard to case among the extensions marker reads, print non-ok rows as `<category>/<file>: <status>`, and warn about every path git does not ignore. Verified by the 2.1 tests and the earlier conversion tests passing. [after: 2.1]
- [ ] 2.3 Requirement: The skill states what stays out of git and what to do first. State in the references-to-md SKILL.md how a CONFLICT is resolved and that subfolders are not converted, make the task table skip the report step only when every row is `ok`, and name `marker-pdf[full]` in the plugin README; extend the test carrying `spec-example: references-to-md / stated rules of the conversion skill`. Verified by that test passing.

## 3. Whole-plugin check

- [ ] 3.1 Run the test suites of both plugins, `check_marketplace.py`, and the scan of changed files for private names and local paths; all pass and the scan finds nothing. Verified by the outputs recorded in the Implementation Complete comment. [after: 1.2, 2.2, 2.3]
