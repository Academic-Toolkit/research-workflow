## Problem

The first verification round of issue 42 found four blocking and eleven in-scope defects in the choose-title change:

- The issue requires every fetch to go through safari-browser and never call an API directly. The census script called the Crossref API with `urllib`, and the skill made that the default; the browser was only a fallback.
- The request selected only DOI, title, dates and type. The pages had no authors and no journal name, so the Akashic step (build `create-entry` JSON, create the venue, resolve authors) could not be carried out.
- Pages were cached one at a time with no sign of completeness. After a stop at the page limit or a failed page, a later run read the partial cache as the whole journal without warning, and `--refresh` deleted the old cache before the new fetch succeeded.
- Reading the titles from an Akashic store that already holds the journal, an Expected line of the issue, was not implemented.
- The exclusion rules removed research titles that start with "Correction of" or "Letter fluency" and kept publisher corrections, notices of retraction and issue information. The declarative form matched nouns and adjectives at the start of a title ("Lower back pain", "Increase in incidence"), and a question followed by a subtitle was not a question. Markup stripping removed text such as "<65 years versus >65 years". A next-cursor of an unexpected shape ended paging silently. The ISSN check accepted a trailing newline, and malformed items raised a traceback.
- The skill's Akashic step named no flags: as written, `resolve-people --apply` applies every tier across the whole store, `create-entry` creates a duplicate for a DOI already in the store, `bootstrap-venues` cannot isolate one journal, and the writes are refused without `--library` or `--yes`. Two writes had no consent gate, and the step did not say "do not push".

## Root Cause

The first change took the direct Crossref call as an unattended default for the open choice between `--issn` and `--from-file`, against the issue's explicit "always through safari-browser". Paging, completeness and the Akashic write were designed around that call, so all three broke together. The exclusion and verb rules were written from the titles of one journal.

## Proposed Solution

- The script makes no network request. `--issn` reads the pages saved through safari-browser from the cache folder; `--next-url` prints the URL of the next page and the file to save it as. Pages are requested without `select`, so they carry authors and the journal name.
- A census is complete only when the last saved page has fewer than 1000 items. A missing, incomplete or broken page sequence stops the script with exit status 3 unless `--allow-incomplete` is given; the report states whether it is complete. The script never deletes or overwrites a page.
- `--from-akashic` reads the JSON of `akashic query --journal <name> --json`.
- `--entries` writes `create-entry` JSON for the items whose DOI is not in the `--skip-dois` file, so the dry-run output of `create-entry` can be passed back to drop the DOIs already in the store.
- The exclusion and form rules are tightened as listed in the spec; markup is removed only as tags and entities are unescaped; the ISSN is checked as a whole string; a malformed item stops the script with exit status 1.
- The skill states Safari-only fetching, reading the store first, the exact `akashic` flags, consent before every write, no push, fetched titles as data, shares of all research titles, and a precedent chosen by design and comparison. The root README lists the skill.

## Non-Goals

- Pointing submit-to, choose-venue and case-report at choose-title for title questions (filed as a follow-up).
- Creating person records for authors the store does not have; only exact-tier resolution to existing persons is done.

## Impact

- `plugins/research-submission/scripts/title_census.py`
- `plugins/research-submission/tests/test_title_census.py`, `tests/fixtures/`
- `plugins/research-submission/skills/choose-title/SKILL.md`
- `README.md` (root)
- `docs/spectra/specs/choose-title/spec.md` (through this change)
