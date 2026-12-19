## Problem

The maintainer decided that his ecosystem is written in Swift and supports macOS only, and that the research-submission plugin moves from Python to Swift in issue 42 (Decision comment of 2026-12-12). The plugin's seven Python scripts are called by its skills; replacing them must not change what the skills read, and the skills must not point at a binary that users cannot get yet.

## Proposed Solution

- One SwiftPM package, `plugins/research-submission/cli/`, with one executable, `research-submission`, and one subcommand per script: `title-census`, `validate`, `verify`, `venue-table`, `venue-topic-scan`, `sample-review-times`, `check-marketplace`. Each takes the script's options.
- Each subcommand prints the same output as its script on the same inputs. Shared pieces reproduce the Python behaviours the output depends on: `json.dumps` formatting, `html.unescape`, PyYAML's implicit types, `statistics.quantiles`, `round`.
- The package supports macOS only. Users will get a signed, notarized universal binary from a GitHub release; until that release exists, the skills keep calling the Python scripts, and switching them is a later change.

## Non-Goals

- Publishing the release and switching the skills to the binary (a later change, after the maintainer confirms the release).
- Fixing behaviours of the scripts while porting them; known bugs are ported as they are (for example `verify.py --write`, issue 2).
- The other plugins of this repository.

## Impact

- `plugins/research-submission/cli/` (new)
- `plugins/research-submission/tests/test_swift_cli.py` (new)
- `CLAUDE.md` (the rule: macOS only, programs in Swift)
