## Why

The second verify round of issue 28 found four small inaccuracies. The exit-status requirement says an unreadable `plugin.json` exits with status 2, and its Example counts a missing file as unreadable, but the checker skips a plugin whose `plugin.json` does not exist (issue 30 decides how to report that). A plugin entry whose `name` is a list or an object, and a `marketplace.json` nested too deeply for the JSON parser, still end in a traceback and status 1, which reads as a violation. The reason given for the load requirement having no executable check names a signed-in Claude Code, which the recorded test did not need, and its `--plugin-dir` sentence cannot fail because `--plugin-dir` does not read dependencies from the marketplace entry. The install-section requirement and the plugin README present Claude Code v2.1.319 as the minimum for installing the dependencies, while the official documentation ties v2.1.319 to installing them when a plugin is updated.

## What Changes

- The exit-status requirement covers a `plugin.json` that exists; a missing `plugin.json` is skipped. The expected shape includes a string `name` for each plugin entry, and the checker exits with status 2 for an entry name that is not a string and for JSON nested too deeply to parse.
- The load requirement states what its check needs, and its `--plugin-dir` sentence claims only that the three plugins load in one session.
- The install-section requirement and the plugin README tie v2.1.319 to installing the dependencies on update.

## Non-Goals (optional)

- How a skipped `plugin.json` is reported (issue 30).
- The Purpose of the `marketplace-dependencies` spec (issue 31).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `marketplace-dependencies`: the exit-status requirement, the load requirement and the install-section requirement

## Impact

- Affected specs: `marketplace-dependencies`
- Affected code:
  - plugins/research-submission/scripts/check_marketplace.py
  - plugins/research-submission/tests/test_marketplace_dependencies.py
  - plugins/research-submission/README.md
