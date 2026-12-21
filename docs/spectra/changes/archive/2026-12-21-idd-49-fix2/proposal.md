## Why

The second verify round of issue 49 passed and listed small gaps. The tests of the two README notes look for phrases, so a sentence that says the opposite and keeps the phrase passes. The ban on `不會載入` covers the whole file and also rejects a correct sentence about a missing dependency. A space at the end of the maintenance heading ends a test in an exception. The release steps no longer ask the maintainer to try the fix with the new version of the dependency, and the test suite does not load the dependencies.

## What Changes

- The Examples of the two README notes list whole sentences, and the tests compare them.
- The ban names the old claim (`超出範圍`), not every use of `不會載入`.
- The maintenance note begins its release steps with a trial of the fixed research-submission together with the new version of the dependency.

## Non-Goals

- A test that judges the meaning of any added sentence. The tests compare text.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `marketplace-dependencies`: the note for users who already have the dependencies, and the maintenance note of the root README

## Impact

- Affected specs: `marketplace-dependencies`
- Affected code:
  - plugins/research-submission/tests/test_marketplace_dependencies.py
  - README.md
