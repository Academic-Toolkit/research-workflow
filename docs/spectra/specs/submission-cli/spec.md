# submission-cli Specification

## Purpose

Defines the Swift executable that replaces the research-submission plugin's Python scripts: which subcommands it has, that each prints what its script printed, that it supports macOS only, and that the skills keep calling the scripts until a signed release exists.

## Requirements

### Requirement: One executable replaces the plugin's scripts

The package `plugins/research-submission/cli/` SHALL build one executable, `research-submission`, with exactly these subcommands, each taking the long options and positional arguments of the script it replaces: `title-census` (`title_census.py`), `validate` (`validate.py`), `verify` (`verify.py`), `venue-table` (`venue_table.py`), `venue-topic-scan` (`venue_topic_scan.py`), `sample-review-times` (`sample_review_times.py`) and `check-marketplace` (`check_marketplace.py`).

#### Scenario: The help lists the subcommands

- **WHEN** `research-submission --help` runs
- **THEN** it exits 0 and lists every subcommand

##### Example: subcommands of the executable

- **GIVEN** the package built with `swift build`
- **WHEN** `research-submission --help` runs
- **THEN** each of `title-census`, `validate`, `verify`, `venue-table`, `venue-topic-scan`, `sample-review-times` and `check-marketplace` is on a line of its own in the subcommand list

---
### Requirement: A subcommand prints what its script prints

On the same inputs and environment, a subcommand SHALL write the same bytes to stdout and exit with the same status as the script it replaces, with only these differences: a usage error exits 64 where argparse exited 2; YAML with a repeated mapping key is refused; `validate` prints a non-string YAML key as a string; where a script crashed with a traceback, the subcommand prints the final error line and exits 1. The plugin folder is found from `RESEARCH_SUBMISSION_ROOT`, otherwise from the nearest folder above the executable that holds `venues/` and `schema/`.

#### Scenario: Output compared with the scripts

- **WHEN** a subcommand and its script run on the same inputs
- **THEN** stdout and the exit status are the same

##### Example: same output as the scripts

| Command (Python script, then subcommand, same arguments) | Compared |
| --- | --- |
| `title_census.py` / `title-census` `--from-file <fixture> --json --like fusion` | stdout, exit status |
| `title_census.py` / `title-census` `--from-file <fixture>` | stdout, exit status |
| `title_census.py` / `title-census` `--issn 0000-0000 --next-url` with an empty cache | stdout, exit status |
| `title_census.py` / `title-census` `--issn 12345` | stdout, exit status 2 |
| `validate.py` / `validate` on the whole corpus | stdout, exit status |
| `venue_table.py` / `venue-table` `--format markdown` and `--format json` on every record | stdout, exit status |
| `check_marketplace.py` / `check-marketplace` `--root <repository>` | stdout, exit status |

---
### Requirement: The package supports macOS only

`Package.swift` SHALL declare macOS as its only platform, and `cli/README.md` SHALL state that the tool supports macOS only and that users get a signed, notarized binary from a GitHub release whose signing identity and notary profile are read from the environment.

#### Scenario: Platform of the package

- **WHEN** `Package.swift` and the README are read
- **THEN** macOS is the only platform

##### Example: macOS only

| Checked text | Expected |
| --- | --- |
| `Package.swift` | `platforms: [.macOS(...)]` and no other platform |
| `cli/README.md` | contains `macOS only` |

---
### Requirement: The skills keep calling the scripts until a release exists

Until a signed release of the binary is published, no skill of the plugin SHALL call `research-submission <subcommand>`; the skills keep calling the Python scripts, so the main branch never points at a binary users cannot get.

#### Scenario: Skill text before the release

- **WHEN** the plugin's SKILL.md files are read
- **THEN** none calls a subcommand of the executable

##### Example: skills keep the scripts until a release

- **GIVEN** every `skills/*/SKILL.md` of the plugin
- **WHEN** each is searched for `research-submission` followed by a subcommand name
- **THEN** no file contains it
