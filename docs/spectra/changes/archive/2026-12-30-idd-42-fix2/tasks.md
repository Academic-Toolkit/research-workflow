## 1. Tests

- [x] 1.1 Pages are fetched through the browser and read from the cache: tests with markers `spec-example: choose-title / saved pages that are not the whole journal`, `spec-example: choose-title / a full last page that completes the journal`, `spec-example: choose-title / a short page fetched again`, `spec-example: choose-title / a page saved twice` and `spec-example: choose-title / a gap in the numbering`, in Python and in Swift
- [x] 1.2 Research titles are classified into a closed list of forms: the test with marker `spec-example: choose-title / forms of research titles` asserts the new rows
- [x] 1.3 Entries for Akashic are written without the DOIs already in the store: tests with markers `spec-example: choose-title / a skipped DOI that ends in a closing bracket` and `spec-example: choose-title / entries into the folder of the saved pages`
- [x] 1.4 The skill proposes titles from the census and keeps Akashic optional: the test with marker `spec-example: choose-title / stated rules of choose-title` asserts the new words, `--library` in every `akashic` command and the temporary folder
- [x] 1.5 One executable replaces the plugin's scripts, and macOS users get a binary, Linux and Windows users bring Swift: tests with markers `spec-example: submission-cli / no other subcommand` and `spec-example: submission-cli / platforms`

## 2. Script, port and guidance

- [x] 2.1 [after: 1.4] `title_census.py`, `TitleCensus.swift` and SKILL.md; verified by tests 1.1 to 1.4 passing
- [x] 2.2 [after: 1.5] `Main.swift`, `Package.swift`, `cli/README.md` and `CLAUDE.md`; verified by test 1.5 passing
- [x] 2.3 [after: 1.5] `Package.swift`, `Package.resolved`, the sources that use `URLSession` or SHA-256 and the recorded files `expected.calls`; verified by the marked tests `spec-example: submission-cli / subcommands of the executable` and `spec-example: submission-cli / same output as the scripts` passing on Linux

## 3. Verification

- [x] 3.1 [after: 2.1, 2.2, 2.3] The Python suite passes: `python3 -m unittest discover -s plugins/research-submission/tests` exits 0, and `swift test` in `plugins/research-submission/cli` passes on Linux. It was not run on macOS for this record
