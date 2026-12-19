## 1. Tests, written first

- [x] 1.1 The bundled marketplace declares the dependencies of research-submission: the test with marker `spec-example: marketplace-dependencies / bundled marketplace declaration` requires both dependencies to name `propositions-projects` and neither to have a `version`; verified by failing against the current `marketplace.json`
- [x] 1.2 The READMEs say what happens when the dependencies are installed first: the test with marker `spec-example: marketplace-dependencies / pre-installed dependencies note` requires `沒有限制依賴的版本` in the paragraph and no `^0.`; verified by failing against both current READMEs
- [x] 1.3 The root README says that the dependencies have no version range: the test with marker `spec-example: marketplace-dependencies / no version range note` replaces the test of the widening note; verified by failing against the current root README

## 2. Marketplace and READMEs

- [x] 2.1 [after: 1.1] The `research-submission` entry of .claude-plugin/marketplace.json declares both dependencies without a `version`, and the entry and plugins/research-submission/.claude-plugin/plugin.json are both 0.10.1; verified by test 1.1 and the checker passing
- [x] 2.2 [after: 1.2, 1.3] README.md and plugins/research-submission/README.md describe the dependencies without a range, and README.md has the new maintenance note; verified by tests 1.2 and 1.3 passing

## 3. Verification

- [ ] 3.1 [after: 2.1, 2.2] The whole suite, `claude plugin validate .` and the checker run on the repository pass together
- [ ] 3.2 [after: 2.1] An install from this branch in an isolated configuration directory enables `flow`, `propositions` and research-submission, and an update of `flow` to a new minor version goes through with research-submission still enabled; verified by the recorded output in the Implementation Complete comment of issue 49
