## Why

The research-submission plugin is about to depend on two plugins that live in another marketplace (`flow` and `propositions`, in `propositions-projects`). Claude Code installs a dependency from another marketplace only when the marketplace that hosts the plugin lists it in `allowCrossMarketplaceDependenciesOn`. `claude plugin validate` does not check this: a manifest with a cross-marketplace dependency and no allowlist passes, and the official documentation says such a plugin installs without its dependency and then fails to load. The repository has no check of its own for marketplace manifests.

## What Changes

- `plugins/research-submission/scripts/check_marketplace.py` is new: it reads `.claude-plugin/marketplace.json` and each plugin's `plugin.json` and reports a cross-marketplace dependency that is not on the allowlist, a cross-marketplace dependency written in a `plugin.json`, and a plugin whose `plugin.json` and marketplace entry disagree on the version.
- `.claude-plugin/marketplace.json` gains `allowCrossMarketplaceDependenciesOn: ["propositions-projects"]`; the `research-submission` entry declares dependencies on `flow` and `propositions` with version ranges; the entry version goes from 0.9.0 to 0.10.0 and the marketplace version from 0.4.0 to 0.5.0.
- `plugins/research-submission/.claude-plugin/plugin.json` changes only its version, to 0.10.0. It declares no dependency.
- The root `README.md` and `plugins/research-submission/README.md` tell the user to register the `propositions-projects` marketplace before installing research-submission.

## Non-Goals (optional)

- The venue-flow feature that uses the two plugins (issue 27).
- The other three plugins of this marketplace.
- `propositions-projects` itself: only release tags are added there, outside this repository.
- Fixing `claude plugin validate`, which belongs to Claude Code.
- Checking that a dependency resolves at install time: that needs an installed Claude Code and is verified by hand.

## Capabilities

### New Capabilities

- `marketplace-dependencies`: how plugin dependencies on another marketplace are declared, the checker that reports a missing allowlist, and what the bundled marketplace declares

### Modified Capabilities

(none)

## Impact

- Affected specs: new `marketplace-dependencies`
- Affected code:
  - plugins/research-submission/scripts/check_marketplace.py (new)
  - plugins/research-submission/tests/test_marketplace_dependencies.py (new)
  - .claude-plugin/marketplace.json
  - plugins/research-submission/.claude-plugin/plugin.json
  - README.md
  - plugins/research-submission/README.md
