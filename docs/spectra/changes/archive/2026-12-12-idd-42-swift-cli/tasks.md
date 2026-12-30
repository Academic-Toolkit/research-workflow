## 1. Package

- [x] 1.1 One executable replaces the plugin's scripts: the SwiftPM package with the executable and its seven subcommands, each taking its script's options; verified by the test with marker `spec-example: submission-cli / subcommands of the executable` passing
- [x] 1.2 [after: 1.1] A subcommand prints what its script prints: the shared Python-compatible pieces (JSON printing, html.unescape, PyYAML types, quantiles, round) and the seven ports with their Python tests moved to Swift Testing, markers kept; verified by `swift test` (149 tests), each port's comparison run against its script, and the test with marker `spec-example: submission-cli / same output as the scripts` passing

## 2. Platform and skills

- [x] 2.1 [after: 1.2] The package supports macOS only: `Package.swift` declares macOS only and `cli/README.md` states macOS only, the distribution and the known differences; verified by the test with marker `spec-example: submission-cli / macOS only` passing
- [x] 2.2 [after: 2.1] The skills keep calling the scripts until a release exists: no SKILL.md calls a subcommand; verified by the test with marker `spec-example: submission-cli / skills keep the scripts until a release` passing
- [x] 2.3 [after: 2.2] The whole Python suite and `check_marketplace.py` pass: `python3 -m unittest discover -s plugins/research-submission/tests` and `python3 plugins/research-submission/scripts/check_marketplace.py` exit 0
