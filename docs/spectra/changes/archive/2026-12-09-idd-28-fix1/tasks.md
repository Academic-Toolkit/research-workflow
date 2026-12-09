## 1. Tests, written first

- [x] 1.1 A dependency on another marketplace needs that marketplace on the allowlist: the tests with markers `spec-example: marketplace-dependencies / allowlist rule` and `spec-example: marketplace-dependencies / string and object forms` assert that each violation begins with `a:` and cover the allowlisted string form; verified by the new row and the prefix assertion holding against the current checker, and by the prefix assertion failing on a message that does not begin with the plugin name
- [x] 1.2 The checker exits non-zero when it reports a violation: the test with marker `spec-example: marketplace-dependencies / exit status` covers the four exit-2 rows; verified by failing against the current checker
- [x] 1.3 The allowlist is a list of marketplace names: a test with marker `spec-example: marketplace-dependencies / allowlist type`; verified by failing against the current checker
- [x] 1.4 The READMEs say what happens when the dependencies are installed first: a test with marker `spec-example: marketplace-dependencies / pre-installed dependencies note`; verified by failing against the current READMEs
- [x] 1.5 The root README explains how to widen the version ranges: a test with marker `spec-example: marketplace-dependencies / version range maintenance note`; verified by failing against the current README
- [x] 1.6 The plugin README runs the checker from the repository root: a test with marker `spec-example: marketplace-dependencies / checker invocation`; verified by failing against the current plugin README
- [x] 1.7 The bundled-marketplace test asserts that the `research-submission` entry lists exactly two dependencies and that each is an object; verified by passing on the repository

## 2. Checker

- [x] 2.1 plugins/research-submission/scripts/check_marketplace.py checks the shape of its input and exits with status 2 on unreadable, non-JSON or malformed input, reports an allowlist that is not a list of strings, and states the failure modes in its docstring as observed; verified by tests 1.1 to 1.3 passing

## 3. Documentation

- [x] 3.1 README.md and plugins/research-submission/README.md carry the pre-installed dependencies paragraph; verified by test 1.4
- [x] 3.2 README.md carries the version range maintenance section; verified by test 1.5
- [x] 3.3 plugins/research-submission/README.md shows the checker run from the repository root; verified by test 1.6

## 4. Verification

- [x] 4.1 The whole suite, `claude plugin validate .` and the checker run on the repository pass together: `python3 -m unittest discover -s plugins/research-submission/tests && python3 plugins/research-submission/scripts/check_marketplace.py`
- [x] 4.2 research-submission loads together with its dependencies: in an isolated configuration directory, a clean install lists the skills of `flow`, `propositions` and research-submission; `--plugin-dir` with the three directories loads research-submission without a dependency error; installing `flow` and `propositions` first and then research-submission reuses them; the results are recorded in the Implementation Complete comment
