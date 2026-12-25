## MODIFIED Requirements

### Requirement: The bundled marketplace declares the dependencies of research-submission

The bundled `marketplace.json` SHALL list `propositions-projects` in `allowCrossMarketplaceDependenciesOn` and SHALL declare, in the `research-submission` entry, a dependency on `flow` and on `propositions`, each naming the marketplace `propositions-projects` and none giving a `version`, so that a dependency that is not installed yet is installed at the version `propositions-projects` currently offers. The `plugin.json` of `research-submission` SHALL declare no dependency. The checker run on the repository SHALL report no violation.

#### Scenario: The repository is checked as a whole

- **WHEN** the checker is run on this repository
- **THEN** it exits with status 0, and the entry of `research-submission` lists exactly the two dependencies above

##### Example: bundled marketplace declaration

| Item | Value |
| --- | --- |
| `allowCrossMarketplaceDependenciesOn` | contains `propositions-projects` |
| `research-submission` entry `dependencies` | `flow` and `propositions`, both with marketplace `propositions-projects`, neither with a `version` |
| `plugins/research-submission/.claude-plugin/plugin.json` `dependencies` | absent |
| checker run on the repository | exit status 0 |

### Requirement: The READMEs say what happens when the dependencies are installed first

The root `README.md` and `plugins/research-submission/README.md` SHALL each contain a paragraph that begins with `**已經自己裝了 flow 或 propositions**`. The paragraph SHALL say that a dependency the user installed and enabled at the same scope is used as installed (`直接沿用`), that a dependency that is not installed yet is installed at the current version of `propositions-projects` (`目前的版本`), and that research-submission does not limit the version of a dependency (`沒有限制依賴的版本`). It SHALL NOT give a version range for either dependency, in any form: a range is one of `^`, `~`, `<`, `>`, `<=`, `>=` and `=` followed by a number. Neither README SHALL say that research-submission is not loaded with some version of a dependency (`不會載入`).

#### Scenario: A user who already has the dependencies

- **WHEN** a user who installed `flow` and `propositions` from `propositions-projects` reads either README
- **THEN** the README tells them the installed copies are used and can be updated without regard to research-submission

#### Scenario: A user who has neither dependency

- **WHEN** a user without `flow` and `propositions` reads either README
- **THEN** the README tells them which version of the two the install brings

##### Example: pre-installed dependencies note

| File | Starts the paragraph with the label | Says `直接沿用`, `目前的版本` and `沒有限制依賴的版本` | Gives a range | Says `不會載入` anywhere |
| --- | --- | --- | --- | --- |
| `README.md` | yes | yes | no | no |
| `plugins/research-submission/README.md` | yes | yes | no | no |

### Requirement: research-submission loads together with its dependencies

After a clean install of research-submission with `propositions-projects` registered, the skills of `flow` and `propositions` SHALL be available in the same session as the skills of research-submission. Loading the three plugin directories with `--plugin-dir` SHALL load the three plugins in one session. That second check does not exercise the dependency relation: `--plugin-dir` reads dependencies from `plugin.json`, and research-submission declares them in its marketplace entry only.

No executable check: both need the `claude` command and the `flow` and `propositions` plugins, which live in another repository; the test suite has neither. Neither check needs a signed-in Claude Code: the session's start event lists the loaded skills before any request to the model. Both are checked by hand in an isolated configuration directory, and the results are recorded on issues 28 and 49.

#### Scenario: A clean install

- **WHEN** research-submission is installed in an empty configuration directory with both marketplaces registered
- **THEN** a session lists the skills of `flow`, `propositions` and research-submission

### Requirement: The root README says that the dependencies have no version range

The root `README.md` SHALL contain the heading `### 維護：依賴的版本` followed by text that says no version range is set and that this is deliberate, that a dependency that is not installed yet comes at the current version of `propositions-projects` while an installed one is used as it is, that a range in the entry of `marketplace.json` has no effect, and that a range in `plugin.json` also limits the copies a user installed on their own. The text SHALL name issue 49 and the Claude Code version the behaviour was observed with. For a dependency that becomes incompatible, it SHALL tell the maintainer to release research-submission with the version raised in both files, to run the checker and the tests, and to ask users to update the two dependencies as well. It SHALL NOT tell the maintainer to widen a range. The root `README.md` SHALL NOT contain the heading `### 維護：依賴的版本範圍`.

#### Scenario: A dependency moves to a new minor version

- **WHEN** `propositions` is released as 0.25.0 and the maintainer reads the root README
- **THEN** the README tells them that research-submission needs no change unless the new version is incompatible

##### Example: no version range note

| Item | Present in `README.md` |
| --- | --- |
| heading `### 維護：依賴的版本` | yes |
| after the heading: `沒有設`, `還沒裝的，裝的是`, `目前的版本`, `已經裝好的，沿用`, `刻意`, `#49`, `2.1.353` and `不相容` | yes |
| a list item with `marketplace.json` and `沒有作用`, without `plugin.json` | yes |
| a list item with `plugin.json` and `限制使用者自己裝的`, without `marketplace.json` | yes |
| a numbered step with `同時升`, `marketplace.json` and `plugin.json` | yes |
| a numbered step with `check_marketplace.py` and `unittest discover` | yes |
| a numbered step with `一起更新`, `flow` and `propositions` | yes |
| after the heading: `放寬` | no |
| heading `### 維護：依賴的版本範圍`, with or without spaces at its end | no |
