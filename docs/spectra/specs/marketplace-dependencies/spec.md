# marketplace-dependencies Specification

## Purpose

Defines how a plugin in this marketplace declares a dependency on a plugin from another marketplace, the checker that reports a declaration Claude Code would not honour, and what the bundled marketplace declares. It exists because `claude plugin validate` accepts a cross-marketplace dependency with no allowlist, and such a plugin installs without its dependency and then fails to load.

## Requirements

### Requirement: A dependency on another marketplace needs that marketplace on the allowlist

The marketplace checker SHALL report every plugin dependency whose marketplace is not the marketplace that hosts the plugin, unless that marketplace is listed in the top-level `allowCrossMarketplaceDependenciesOn` of `marketplace.json`.

- A dependency written as a string is `name` or `name@marketplace`. A string without `@` names a plugin of the hosting marketplace.
- A dependency written as an object has `name` and, optionally, `marketplace`. An object without `marketplace` names a plugin of the hosting marketplace.
- The hosting marketplace is the `name` of the `marketplace.json` that lists the plugin.
- Each violation message SHALL name the plugin, the dependency and the marketplace that is missing from the allowlist.

#### Scenario: A cross-marketplace dependency with no allowlist

- **WHEN** a plugin entry declares a dependency on a plugin of another marketplace and the allowlist does not list that marketplace
- **THEN** the checker reports one violation naming the plugin, the dependency and that marketplace

##### Example: allowlist rule

Hosting marketplace `m`; plugin entry `a`.

| Dependency of `a` | `allowCrossMarketplaceDependenciesOn` | Violations |
| --- | --- | --- |
| `{name: "x", marketplace: "other"}` | absent | 1, names `other` |
| `{name: "x", marketplace: "other"}` | `["other"]` | 0 |
| `{name: "x", marketplace: "other"}` | `["unrelated"]` | 1, names `other` |
| `{name: "x", marketplace: "m"}` | absent | 0 |
| `{name: "x"}` | absent | 0 |

#### Scenario: The marketplace is on the allowlist

- **WHEN** a plugin entry declares a dependency on a plugin of another marketplace and the allowlist lists that marketplace
- **THEN** the checker reports no violation for that dependency

##### Example: string and object forms

Hosting marketplace `m`; plugin entry `a`; allowlist absent.

| Dependency of `a` | Violations |
| --- | --- |
| `"x@other"` | 1, names `other` |
| `{name: "x", marketplace: "other"}` | 1, names `other` |
| `"x"` | 0 |
| `"x@m"` | 0 |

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

The checker script SHALL be runnable as `python3 plugins/research-submission/scripts/check_marketplace.py [--root DIR]`, where `DIR` holds `.claude-plugin/marketplace.json` and defaults to the repository root. It SHALL print each violation on its own line and exit with status 1 when there is at least one violation, and exit with status 0 and print no violation line otherwise.

#### Scenario: A repository with a violation

- **WHEN** the checker is run on a root whose marketplace has a cross-marketplace dependency and no allowlist
- **THEN** it prints the violation line and exits with status 1

#### Scenario: A repository without a violation

- **WHEN** the checker is run on a root whose marketplace has no violation
- **THEN** it exits with status 0

##### Example: exit status

| Root | Exit status | Printed |
| --- | --- | --- |
| a dependency on `other` with no allowlist | 1 | one line naming `other` |
| the same dependency with `["other"]` on the allowlist | 0 | no violation line |
| a marketplace with no dependencies | 0 | no violation line |

---
### Requirement: The bundled marketplace declares the dependencies of research-submission

The bundled `marketplace.json` SHALL list `propositions-projects` in `allowCrossMarketplaceDependenciesOn` and SHALL declare, in the `research-submission` entry, a dependency on `flow` with version range `^0.1.3` and on `propositions` with version range `^0.24.3`, each naming the marketplace `propositions-projects`. The `plugin.json` of `research-submission` SHALL declare no dependency. The checker run on the repository SHALL report no violation.

#### Scenario: The repository is checked as a whole

- **WHEN** the checker is run on this repository
- **THEN** it exits with status 0, and the entry of `research-submission` lists exactly the two dependencies above

##### Example: bundled marketplace declaration

| Item | Value |
| --- | --- |
| `allowCrossMarketplaceDependenciesOn` | contains `propositions-projects` |
| `research-submission` entry `dependencies` | `flow ^0.1.3` and `propositions ^0.24.3`, both with marketplace `propositions-projects` |
| `plugins/research-submission/.claude-plugin/plugin.json` `dependencies` | absent |
| checker run on the repository | exit status 0 |

---
### Requirement: The install section names the dependency marketplace

The root `README.md` and `plugins/research-submission/README.md` SHALL each contain the line `/plugin marketplace add PsychQuantHsu/propositions-projects` and SHALL name Claude Code version `v2.1.319` as the minimum for installing the dependencies. In the root `README.md` the registration line SHALL come before the first line that installs `research-submission@research-workflow`.

#### Scenario: The user reads the install section

- **WHEN** a user follows the install lines of either README from the top
- **THEN** the dependency marketplace is registered before research-submission is installed

##### Example: install section

| File | Contains the registration line | Names `v2.1.319` | Registration before the install line |
| --- | --- | --- | --- |
| `README.md` | yes | yes | yes |
| `plugins/research-submission/README.md` | yes | yes | not applicable |
