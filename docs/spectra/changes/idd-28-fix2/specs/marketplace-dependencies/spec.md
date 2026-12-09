## MODIFIED Requirements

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
### Requirement: research-submission loads together with its dependencies

After a clean install of research-submission with `propositions-projects` registered, the skills of `flow` and `propositions` SHALL be available in the same session as the skills of research-submission. Loading the three plugin directories with `--plugin-dir` SHALL load the three plugins in one session. That second check does not exercise the dependency relation: `--plugin-dir` reads dependencies from `plugin.json`, and research-submission declares them in its marketplace entry only.

No executable check: the clean install needs the `claude` command and network access to `PsychQuantHsu/propositions-projects` on GitHub, and the `--plugin-dir` load needs the `claude` command and the `flow` and `propositions` plugin directories, which live in another repository; the test suite has none of these. Neither check needs a signed-in Claude Code: the session's start event lists the loaded skills before any request to the model. Both are checked by hand in an isolated configuration directory and the result is recorded in the Implementation Complete comment of issue 28.

#### Scenario: A clean install

- **WHEN** research-submission is installed in an empty configuration directory with both marketplaces registered
- **THEN** a session lists the skills of `flow`, `propositions` and research-submission
