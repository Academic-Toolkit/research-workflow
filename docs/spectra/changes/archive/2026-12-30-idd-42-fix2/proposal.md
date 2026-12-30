## Problem

The second verify round of issue 42 and a later review of its pull request found that the choose-title change still did not hold in these places. The fixes edited the two specs directly; this record was added after them and says what changed and why.

- The census called a set of saved pages complete when the last page had fewer than 1000 items. Empty pages, pages of another journal, partial pages and a page saved over by `--entries` passed as the whole journal.
- After that was corrected, a short page was taken as final. Crossref sometimes answers with fewer items than asked, with the right total and `next-cursor`, and gives the whole page when the same URL is fetched again. The script told the user to fetch every page again where one was enough.
- `--skip-dois` removed closing brackets from the DOIs of the dry-run file but not from the DOI of the item, so a DOI that ends in `)` was written to the store again.
- The declarative form counted infinitives, adjectives and clauses inside a noun phrase as sentences.
- The skill had no rule for when an Akashic store holds the whole journal, its query did not name the store, and its files were left in the current folder, where a later run could import an old one.
- The repository's rule said that the tools support macOS only. The maintainer corrected it: Linux and Windows are supported when the user installs Swift, and a missing Swift must be reported with how to install it.
- The Swift package did not build on Linux, where the repository's workflow now runs `tests/test_swift_cli.py`, which builds it. Six test cases of `sample-review-times` read recorded files that were never committed, because the repository ignores `*.log`.
- The submission-cli spec listed fewer differences from the scripts than `cli/README.md`, and a hidden subcommand contradicted its list of subcommands.

## Proposed Solution

- A saved page must be a whole Crossref response for the ISSN, every page before the last must have 1000 items, and the census is complete only when the distinct DOIs reach the `total-results` of the first page. `--next-url` prints that total and the URL of a missing page. `--entries` refuses a path in the folder of the saved pages.
- The message of a short page names it and says to move only that file away and fetch it again. Starting from the first page is left for a page that has the same number of items again, and for a last page that is not short, for example because a page was saved twice.
- A DOI of the skip file counts both as written and without its trailing punctuation.
- The declarative form needs a finite verb, found by closed lists.
- The skill reads from the store when its distinct items are at least 95% of the journal's total, names the store in every `akashic` command, and keeps the files of a run in a new temporary folder.
- The submission-cli spec states what each platform's users get, names `cli/README.md` as the only list of known differences and allows no other subcommand, hidden ones included.
- The package builds on Linux: swift-crypto stands in for CryptoKit there, and the files that use `URLSession` import FoundationNetworking. The six recorded files are made again with the Python script and committed as `expected.calls`.

The Python script and its Swift port change together.

## Non-Goals

- How far authors are resolved to persons, and whether `--issn` and `--from-file` both stay. Both wait for the maintainer.
- Building the Swift package on Windows, the wrapper that starts it, and the release.

## Impact

- `plugins/research-submission/scripts/title_census.py`, `plugins/research-submission/skills/choose-title/SKILL.md`
- `plugins/research-submission/cli/` (sources, tests, README)
- `plugins/research-submission/tests/`
- `CLAUDE.md` (the platform rule)
- `docs/spectra/specs/choose-title/spec.md`, `docs/spectra/specs/submission-cli/spec.md`
