## 1. Tests, written first

- [x] 1.1 The READMEs say what happens when the dependencies are installed first: the test with marker `spec-example: marketplace-dependencies / pre-installed dependencies note` compares the sentences of the new Example; verified by failing on copies that name another marketplace, negate a sentence or name `0.1.x`, and by passing on a copy that says a missing dependency is `不會載入`
- [x] 1.2 The root README says that the dependencies have no version range: the test with marker `spec-example: marketplace-dependencies / no version range note` compares the sentences of the new Example and accepts spaces after the heading; verified by failing against the current root README, which has no trial step

## 2. README

- [x] 2.1 [after: 1.2] The release steps of the maintenance note in README.md begin with a trial with the new version of the dependency; verified by test 1.2 passing

## 3. Verification

- [x] 3.1 [after: 1.1, 2.1] The whole suite, `claude plugin validate .` and the checker pass
