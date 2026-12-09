## Why

The first verify round of issue 28 found that two expectations of the issue were not met and that the marketplace checker has gaps. The issue asks the READMEs to say what happens when the user installed the dependencies first, and asks for a check that research-submission loads together with `flow` and `propositions`; neither was done. The checker exits with status 2 when it cannot read its input, but no requirement states that, and input with an unexpected shape crashes with a traceback and status 1, which reads as a violation. An allowlist written as a string is compared as a substring, so a dependency on a marketplace whose name is part of that string passes silently. The plugin README shows the checker run from the installed plugin, where its default root has no `marketplace.json`.

## What Changes

- The checker exits with status 2, prints no violation line and writes a message to standard error when `marketplace.json` or a plugin's `plugin.json` cannot be read, is not JSON, or does not have the expected shape.
- The checker reports an `allowCrossMarketplaceDependenciesOn` that is not a list of marketplace names, and then treats no marketplace as allowlisted.
- The Example of the string and object forms gains a row with the marketplace on the allowlist, so the scenario of an allowlisted marketplace has a row of its own.
- Both READMEs say what happens when the user installed `flow` or `propositions` before research-submission.
- The root README explains how to widen the version ranges when `flow` or `propositions` moves to a new minor version.
- The plugin README shows the checker run from the repository root, as a maintainer's tool.
- The checker's docstring states the failure modes as the install test of round 1 observed them.

## Non-Goals (optional)

- The follow-up findings of the verify report (issue 30): plugin manifests that are skipped without a message, and sources outside the root.
- The Purpose of the `marketplace-dependencies` spec. A delta spec cannot change the Purpose of an existing capability; its wording about the failure mode stays as archived.
- Releasing a new version: 0.10.0 has not been merged.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `marketplace-dependencies`: exit status 2 for unreadable or malformed input, the type of the allowlist, the README notes on pre-installed dependencies and version ranges, the checker's invocation, and loading research-submission with its dependencies

## Impact

- Affected specs: `marketplace-dependencies`
- Affected code:
  - plugins/research-submission/scripts/check_marketplace.py
  - plugins/research-submission/tests/test_marketplace_dependencies.py
  - README.md
  - plugins/research-submission/README.md
