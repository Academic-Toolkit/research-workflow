# submission-cli Specification

## Purpose

Defines the Swift executable that replaces the research-submission plugin's Python scripts: which subcommands it has, that each prints what its script printed, how each platform gets it, and that the skills keep calling the scripts until a signed release exists.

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

##### Example: no other subcommand

- **GIVEN** the subcommands registered in `Sources/ResearchSubmissionCLI/Main.swift`, hidden ones included
- **WHEN** their names are read
- **THEN** they are exactly the seven names above

---
### Requirement: A subcommand prints what its script prints

On the same inputs and environment, a subcommand SHALL write the same bytes to stdout and exit with the same status as the script it replaces, with only the differences that `cli/README.md` lists under "Known differences from the Python scripts"; that list is the only place the differences are written, and a difference it does not name is a defect. Where a script crashed with a traceback, the subcommand SHALL print the final error line and exit 1; it SHALL NOT go on as if the input were empty. The plugin folder is found from `RESEARCH_SUBMISSION_ROOT`, otherwise from the nearest folder above the executable that holds `venues/` and `schema/`.

#### Scenario: Output compared with the scripts

- **WHEN** a subcommand and its script run on the same inputs
- **THEN** stdout and the exit status are the same

##### Example: same output as the scripts

| Command (Python script, then subcommand, same arguments) | Compared |
| --- | --- |
| `title_census.py` / `title-census` `--from-file <fixture> --json --like fusion` | stdout, exit status |
| `title_census.py` / `title-census` `--from-file <fixture>` | stdout, exit status |
| `title_census.py` / `title-census` `--from-file <fixture> --like ""` | stdout, exit status |
| `title_census.py` / `title-census` `--issn 0000-0000 --next-url` with an empty cache | stdout, exit status |
| `title_census.py` / `title-census` `--issn 12345` | stdout, exit status 2 |
| `validate.py` / `validate` on the whole corpus | stdout, exit status |
| `venue_table.py` / `venue-table` `--format markdown` and `--format json` on every record | stdout, exit status |
| `check_marketplace.py` / `check-marketplace` `--root <repository>` | stdout, exit status |

---
### Requirement: macOS users get a binary, Linux and Windows users bring Swift

The tool SHALL support macOS, Linux and Windows. On macOS, users get a signed, notarized binary from a GitHub release, and `Package.swift` declares the lowest macOS version. On Linux and Windows, the user installs the Swift toolchain; where it is missing, the wrapper that starts the tool SHALL stop with a message that says so and tells how to install it. `cli/README.md` SHALL state this, SHALL state that the signing identity and the notary profile are read from the environment, and SHALL name what still keeps the package from building on Windows as long as something does. The package SHALL build, and its tests SHALL pass, on macOS and on Linux. No text of the package or of the repository's `CLAUDE.md` SHALL say that the tool supports macOS only.

#### Scenario: A user outside macOS

- **WHEN** a Linux or Windows user reads `cli/README.md`
- **THEN** it says that the platform is supported with a Swift toolchain the user installs

##### Example: platforms

| Checked text | Expected |
| --- | --- |
| `Package.swift` | `platforms: [.macOS(...)]` |
| `cli/README.md` | names the signed binary for macOS, `Linux and Windows` with a Swift toolchain the user installs, and a message that tells how to install it |
| `CLAUDE.md` | a line for Linux and Windows that says they are supported and that a missing Swift is reported with how to install it |
| `Package.swift`, `cli/README.md`, `Main.swift`, `CLAUDE.md` | none contains `macOS only` or `只給 Mac` |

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
