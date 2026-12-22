## 1. Tests, written first

- [x] 1.1 The READMEs say what happens when the dependencies are installed first: the test with marker `spec-example: marketplace-dependencies / pre-installed dependencies note` requires `直接沿用`, `目前的版本` and `沒有限制依賴的版本`, no range in any form, and no `不會載入` in the file; verified by failing against the plugin README and by failing on copies that give `>=0.24.3`, `~0.24.3` or `不會載入`
- [x] 1.2 The root README says that the dependencies have no version range: the test with marker `spec-example: marketplace-dependencies / no version range note` covers every row of the new Example; verified by failing against the current root README and by failing on a copy with the roles of the two files swapped

## 2. READMEs

- [x] 2.1 [after: 1.1, 1.2] README.md and plugins/research-submission/README.md say which version a new install brings; the maintenance note of README.md has the release steps and the request to update; verified by tests 1.1 and 1.2 passing; README.md names 0.10.0 or later for users who update, checked by reading

## 3. Verification

- [x] 3.1 [after: 2.1] The bundled marketplace declares the dependencies of research-submission and research-submission loads together with its dependencies: the whole suite, `claude plugin validate .` and the checker pass, and the recorded installs of issue 49 show the current versions and the skills of the three plugins
