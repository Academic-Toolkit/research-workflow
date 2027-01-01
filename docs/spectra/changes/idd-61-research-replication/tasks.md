## 1. The tool

- [x] 1.1 Requirements: The command handles one paper or a folder of papers; The command reads files written by common tools and names what is wrong; The reports fit any project. Write the tests of `ReplicationKit/Tests/ReplicationKitTests/InputTests.swift` first, then the code. Verification: the tests fail before the code and `swift test --package-path plugins/research-replication/ReplicationKit` passes after it.
- [x] 1.2 Requirement: Each cell gets one of four verdicts. Verification: the existing tests of `ComparisonTests.swift` pass.
- [x] 1.3 Requirement: The command is obtained safely on each platform. Write the tests of `tests/Tests/ResearchReplicationTests/LauncherTests.swift`, one for each row of the example, then `scripts/replication`. Verification: the tests fail before the script and pass after it.

## 2. The skills

- [x] 2.1 Requirements: The skill works without another project; Margins are fixed before the simulation runs; The method page defines four levels and four verdicts. Write the text tests, then `skills/paper-replicate/`. Verification: the text tests pass.
- [x] 2.2 Requirements: Every claim goes through five steps; There are exactly four conclusions; Nothing is sent. Write the text tests, then `skills/paper-error-check/SKILL.md`. Verification: the text tests pass.
- [ ] 2.3 Requirement: The plugin names no real paper as wrong. Verification: the tests pass, and a list kept outside the repository finds no match in the branch and its commit messages.

## 3. The example and the registration

- [ ] 3.1 Requirement: A fictional paper shows a complete replication. Write `examples/fictional-paper/`. Verification: `replication check` passes, each verdict appears, and a new run of `simulate.R` leaves `comparison.csv` unchanged.
- [ ] 3.2 Requirement: The plugin is registered. Write `plugin.json`, the README, the marketplace entry, the row in the repository README and the CI steps. Verification: `claude plugin validate plugins/research-replication` and the tests of the repository pass.

## 4. Acceptance

- [ ] 4.1 Run the seven scenarios of the two skills with and without the skill. Verification: the table of results is shown to the maintainer.
- [ ] 4.2 On Linux, build the tool with `scripts/replication` and run it on the fictional paper. Verification: the report is identical to the one in the repository.
