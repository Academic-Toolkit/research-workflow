## 1. Census script

- [x] 1.1 Requirements: Non-research items are excluded by a closed list; Research titles are classified into a closed list of forms. Add `plugins/research-submission/tests/test_title_census.py` with tests carrying `spec-example: choose-title / exclusion categories` and `spec-example: choose-title / forms of research titles`; they fail before the script exists. Verified by `python3 -m unittest discover -s plugins/research-submission/tests` failing on them.
- [x] 1.2 [after: 1.1] Requirement: The census reports counts, quartiles, shares and examples; Titles containing given words are listed as precedents. Add `tests/fixtures/crossref_titles_page.json` and tests carrying `spec-example: choose-title / report from the fixture page` and `spec-example: choose-title / like filter`; they fail before the script exists.
- [x] 1.3 [after: 1.1] Requirement: Fetching by ISSN pages through every year and caches the pages. Add tests carrying `spec-example: choose-title / cached pages are read without fetching` and `spec-example: choose-title / malformed ISSN`; they fail before the script exists.
- [x] 1.4 [after: 1.1, 1.2, 1.3] Write `plugins/research-submission/scripts/title_census.py` so that the tests of 1.1–1.3 pass. Verified by the test run.

## 2. Skill and listing

- [x] 2.1 [after: 1.4] Requirement: The skill proposes titles from the census and keeps Akashic optional. Add the test carrying `spec-example: choose-title / stated rules of choose-title`; it fails before the skill exists.
- [x] 2.2 [after: 2.1] Write `plugins/research-submission/skills/choose-title/SKILL.md`, list it and the script in the plugin README, and raise the version to 0.11.0 in `plugin.json` and the marketplace entry. Verified by the 2.1 test, `test_skills_listed.py` and `check_marketplace.py` passing.

## 3. Whole-plugin check

- [x] 3.1 [after: 2.2] Run the full test suite of `plugins/research-submission/tests`, `check_marketplace.py`, and a scan of the new files for names of private projects or people; all pass and the scan finds nothing.
