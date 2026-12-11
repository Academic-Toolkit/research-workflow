# choose-title Specification

## Purpose

Defines the choose-title skill of research-submission and its title census script: how the titles a journal has published are read, which items are left out, how each title's form is classified, and what the skill reports when it proposes titles. It exists so that a title is chosen from what the target journal actually publishes, measured by a script, not from general advice.

## Requirements

### Requirement: Non-research items are excluded by a closed list

`title_census.py` SHALL put a title in exactly one exclusion category when it matches that category's rule, case-insensitively, and SHALL count every other non-empty title as research. The categories are exactly these seven; no other title is excluded:

- `correction`: starts with `correction`, `erratum` or `corrigendum`
- `retraction`: starts with `retraction`, `retracted` or `expression of concern`
- `letter`: starts with `letter`, `response to`, `reply to`, `comment on`, `answer to`, `authors' reply` or `authors' response`, or contains `letter to the editor`
- `announcement`: is `announcement`, `announcements` or starts with `call for papers`
- `editorial`: starts with `editorial`
- `in-memoriam`: starts with `in memoriam` or `obituary`
- `untitled`: empty after removing markup and whitespace

#### Scenario: A page with corrections and letters

- **WHEN** the titles of a page are read
- **THEN** each excluded title is counted under its category and the rest are research

##### Example: exclusion categories

| Title | Category |
| --- | --- |
| Correction to: Spinal fusion outcomes | correction |
| Retraction Note: A cohort study | retraction |
| Letter to the editor concerning "Disc height after fusion" | letter |
| Answer to the letter to the editor of A. Author concerning "X" | letter |
| Announcements | announcement |
| In memoriam: a surgeon | in-memoriam |
| (empty) | untitled |
| Lumbar fusion versus decompression: a retrospective cohort study | research |

---
### Requirement: Research titles are classified into a closed list of forms

Each research title SHALL be tested against each of these six forms independently, so that one title can have several forms or none; no other form is reported:

- `colon`: contains `:`
- `design-suffix`: ends with a colon followed by `a` or `an` and a phrase whose last word is `study`, `analysis`, `trial`, `review`, `meta-analysis`, `series`, `cohort`, `survey` or `report`
- `question`: ends with `?`
- `declarative`: is not a question and has a part, other than a design suffix, containing one of the verbs `is`, `are`, `was`, `were`, `does`, `do`, `did`, `improves`, `improve`, `reduces`, `reduce`, `increases`, `increase`, `decreases`, `decrease`, `predicts`, `predict`, `shortens`, `shorten`, `lowers`, `lower`, `outperforms`, `outperform`, `prevents`, `prevent`, `leads to`, `lead to`, `results in`, `result in`, as whole words, case-insensitively; parts are separated by `:` and by a dash surrounded by spaces
- `topic-colon`: the part before the first colon has at most four words and contains neither `versus` nor `vs`
- `versus`: contains `versus`, `vs` or `vs.` as a whole word

#### Scenario: Forms of a few titles

- **WHEN** the titles are classified
- **THEN** each gets exactly the forms its text satisfies

##### Example: forms of research titles

| Title | Forms |
| --- | --- |
| Lumbar fusion versus decompression: a retrospective cohort study | colon, design-suffix, versus |
| Early surgery is associated with a shorter hospital stay | declarative |
| Does age predict fusion? | question |
| Scoliosis: bracing is associated with less curve progression | colon, declarative, topic-colon |
| Sagittal alignment after fusion in older adults | (none) |

---
### Requirement: The census reports counts, quartiles, shares and examples

Given research titles, the script SHALL report the number of items read, the number of distinct DOIs, the research count, the count per exclusion category, the median and the first and third quartiles of the number of words per research title (words are runs of non-whitespace; quartiles by linear interpolation), and for each form its count, its share of research titles as a percentage rounded to one decimal, and up to three example titles. Items with the same DOI SHALL be counted once. `--json` SHALL print the same report as one JSON object; without it the script prints a text report.

#### Scenario: Shares from a fixture page

- **WHEN** the fixture page is read with `--from-file`
- **THEN** the report gives the counts and shares computed from that page

##### Example: report from the fixture page

- **GIVEN** `tests/fixtures/crossref_titles_page.json`, a Crossref works page with 12 items, one of them a duplicate DOI, three excluded titles (a correction, a letter, an announcement)
- **WHEN** `title_census.py --from-file <fixture> --json` runs
- **THEN** `items` is 12, `unique_dois` is 11, `research` is 8, `excluded` is `{"correction": 1, "letter": 1, "announcement": 1}`, and `forms.colon.count` equals the number of the eight research titles that contain a colon

---
### Requirement: Titles containing given words are listed as precedents

With one or more `--like WORD` options, the script SHALL list, after the report, the research titles that contain every given word as a case-insensitive substring, newest first by published date, at most `--examples` of them (default 10), and the number found.

#### Scenario: Precedents for a word

- **WHEN** `--like fusion` is given
- **THEN** only research titles containing that word are listed, newest first

##### Example: like filter

- **GIVEN** the fixture page, whose research titles include two containing `fusion` (published 2025 and 2026)
- **WHEN** `title_census.py --from-file <fixture> --json --like fusion` runs
- **THEN** `like.found` is 2 and `like.titles` lists the 2026 title before the 2025 title

---
### Requirement: Fetching by ISSN pages through every year and caches the pages

With `--issn ISSN` (checked against `^[0-9]{4}-[0-9]{3}[0-9X]$`), the script SHALL fetch `https://api.crossref.org/journals/<ISSN>/works` with `filter=type:journal-article`, `rows=1000`, the fields it uses and cursor paging, without a year filter, pausing at least one second between requests and stopping after `--max-pages` pages (default 50) with a warning that the census is incomplete. Each page SHALL be stored in the cache directory (`$RESEARCH_SUBMISSION_CACHE` or `~/.cache/research-submission`, under `title-census/<ISSN>/`) and a later run with the same ISSN SHALL read the cached pages without fetching unless `--refresh` is given. An ISSN of the wrong shape SHALL stop the script with exit status 2 before any request.

#### Scenario: A second run reads the cache

- **WHEN** a run with the same ISSN finds cached pages
- **THEN** it reads them and makes no request

##### Example: cached pages are read without fetching

- **GIVEN** a cache directory holding one page for ISSN `0000-0000` and a fetch function that fails if called
- **WHEN** the census is built for `0000-0000` without `--refresh`
- **THEN** the page is read and the fetch function is not called

##### Example: malformed ISSN

- **GIVEN** `--issn 12345`
- **WHEN** the script runs
- **THEN** it exits with status 2 and makes no request

---
### Requirement: The skill proposes titles from the census and keeps Akashic optional

`skills/choose-title/SKILL.md` SHALL tell the agent to read the venue record's title rules with submit-to's corpus, run `title_census.py` on the journal, and propose two or three titles, each stating its forms, the share of each form in the journal, the closest published precedent from `--like`, and how it meets the venue's rules. It SHALL state that the shares are for English titles. Writing the records to an Akashic library SHALL be optional, start with a dry run shown to the user, create a venue only for this journal, resolve authors only at the exact tier, and be skipped when the `akashic` command is not available. The plugin README SHALL list the skill and the script.

#### Scenario: The skill text is checked

- **WHEN** the skill file and the README are read
- **THEN** the stated steps and the listing are there

##### Example: stated rules of choose-title

| Checked text | Expected |
| --- | --- |
| SKILL.md frontmatter `name` | `choose-title` |
| SKILL.md | mentions `title_census.py`, `--like`, `dry run`, `exact`, `English` |
| plugin README | a table row starting with `` `choose-title` `` and the line for `title_census.py` |
