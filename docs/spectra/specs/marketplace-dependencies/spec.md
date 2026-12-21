# marketplace-dependencies Specification

## Purpose

Defines how a plugin in this marketplace declares a dependency on a plugin from another marketplace, the checker that reports a declaration Claude Code would not honour, and what the bundled marketplace declares. It exists because `claude plugin validate` accepts a cross-marketplace dependency with no allowlist, and such a plugin installs without its dependency and then fails to load.

## Requirements

### Requirement: A dependency on another marketplace needs that marketplace on the allowlist

The marketplace checker SHALL report every plugin dependency whose marketplace is not the marketplace that hosts the plugin, unless that marketplace is listed in the top-level `allowCrossMarketplaceDependenciesOn` of `marketplace.json`.

- A dependency written as a string is `name` or `name@marketplace`. A string without `@` names a plugin of the hosting marketplace.
- A dependency written as an object has `name` and, optionally, `marketplace`. An object without `marketplace` names a plugin of the hosting marketplace.
- The hosting marketplace is the `name` of the `marketplace.json` that lists the plugin.
- Each violation message SHALL begin with the plugin name followed by a colon, and SHALL name the dependency and the marketplace that is missing from the allowlist.

#### Scenario: A cross-marketplace dependency with no allowlist

- **WHEN** a plugin entry declares a dependency on a plugin of another marketplace and the allowlist does not list that marketplace
- **THEN** the checker reports one violation naming the plugin, the dependency and that marketplace

##### Example: allowlist rule

Hosting marketplace `m`; plugin entry `a`. Each violation begins with `a:`.

| Dependency of `a` | `allowCrossMarketplaceDependenciesOn` | Violations |
| --- | --- | --- |
| `{name: "x", marketplace: "other"}` | absent | 1, names `other` |
| `{name: "x", marketplace: "other"}` | `["other"]` | 0 |
| `{name: "x", marketplace: "other"}` | `["unrelated"]` | 1, names `other` |
| `{name: "x", marketplace: "m"}` | absent | 0 |
| `{name: "x"}` | absent | 0 |

#### Scenario: The marketplace is on the allowlist

- **WHEN** a plugin entry declares a dependency on a plugin of another marketplace and the allowlist lists that marketplace
- **THEN** the checker reports no violation for that dependency, in the string form and in the object form

##### Example: string and object forms

Hosting marketplace `m`; plugin entry `a`. Each violation begins with `a:`.

| Dependency of `a` | `allowCrossMarketplaceDependenciesOn` | Violations |
| --- | --- | --- |
| `"x@other"` | absent | 1, names `other` |
| `{name: "x", marketplace: "other"}` | absent | 1, names `other` |
| `"x@other"` | `["other"]` | 0 |
| `"x"` | absent | 0 |
| `"x@m"` | absent | 0 |

---
### Requirement: A cross-marketplace dependency is declared in the marketplace entry only

The marketplace checker SHALL report a dependency declared in a plugin's `plugin.json` when the dependency names a marketplace, in either the string form `name@marketplace` or the object form with a `marketplace` field. A dependency that names no marketplace in a `plugin.json` is not reported.

#### Scenario: A marketplace named in plugin.json

- **WHEN** a plugin's `plugin.json` lists a dependency that names a marketplace
- **THEN** the checker reports one violation naming the plugin and saying the dependency belongs in the marketplace entry

##### Example: declaration site

| `dependencies` in the plugin's `plugin.json` | Violations |
| --- | --- |
| `["x@other"]` | 1, names the plugin |
| `[{name: "x", marketplace: "other"}]` | 1, names the plugin |
| `["x"]` | 0 |
| `[{name: "x", version: "^1.0"}]` | 0 |
| absent | 0 |

---
### Requirement: A plugin manifest and its marketplace entry agree on the version

The marketplace checker SHALL report a plugin whose `plugin.json` `version` differs from the `version` of its entry in `marketplace.json`. A plugin whose entry or `plugin.json` has no `version` is not reported.

#### Scenario: The two versions differ

- **WHEN** the `version` in a plugin's `plugin.json` differs from the `version` of its marketplace entry
- **THEN** the checker reports one violation naming the plugin and both versions

##### Example: version agreement

| `plugin.json` version | Entry version | Violations |
| --- | --- | --- |
| `0.10.0` | `0.10.0` | 0 |
| `0.10.0` | `0.9.0` | 1, names `0.10.0` and `0.9.0` |
| absent | `0.9.0` | 0 |

---
### Requirement: The checker exits non-zero when it reports a violation

The checker script SHALL be runnable as `python3 plugins/research-submission/scripts/check_marketplace.py [--root DIR]`, where `DIR` holds `.claude-plugin/marketplace.json` and defaults to the repository root. It SHALL print each violation on its own line and exit with status 1 when there is at least one violation, and exit with status 0 and print no violation line when there is none. When `marketplace.json` cannot be read, is not JSON or does not have the expected shape, or when the `plugin.json` of a plugin whose source is a relative path exists and cannot be read, is not JSON or does not have the expected shape, the checker SHALL exit with status 2, print no violation line and write a message to standard error. A plugin whose `plugin.json` does not exist is skipped. The expected shape is: each file holds a JSON object; `plugins`, when present, is a list of objects; each plugin entry's `name`, when present, is a string; `dependencies`, when present in an entry or a `plugin.json`, is a list whose items are strings or objects.

#### Scenario: A repository with a violation

- **WHEN** the checker is run on a root whose marketplace has a cross-marketplace dependency and no allowlist
- **THEN** it prints the violation line and exits with status 1

#### Scenario: A repository without a violation

- **WHEN** the checker is run on a root whose marketplace has no violation
- **THEN** it exits with status 0

#### Scenario: Input the checker cannot read

- **WHEN** the checker is run on a root whose `marketplace.json` is missing, is not JSON, or has an unexpected shape
- **THEN** it exits with status 2 and prints no violation line

##### Example: exit status

| Root | Exit status | Printed |
| --- | --- | --- |
| a dependency on `other` with no allowlist | 1 | one line naming `other` |
| the same dependency with `["other"]` on the allowlist | 0 | no violation line |
| a marketplace with no dependencies | 0 | no violation line |
| no `marketplace.json` | 2 | no violation line |
| a `marketplace.json` that is not JSON | 2 | no violation line |
| a `marketplace.json` whose `plugins` holds a string | 2 | no violation line |
| a `plugin.json` whose `dependencies` is a string | 2 | no violation line |
| a plugin entry whose `name` is a list | 2 | no violation line |
| a `marketplace.json` nested deeper than the JSON parser accepts | 2 | no violation line |
| a plugin whose `plugin.json` does not exist | 0 | no violation line |

---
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


<!-- @trace
source: idd-49-fix1
updated: 2026-12-20
code:
  - README.md
  - plugins/research-submission/README.md
tests:
  - plugins/research-submission/tests/test_marketplace_dependencies.py
-->

---
### Requirement: The install section names the dependency marketplace

The root `README.md` and `plugins/research-submission/README.md` SHALL each contain the line `/plugin marketplace add PsychQuantHsu/propositions-projects` and SHALL name Claude Code version `v2.1.319` in a sentence that ties it to installing the dependencies when research-submission is updated, which is the case the official documentation gives that version for. In the root `README.md` the registration line SHALL come before the first line that installs `research-submission@research-workflow`.

#### Scenario: The user reads the install section

- **WHEN** a user follows the install lines of either README from the top
- **THEN** the dependency marketplace is registered before research-submission is installed

##### Example: install section

| File | Contains the registration line | Names `v2.1.319` in a sentence that mentions updating (`更新`) | Registration before the install line |
| --- | --- | --- | --- |
| `README.md` | yes | yes | yes |
| `plugins/research-submission/README.md` | yes | yes | not applicable |

---
### Requirement: The allowlist is a list of marketplace names

When `allowCrossMarketplaceDependenciesOn` is present and is not a list of strings, the marketplace checker SHALL report one violation that names the field, and SHALL treat no marketplace as allowlisted.

#### Scenario: The allowlist is written as a string

- **WHEN** `allowCrossMarketplaceDependenciesOn` is the string `"other"` and a plugin depends on a plugin of marketplace `other`
- **THEN** the checker reports one violation naming the field and one violation naming `other`

##### Example: allowlist type

Hosting marketplace `m`; plugin entry `a` depends on `{name: "x", marketplace: "other"}`.

| `allowCrossMarketplaceDependenciesOn` | Violations |
| --- | --- |
| `"other"` | 2: one names `allowCrossMarketplaceDependenciesOn`, one names `other` |
| `["other", 1]` | 2: one names `allowCrossMarketplaceDependenciesOn`, one names `other` |
| `[]` | 1, names `other` |
| `["other"]` | 0 |

---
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


<!-- @trace
source: idd-49-fix2
updated: 2026-12-21
code:
  - README.md
tests:
  - plugins/research-submission/tests/test_marketplace_dependencies.py
-->

---
### Requirement: The plugin README runs the checker from the repository root

`plugins/research-submission/README.md` SHALL show the checker as `python3 plugins/research-submission/scripts/check_marketplace.py`, run from the root of a clone of this repository, and SHALL NOT show it under `${CLAUDE_PLUGIN_ROOT}`, where its default root holds no `marketplace.json`.

#### Scenario: A maintainer looks up how to run the checker

- **WHEN** a maintainer reads the Scripts section of the plugin README
- **THEN** the command runs from the repository root

##### Example: checker invocation

| Text in `plugins/research-submission/README.md` | Present |
| --- | --- |
| `python3 plugins/research-submission/scripts/check_marketplace.py` | yes |
| `${CLAUDE_PLUGIN_ROOT}/scripts/check_marketplace.py` | no |

---
### Requirement: research-submission loads together with its dependencies

After a clean install of research-submission with `propositions-projects` registered, the skills of `flow` and `propositions` SHALL be available in the same session as the skills of research-submission. Loading the three plugin directories with `--plugin-dir` SHALL load the three plugins in one session. That second check does not exercise the dependency relation: `--plugin-dir` reads dependencies from `plugin.json`, and research-submission declares them in its marketplace entry only.

No executable check: both need the `claude` command and the `flow` and `propositions` plugins, which live in another repository; the test suite has neither. Neither check needs a signed-in Claude Code: the session's start event lists the loaded skills before any request to the model. Both are checked by hand in an isolated configuration directory, and the results are recorded on issues 28 and 49.

#### Scenario: A clean install

- **WHEN** research-submission is installed in an empty configuration directory with both marketplaces registered
- **THEN** a session lists the skills of `flow`, `propositions` and research-submission


<!-- @trace
source: idd-49-fix1
updated: 2026-12-20
code:
  - README.md
  - plugins/research-submission/README.md
tests:
  - plugins/research-submission/tests/test_marketplace_dependencies.py
-->

---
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

<!-- @trace
source: idd-49-fix2
updated: 2026-12-21
code:
  - README.md
tests:
  - plugins/research-submission/tests/test_marketplace_dependencies.py
-->
