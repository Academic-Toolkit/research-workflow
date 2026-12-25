## Why

The first verify round of issue 49 found that only the root README says which version of `flow` and `propositions` a new install gets. The issue asks both READMEs and the spec to say it. The tests of the two README notes look for single keywords, so a range written as `>=0.24.3`, the sentence that research-submission is not loaded outside a range, or the roles of the two files swapped would all pass. The maintenance note also lost two release steps that have nothing to do with ranges, and the load requirement gives network access to GitHub as a need of the clean install, which the installs of issue 49 from local clones disprove.

## What Changes

- The bundled declaration requirement says which version a dependency that is not installed yet gets.
- Both READMEs say it as well. Their note gives no range in any form and does not say that research-submission is not loaded outside a range.
- The maintenance note says what each of the two files does with a range, how to release research-submission, and that users are asked to update the two dependencies as well.
- The load requirement no longer names GitHub as a need of the clean install.
- The root README names 0.10.0 or later, not 0.10.0, where it describes updating from a version without dependencies.

## Non-Goals

- The Purpose of the `marketplace-dependencies` spec (issue 31).
- The old owner name of `propositions-projects` (issue 51).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `marketplace-dependencies`: the bundled declaration, the note for users who already have the dependencies, the load requirement and the maintenance note of the root README

## Impact

- Affected specs: `marketplace-dependencies`
- Affected code:
  - plugins/research-submission/tests/test_marketplace_dependencies.py
  - README.md
  - plugins/research-submission/README.md
