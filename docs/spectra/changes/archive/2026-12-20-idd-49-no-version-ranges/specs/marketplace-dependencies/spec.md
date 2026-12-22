## MODIFIED Requirements

### Requirement: The bundled marketplace declares the dependencies of research-submission

The bundled `marketplace.json` SHALL list `propositions-projects` in `allowCrossMarketplaceDependenciesOn` and SHALL declare, in the `research-submission` entry, a dependency on `flow` and on `propositions`, each naming the marketplace `propositions-projects` and none giving a `version`. The `plugin.json` of `research-submission` SHALL declare no dependency. The checker run on the repository SHALL report no violation.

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

The root `README.md` and `plugins/research-submission/README.md` SHALL each contain a paragraph that begins with `**已經自己裝了 flow 或 propositions**`. The paragraph SHALL say that a dependency the user installed and enabled at the same scope is used as installed, and that research-submission does not limit the version of a dependency (`沒有限制依賴的版本`). It SHALL NOT give a version range for either dependency.

#### Scenario: A user who already has the dependencies

- **WHEN** a user who installed `flow` and `propositions` from `propositions-projects` reads either README
- **THEN** the README tells them the installed copies are used and can be updated without regard to research-submission

##### Example: pre-installed dependencies note

| File | Starts the paragraph with the label | Says `沒有限制依賴的版本` | Gives a range (`^0.`) |
| --- | --- | --- | --- |
| `README.md` | yes | yes | no |
| `plugins/research-submission/README.md` | yes | yes | no |

## ADDED Requirements

### Requirement: The root README says that the dependencies have no version range

The root `README.md` SHALL contain the heading `### 維護：依賴的版本` followed by text that says no version range is set (`沒有設`) and that this is deliberate, that a range in the entry of `marketplace.json` has no effect, and that a range in `plugin.json` also limits the copies a user installed on their own. The text SHALL name issue 49 and the Claude Code version the behaviour was observed with, and SHALL say what the maintainer does when a dependency becomes incompatible. The root `README.md` SHALL NOT contain the heading `### 維護：依賴的版本範圍`.

#### Scenario: A dependency moves to a new minor version

- **WHEN** `propositions` is released as 0.25.0 and the maintainer reads the root README
- **THEN** the README tells them that research-submission needs no change unless the new version is incompatible

##### Example: no version range note

| Item | Present in `README.md` |
| --- | --- |
| heading `### 維護：依賴的版本` | yes |
| `沒有設`, `沒有作用`, `plugin.json`, `#49`, `2.1.353` and `不相容` after the heading | yes |
| heading `### 維護：依賴的版本範圍` | no |

## REMOVED Requirements

### Requirement: The root README explains how to widen the version ranges

**Reason**: No version range is set any more, so there is nothing to widen (issue 49).

**Migration**: The requirement "The root README says that the dependencies have no version range" replaces it.
