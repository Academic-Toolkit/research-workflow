## 1. Tests, written first

- [x] 1.1 A dependency on another marketplace needs that marketplace on the allowlist: tests in plugins/research-submission/tests/test_marketplace_dependencies.py with markers `spec-example: marketplace-dependencies / allowlist rule` and `spec-example: marketplace-dependencies / string and object forms`; verified by the tests failing before the checker exists
- [x] 1.2 A cross-marketplace dependency is declared in the marketplace entry only: a test with marker `spec-example: marketplace-dependencies / declaration site`; verified by failing before the checker exists
- [x] 1.3 A plugin manifest and its marketplace entry agree on the version: a test with marker `spec-example: marketplace-dependencies / version agreement`; verified by failing before the checker exists
- [x] 1.4 The checker exits non-zero when it reports a violation: a test with marker `spec-example: marketplace-dependencies / exit status` that runs the script on temporary roots; verified by failing before the checker exists
- [x] 1.5 The bundled marketplace declares the dependencies of research-submission: a test with marker `spec-example: marketplace-dependencies / bundled marketplace declaration` that reads the real files; verified by failing against the current files before task 3.1 and 3.2
- [x] 1.6 The install section names the dependency marketplace: a test with marker `spec-example: marketplace-dependencies / install section` that reads both READMEs; verified by failing against the current READMEs before task 4.1 and 4.2

## 2. Checker

- [x] 2.1 plugins/research-submission/scripts/check_marketplace.py exposes a function that returns the violations of a marketplace and its plugin manifests and a main function that implements the command line of the spec; verified by tests 1.1 to 1.4 passing

## 3. Manifests

- [x] 3.1 .claude-plugin/marketplace.json lists `propositions-projects` on the allowlist, declares the two dependencies in the `research-submission` entry and sets the entry version to 0.10.0 and the marketplace version to 0.5.0; verified by the bundled-marketplace test and by `claude plugin validate .` passing
- [x] 3.2 plugins/research-submission/.claude-plugin/plugin.json sets only its version to 0.10.0 and declares no dependency; verified by the bundled-marketplace test and the version-agreement check passing on the repository

## 4. Install documentation

- [x] 4.1 The root README.md install section registers `PsychQuantHsu/propositions-projects` before the install lines, names Claude Code v2.1.319 and says what an unregistered marketplace looks like and how to fix it; verified by the install-section test
- [x] 4.2 plugins/research-submission/README.md carries the same registration line and version note; verified by the install-section test and by the existing skills-listed test still passing

## 5. Verification

- [x] 5.1 The whole suite, `claude plugin validate .` and the checker run on the repository pass together: `python3 -m unittest discover -s plugins/research-submission/tests && python3 plugins/research-submission/scripts/check_marketplace.py`
- [x] 5.2 Negative case: on a temporary copy with the allowlist removed, the checker exits 1 while `claude plugin validate` still passes; the result is recorded in the Implementation Complete comment
