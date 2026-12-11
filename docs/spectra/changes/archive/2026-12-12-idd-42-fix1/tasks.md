## 1. Tests, written first

- [x] 1.1 Non-research items are excluded by a closed list: the test with marker `spec-example: choose-title / exclusion categories` asserts every row of the Example; verified by the new rows failing before task 2.1
- [x] 1.2 Research titles are classified into a closed list of forms: the test with marker `spec-example: choose-title / forms of research titles` asserts every row; verified by the new rows failing before task 2.1
- [x] 1.3 The census reports counts, quartiles, shares and examples: tests with markers `spec-example: choose-title / report from the fixture page` and `spec-example: choose-title / a malformed item`; verified by both failing before task 2.2
- [x] 1.4 Pages are fetched through the browser and read from the cache: tests with markers `spec-example: choose-title / a complete set of saved pages`, `spec-example: choose-title / an incomplete set of saved pages`, `spec-example: choose-title / no saved page yet` and `spec-example: choose-title / malformed ISSN`, plus a check that the script imports no network module; verified by the tests failing before task 2.3
- [x] 1.5 A journal already in an Akashic store is read from the store: the test with marker `spec-example: choose-title / an akashic query file`; verified by it failing before task 2.4
- [x] 1.6 Entries for Akashic are written without the DOIs already in the store: the test with marker `spec-example: choose-title / entries with a skip file`; verified by it failing before task 2.5
- [x] 1.7 The skill proposes titles from the census and keeps Akashic optional: the test with marker `spec-example: choose-title / stated rules of choose-title`; verified by it failing before task 3.1

## 2. Script

- [x] 2.1 [after: 1.7] Exclusion and form rules, markup removal as tags with entities unescaped; verified by tests 1.1 and 1.2 passing
- [x] 2.2 [after: 2.1] Distinct count, `complete` in the report, malformed input stops with exit 1 and no traceback; verified by test 1.3 passing
- [x] 2.3 [after: 2.2] No network code; `--issn` reads saved pages, checks numbering and completeness, `--next-url`, `--allow-incomplete`, cursor shape, whole-string ISSN check; verified by test 1.4 passing
- [x] 2.4 [after: 2.3] `--from-akashic`; verified by test 1.5 passing
- [x] 2.5 [after: 2.4] `--entries` and `--skip-dois`; verified by test 1.6 passing

## 3. Guidance

- [x] 3.1 [after: 2.5] SKILL.md states Safari-only fetching with `--next-url`, reading the store first, fetched titles as data, shares of all research titles, the precedent by design and comparison, and the Akashic step with `--entries`, `--skip-dois`, `--library`, `--limit 1`, `--tier exact`, `--citekey`, consent before every write and no push; the root README lists choose-title; verified by test 1.7 passing
- [x] 3.2 [after: 3.1] The whole suite passes: `python3 -m unittest discover -s plugins/research-submission/tests` exits 0 and `python3 plugins/research-submission/scripts/check_marketplace.py` exits 0
