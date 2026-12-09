## MODIFIED Requirements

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
### Requirement: The checker exits non-zero when it reports a violation

The checker script SHALL be runnable as `python3 plugins/research-submission/scripts/check_marketplace.py [--root DIR]`, where `DIR` holds `.claude-plugin/marketplace.json` and defaults to the repository root. It SHALL print each violation on its own line and exit with status 1 when there is at least one violation, and exit with status 0 and print no violation line when there is none. When `marketplace.json` or the `plugin.json` of a plugin whose source is a relative path cannot be read, is not JSON, or does not have the expected shape, the checker SHALL exit with status 2, print no violation line and write a message to standard error. The expected shape is: each file holds a JSON object; `plugins`, when present, is a list of objects; `dependencies`, when present in an entry or a `plugin.json`, is a list whose items are strings or objects.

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

## ADDED Requirements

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

The root `README.md` and `plugins/research-submission/README.md` SHALL each contain a paragraph that begins with `**已經自己裝了 flow 或 propositions**`. The paragraph SHALL say that a dependency the user installed and enabled at the same scope is used as installed, and SHALL name the ranges `^0.1.3` and `^0.24.3` that the installed versions have to fall in.

#### Scenario: A user who already has the dependencies

- **WHEN** a user who installed `flow` and `propositions` from `propositions-projects` reads either README
- **THEN** the README tells them the installed copies are used and which versions research-submission accepts

##### Example: pre-installed dependencies note

| File | Starts the paragraph with the label | Names `^0.1.3` | Names `^0.24.3` |
| --- | --- | --- | --- |
| `README.md` | yes | yes | yes |
| `plugins/research-submission/README.md` | yes | yes | yes |

---
### Requirement: The root README explains how to widen the version ranges

The root `README.md` SHALL contain a heading `### 維護：依賴的版本範圍` followed by text that names the current ranges `^0.1.3` and `^0.24.3`, says that a caret range on a 0.x version admits only one minor version, and names the release tag form `<plugin>--v<version>` that the ranges resolve against.

#### Scenario: A dependency moves to a new minor version

- **WHEN** `propositions` is released as 0.25.0 and the maintainer reads the root README
- **THEN** the README tells them the range has to be widened in `marketplace.json` and that the dependency's release has to be tagged

##### Example: version range maintenance note

| Item | Present in `README.md` after the heading |
| --- | --- |
| heading `### 維護：依賴的版本範圍` | yes |
| `^0.1.3` and `^0.24.3` | yes |
| `<plugin>--v<version>` | yes |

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

After a clean install of research-submission with `propositions-projects` registered, the skills of `flow` and `propositions` SHALL be available in the same session as the skills of research-submission. Loading the three plugin directories with `--plugin-dir` SHALL load research-submission without a dependency error.

No executable check: this needs an installed, signed-in Claude Code and network access to both marketplaces, which the test suite does not have. It is checked by hand in an isolated configuration directory and the result is recorded in the Implementation Complete comment of issue 28.

#### Scenario: A clean install

- **WHEN** research-submission is installed in an empty configuration directory with both marketplaces registered
- **THEN** a session lists the skills of `flow`, `propositions` and research-submission
