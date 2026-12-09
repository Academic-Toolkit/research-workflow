## 1. Tests, written first

- [x] 1.1 The checker exits non-zero when it reports a violation: the test with marker `spec-example: marketplace-dependencies / exit status` covers the rows for a list `name`, a deeply nested `marketplace.json` and a missing `plugin.json`; verified by the first two rows failing against the current checker
- [x] 1.2 The install section names the dependency marketplace: the test with marker `spec-example: marketplace-dependencies / install section` checks that each sentence of the READMEs that names v2.1.319 mentions updating; verified by failing against the current plugin README

## 2. Checker and README

- [x] 2.1 plugins/research-submission/scripts/check_marketplace.py checks the shape of `marketplace.json`, including entry names, before it reads any `plugin.json`, and exits with status 2 on a parser recursion error; verified by test 1.1 passing
- [x] 2.2 plugins/research-submission/README.md ties v2.1.319 to installing the dependencies on update; verified by test 1.2 passing

## 3. Verification

- [x] 3.1 The whole suite, `claude plugin validate .` and the checker run on the repository pass together: `python3 -m unittest discover -s plugins/research-submission/tests && python3 plugins/research-submission/scripts/check_marketplace.py`
- [x] 3.2 research-submission loads together with its dependencies: the rewritten text claims only what the hand checks of fix round 1 showed (clean install lists the three plugins' skills; `--plugin-dir` loads the three plugins in one session; the alone control loads too); verified against that record in the Implementation Complete comment of issue 28
