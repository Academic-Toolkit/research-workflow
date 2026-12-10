## Why

The research-submission corpus records what a venue announces: length limits, required sections, formatting. It does not record how the articles a venue has published are built: the order of their sections, what each section does, and how the argument moves from paragraph to paragraph. An author who is writing for Biometrika can read that a regular paper has normally fewer than 20 pages, and has to guess the rest from whatever articles they happen to open (issue 27).

This change adds a way to derive that structure from a sample of published articles and to keep it beside the venue record. The result for a venue is called its Ursatz: the structure that the sampled articles of one article type have in common. Every count in it is recomputed from stored readings of the sampled articles, so that a statement such as "15 of 18 regular papers end with a discussion section" can be checked against the articles it counts.

## What Changes

- A new skill, venue-flow, at plugins/research-submission/skills/venue-flow/SKILL.md. For a venue that already has a record, it builds a sampling frame, draws a sample by article type, has the maintainer download the full texts, reads each article at two levels (sections, and the ideas inside each section), and writes the Ursatz of the venue.
- A new record kind beside the venue record, in three parts: a document for people, a sample list for programs, and one reading file per sampled article. The document carries a generated block; every count shown to the reader is inside that block.
- plugins/research-submission/scripts/ursatz_sample.py is new: it lists every article a venue published in a window from Crossref, orders the list from a recorded seed, draws the sample for each article type, and matches downloaded files to sampled articles.
- plugins/research-submission/scripts/ursatz_check.py is new: it validates the sample list and the readings, recomputes every pattern count from the readings, renders the generated block, and reports a document whose block differs from the rendering or that states a count outside the block.
- The labels used at the paragraph level are the nine roles of the flow plugin, with the version of flow they were taken from recorded in the sample list. The function labels of ideas and the kinds of sections are provisional: they are stored with a version in each sample list, and a venue's first run fixes them after a pilot.
- plugins/research-submission/scripts/validate.py, plugins/research-submission/scripts/verify.py and plugins/research-submission/tests/test_validate_contacts.py stop reading Ursatz files as venue records. Today each of them treats every YAML file under the venues directory as a venue record.
- Everything is verified on an invented test venue: stored Crossref rows, invented readings, and a run that ends in a complete Ursatz for that venue.
- The plugin and the marketplace each move to their next minor version (0.11.0 and 0.6.0 when counted from main at commit 963b7a6); the plugin README lists the new skill.

Issue 27 asks for the skill and for the first Ursatz, of Biometrika. This change delivers the format, the scripts and the skill. The Biometrika run is the next change under the same issue, proposed once this one is applied: it waits on the maintainer downloading about 30 full texts, and its tasks depend on a fact that has not been checked yet (the first finding below). The sample the maintainer chose for it is recorded in the design.

Two findings from the investigation shape the design and are stated here so that the scope is not read more broadly than it is:

- Crossref does not say which Biometrika article is a regular paper, a miscellanea or a synthesis paper, and it gives no page range for them (checked on 2026-12-10 for 2025: 93 works, among them a correction notice). The article type therefore has to come from the venue itself, and how Biometrika labels its types has not been verified yet. Verifying it is the first task of the Biometrika run, and this change specifies what the draw does when types cannot be read from the venue's listing.
- The existing plugins/research-submission/scripts/sample_review_times.py cannot be reused for the sample: its Crossref path uses Crossref's own random sampling, which no seed reproduces. The new script lists the whole window and orders it locally.

## Capabilities

### New Capabilities

- `venue-ursatz`: the files that hold the Ursatz of a venue, the labels they may use, how a pattern is defined and counted, what the checker reports, and the generated block of the document
- `venue-flow`: the sampling frame and the draw, the matching of downloaded full texts, the rules the venue-flow skill states, and a run on the test venue that ends in a complete Ursatz

### Modified Capabilities

(none)

## Impact

- Affected specs: new `venue-ursatz`, new `venue-flow`
- Affected code:
  - New:
    - plugins/research-submission/skills/venue-flow/SKILL.md
    - plugins/research-submission/skills/venue-flow/reading-brief.md
    - plugins/research-submission/schema/ursatz.schema.json
    - plugins/research-submission/schema/ursatz-reading.schema.json
    - plugins/research-submission/schema/ursatz-scheme.yaml
    - plugins/research-submission/scripts/ursatz_sample.py
    - plugins/research-submission/scripts/ursatz_check.py
    - plugins/research-submission/scripts/ursatz_core.py
    - plugins/research-submission/scripts/ursatz_readings.py
    - plugins/research-submission/scripts/ursatz_patterns.py
    - plugins/research-submission/scripts/ursatz_render.py
    - plugins/research-submission/scripts/venue_files.py
    - plugins/research-submission/tests/test_ursatz_check.py
    - plugins/research-submission/tests/test_ursatz_sample.py
    - plugins/research-submission/tests/test_venue_flow_skill.py
    - plugins/research-submission/tests/ursatz_support.py
  - Modified:
    - plugins/research-submission/scripts/validate.py
    - plugins/research-submission/scripts/verify.py
    - plugins/research-submission/tests/test_validate_contacts.py
    - plugins/research-submission/README.md
    - plugins/research-submission/.claude-plugin/plugin.json
    - .claude-plugin/marketplace.json
  - Removed: (none)
