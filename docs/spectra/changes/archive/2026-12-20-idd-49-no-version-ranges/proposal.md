## Why

The `research-submission` entry in `marketplace.json` gives version ranges for `flow` (`^0.1.3`) and `propositions` (`^0.24.3`). Installs in an isolated configuration directory with Claude Code 2.1.353 (issue 49) show that a range in a marketplace entry has no effect: the current version of the dependency is installed and the dependent plugin loads, inside the range or not. Both READMEs say the opposite, and the root README asks the maintainer to widen the ranges at every minor release. A range in `plugin.json` does take effect, but it also limits the copies of `flow` and `propositions` that a user installed on their own: with `^0.1.3`, an update to flow 0.2.0 is withheld. The maintainer decided to set no range.

## What Changes

- The bundled marketplace declares the two dependencies without a `version`. They stay in the marketplace entry only, and the allowlist stays.
- Both READMEs say that research-submission does not limit the versions of `flow` and `propositions`.
- The maintenance note of the root README says that there is no range, why, and what to do when a dependency becomes incompatible. It replaces the note on widening the ranges.
- research-submission goes from 0.10.0 to 0.10.1.

## Non-Goals

- `check_marketplace.py` does not change. The test of the bundled marketplace already fails when a range comes back, and the script is being moved to Swift (issue 42).
- The old owner name of `propositions-projects` in the install lines (issue 51).
- The Purpose of the `marketplace-dependencies` spec (issue 31).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `marketplace-dependencies`: the bundled declaration, the note for users who already have the dependencies, and the maintenance note of the root README

## Impact

- Affected specs: `marketplace-dependencies`
- Affected code:
  - .claude-plugin/marketplace.json
  - plugins/research-submission/.claude-plugin/plugin.json
  - plugins/research-submission/tests/test_marketplace_dependencies.py
  - README.md
  - plugins/research-submission/README.md
