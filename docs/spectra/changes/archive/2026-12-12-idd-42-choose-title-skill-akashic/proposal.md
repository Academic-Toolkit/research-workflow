## Why

Choosing a manuscript title from general advice goes wrong because journals differ: what is common in one journal is rare in another. On 2026-12-12 a title proposed without looking turned out to combine two forms that together appear in few of the target journal's titles; reading every title the journal had published showed this and gave a form with published precedents. Issue #42 asks for a skill that repeats that procedure: read all the titles the target journal has published, measure how they are written with a script, and propose titles from that, optionally saving the bibliographic records into an Akashic library.

## What Changes

- New script `plugins/research-submission/scripts/title_census.py`: reads Crossref works pages from files (`--from-file`) or fetches every year of a journal by ISSN (`--issn`, cursor paging with a page limit and a pause between requests, pages cached per ISSN, `--refresh` to fetch again); excludes non-research items by a closed list of categories; classifies each research title into a closed list of forms; reports word-count quartiles, the share and example titles of each form, and with `--like` the published titles that contain given words.
- New skill `choose-title`: reads the venue record's title rules, runs the script, and proposes two or three titles, each with its form, the share of that form in the journal, the closest published precedent and how it meets the rules; optionally writes the records to Akashic (dry run first, venue only for this journal, author resolution only at the exact tier), skipping that step when Akashic is not installed.
- The plugin README lists the skill and the script; version 0.10.0 → 0.11.0 in `plugin.json` and the marketplace entry.
- Offline tests with a fixture page.

## Non-Goals

- No title written by the script: it measures, the skill proposes.
- No classification of non-English titles; the skill says the shares are for English titles.
- No change to `venue_topic_scan.py`, `choose-venue` or `submit-to`.
- No dependency of research-submission on Akashic.

ASSUMPTION: the script both fetches by ISSN and reads saved pages (choice default recorded on #42), so a run that must fetch through a browser can save the pages and pass them with `--from-file`.

## Capabilities

### New Capabilities

- `choose-title`: the title census script (inputs, exclusion and form categories, output) and the choose-title skill.

### Modified Capabilities

(none)

## Impact

- Affected specs: new `choose-title`
- Affected code:
  - New: plugins/research-submission/scripts/title_census.py
  - New: plugins/research-submission/skills/choose-title/SKILL.md
  - New: plugins/research-submission/tests/test_title_census.py
  - New: plugins/research-submission/tests/fixtures/crossref_titles_page.json
  - Modified: plugins/research-submission/README.md
  - Modified: plugins/research-submission/.claude-plugin/plugin.json
  - Modified: .claude-plugin/marketplace.json
