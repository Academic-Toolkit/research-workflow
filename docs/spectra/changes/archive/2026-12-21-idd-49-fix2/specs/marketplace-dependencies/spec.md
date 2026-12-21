## MODIFIED Requirements

### Requirement: The READMEs say what happens when the dependencies are installed first

The root `README.md` and `plugins/research-submission/README.md` SHALL each contain a paragraph that begins with `**已經自己裝了 flow 或 propositions**`. The paragraph SHALL say that a dependency the user installed and enabled at the same scope is used as installed, that a dependency that is not installed yet is installed at the current version of `propositions-projects`, and that research-submission does not limit the version of a dependency. It SHALL NOT give a version range for either dependency, in any form: a range is one of `^`, `~`, `<`, `>`, `<=`, `>=` and `=` followed by a number, or a number that ends in `.x`. Neither README SHALL say that research-submission is not loaded with a version of a dependency outside a range (`超出範圍`).

#### Scenario: A user who already has the dependencies

- **WHEN** a user who installed `flow` and `propositions` from `propositions-projects` reads either README
- **THEN** the README tells them the installed copies are used and can be updated without regard to research-submission

#### Scenario: A user who has neither dependency

- **WHEN** a user without `flow` and `propositions` reads either README
- **THEN** the README tells them which version of the two the install brings

##### Example: pre-installed dependencies note

| Item | In both READMEs |
| --- | --- |
| a paragraph that begins with the label | yes |
| in the paragraph: 在同一個 scope 的依賴，安裝 `research-submission` 時直接沿用，不會另外再裝一份 | yes |
| in the paragraph: 還沒裝的依賴，裝的是 `propositions-projects` 目前的版本。 | yes |
| in the paragraph: `research-submission` 沒有限制依賴的版本，這兩個 plugin 可以照常更新。 | yes |
| in the paragraph: a version range | no |
| anywhere in the file: 超出範圍 | no |

### Requirement: The root README says that the dependencies have no version range

The root `README.md` SHALL contain the heading `### 維護：依賴的版本` followed by text that says no version range is set and that this is deliberate, that a dependency that is not installed yet comes at the current version of `propositions-projects` while an installed one is used as it is, that a range in the entry of `marketplace.json` has no effect, and that a range in `plugin.json` also limits the copies a user installed on their own. The text SHALL name issue 49 and the Claude Code version the behaviour was observed with. For a dependency that becomes incompatible, it SHALL tell the maintainer to try the fixed research-submission together with the new version of the dependency, to raise the version of research-submission in both files, to run the checker and the tests, and to ask users to update the two dependencies as well. It SHALL NOT tell the maintainer to widen a range. The root `README.md` SHALL NOT contain the heading `### 維護：依賴的版本範圍`.

#### Scenario: A dependency moves to a new minor version

- **WHEN** `propositions` is released as 0.25.0 and the maintainer reads the root README
- **THEN** the README tells them that research-submission needs no change unless the new version is incompatible

##### Example: no version range note

| Item | Present in `README.md` |
| --- | --- |
| heading `### 維護：依賴的版本`, with or without spaces at its end | yes |
| after it: `research-submission` 沒有設 `flow` 與 `propositions` 的版本範圍：還沒裝的，裝的是 `propositions-projects` 目前的版本；已經裝好的，沿用原本的版本。這是刻意的 | yes |
| after it: `#49` and `2.1.353` | yes |
| a line that begins with: - 範圍寫在 `.claude-plugin/marketplace.json` 的條目裡沒有作用 | yes |
| a line that begins with: - 範圍寫在 `plugin.json` 才有作用，但也會限制使用者自己裝的 `flow` 與 `propositions` | yes |
| a line that begins with: 1. 用出問題的那一版依賴，在隔離的設定目錄 | yes |
| a line that begins with: 2. 同時升 `.claude-plugin/marketplace.json` 條目與 `plugins/research-submission/.claude-plugin/plugin.json` 的版本 | yes |
| a line that begins with: 3. 跑 `python3 plugins/research-submission/scripts/check_marketplace.py` 與 `python3 -m unittest discover -s plugins/research-submission/tests` | yes |
| a line that begins with: 4. 在發版說明請使用者一起更新 `flow` 與 `propositions`：更新 `research-submission` 不會連帶更新已經裝好的依賴 | yes |
| after it: 放寬 | no |
| heading `### 維護：依賴的版本範圍`, with or without spaces at its end | no |
