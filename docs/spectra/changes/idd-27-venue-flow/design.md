## Context

The research-submission plugin keeps one YAML record per venue with what the venue announces, each field tied to a source snapshot. Issue 27 asks for the other half: what the articles a venue published look like, at the level of sections and at the level of paragraphs, starting with Biometrika.

The maintainer settled six points on 2026-12-10 (issue 27, Decision comment):

| Point | Decision |
| --- | --- |
| Name | The skill is venue-flow; the result is called the Ursatz of the venue; the document is named after the venue with the ending .ursatz.md |
| Place | Separate files beside the venue record: a document for people and a machine-readable sample list. The venue record and its schema are not touched |
| Full texts | The maintainer downloads them in bulk; the procedure only reads local files. Full texts do not enter the repository |
| Sample | Biometrika, last three years: 20 regular papers, 10 miscellanea, every synthesis paper; each type summarised on its own |
| Paragraph labels | The nine roles of the flow plugin for each step; a function label for each idea, starting from the seven listed in issue 27 and revised after Biometrika |
| Relation to flow | Borrow the vocabulary only; do not store the result as a flow directory |

The comparison of a manuscript with an Ursatz was moved to issue 34. Issue 27 covers the skill and the first Ursatz, of Biometrika; this change is the first of two under it (see the decision on two changes).

This design was written against the main branch at commit 963b7a6, where the plugin is at version 0.10.0 and the marketplace at 0.5.0. Two venue branches and one branch for another plugin are open and have not been merged; the version numbers below are therefore stated relative to main at the time of apply.

What the investigation found (2026-12-10):

- Three places read every YAML file under the venues directory as a venue record: the record validator when run without arguments, the freshness script, and two tests in plugins/research-submission/tests/test_validate_contacts.py. A YAML sample list beside a record would be validated as a record and fail.
- Crossref returned 93 journal articles for Biometrika in 2025. No row had a page range or an article type, every row had a volume and an issue, the licence field told open access from standard licences, and one row was a correction notice.
- The Crossref path of plugins/research-submission/scripts/sample_review_times.py uses Crossref's random sampling; its seed option applies to another source only. A draw that a recorded seed reproduces needs the whole window listed first.
- The four Oxford Academic pages of the Biometrika record are read through the maintainer's browser, because the publisher answers scripted requests with a challenge page. Issue listings are on the same site.
- The format document of flow 0.1.3 names nine roles and lets a flow come only from a manuscript or from the author's plan. A summary over many articles is neither.
- No existing spec or test fixes the plugin version, so adding a skill changes no existing requirement.

The following are choices of this design, not decisions the maintainer made. Each is marked again where it is decided, and each can be changed before apply:

- per-article reading files in a directory beside the sample list;
- patterns as tests on label sequences, and counts that only the renderer writes;
- the default lists of section kinds and idea functions, and the pilot that fixes them;
- the threshold 0.8 and the minimum of 5 applicable articles for a pattern to count as common;
- second readings and the agreement table;
- the quantities recorded for each article (pages, tables, figures, references, whether the abstract is structured);
- the fallback when article types cannot be read from the venue's listing, including the quota of 30 proposed for Biometrika in that case;
- splitting issue 27 into two changes;
- dropping the second evidence tier (section headings without the body) that the Decision comment listed as a default.

## Goals / Non-Goals

**Goals:**

- A venue's Ursatz can be produced by one skill and is kept in files a later tool can read without reading the document.
- Every count in the document is recomputed from stored readings by a script, and the document cannot state a count the script did not print.
- The sample can be drawn again: the frame is stored, its order follows from the recorded seed, and the checker reports an article that was not the next candidate.
- A run on an invented test venue goes from stored Crossref rows to a complete Ursatz with no network and no real article.
- The existing tools and tests of the plugin behave as before with the new files present.

**Non-Goals:**

- Comparing the flow of a manuscript with an Ursatz and listing deviations (issue 34).
- Writing an Ursatz as a flow directory, or feeding it to the skills of the flow plugin.
- Refreshing or re-sampling an Ursatz that is complete. The skill resumes an unfinished one and stops at a finished one.
- The Ursatz of Biometrika or of any other real venue. No file is added for a real venue in this change; the Biometrika run is the next change under issue 27.
- Evidence from section headings alone, for an article whose body was not obtained. With the maintainer downloading every sampled article this tier would stay empty; an article without a file is recorded as not obtained and replaced by the next candidate. The tier returns when a venue needs it.
- Word counts, and an automatic comparison of the quantities with the limits in the venue record. The record shapes for limits differ between venues; the prose compares them by hand.
- Chance-corrected agreement between readings. The block reports raw agreement with its counts.
- Checking that the statement of a pattern says what its test tests. The statement is a gloss for the reader and is reviewed by a person.
- Changing plugins/research-submission/scripts/sample_review_times.py.

## Decisions

### Readings are stored per article

Each article that is read gets one YAML file in a readings directory beside the sample list, named by a key made from its DOI; a second reading gets the same name with the ending .second.yaml. The sample list holds the settings, the articles with their status, and the patterns.

Why: the maintainer chose a document plus a sample list. A sample list alone cannot support "every description points back to the sample", because the evidence behind a count is what each article looked like. One file per article keeps a reading small enough to review, lets readers work on separate files, and keeps a second reading apart from the first. This extends the maintainer's choice and is marked as such.

Alternatives: everything in one YAML file (several thousand lines for 30 articles, and every reader edits the same file); counts with hand-listed supporting DOIs and no readings (a count could not be checked against anything).

### Patterns are sequence tests

A pattern names a level (section, idea or role), a scope, one of four tests (contains, order, first, last) and a list of labels. Each article yields one sequence of labels for the pattern, and passes or fails. The applicable articles, the number that pass and the class of the pattern follow from the readings.

Why: four tests on a sequence are enough to say "ends with a discussion", "the introduction moves from background to gap to aim", "an aim paragraph opens with a claim", and they are a few lines of code each. A richer pattern language is not designed before the first document exists, for the reason the maintainer gave for deferring the comparison.

Alternatives: free-text patterns with hand-counted support (not checkable); a query language over readings (more than the first document needs).

### Counts are rendered, not written

The document has one generated block. A script prints the block from the sample list and the readings; the checker compares the block in the document with the script's output byte for byte, and reports a count token anywhere else in the document. The prose cites patterns by id.

Why: a count typed into prose can be wrong without anything noticing. With one place where counts live and one program that writes them, a wrong count needs a wrong reading, and readings are stored.

Alternatives: let the skill write counts and have the checker parse them back out of prose (the parser would define an informal format and miss what it does not recognise).

### Labels are versioned in the sample list

Section kinds and idea functions are lists in the scheme of each sample list, with a version and a status. A reading states the scheme version it was made under. The plugin ships a default scheme: section kinds introduction, background, method, theory, simulation, application, results, discussion, other; idea functions background, gap, aim, method-decision, result, interpretation, limitation, other. A run starts from the default, reads the first two articles of each quota key as a pilot, proposes changes, and fixes the scheme once the maintainer confirms it; pilot readings made under an earlier version are redone.

Why: the maintainer said the seven function labels are a starting point to revise after Biometrika, and they were written with empirical articles in mind. A closed list in the JSON Schema would be broken by this change's own first run. The label `other` with a required note records what the lists miss, which is the input for revising them.

Alternatives: a fixed list in the schema (breaks on revision); free labels (counts across articles would not line up).

### Borrow the flow roles, not the flow format

The roles of the default scheme are the nine roles of flow, copied with the version they came from (0.1.3), and every sample list must carry exactly those. The files of an Ursatz are not a flow: no FLOW.md, no sources file, no positions.

Why: the same nine words on both sides let a later comparison line a manuscript's flow up with an Ursatz. The flow format guarantees that a flow keeps every claim of its base text and takes its sources from a manuscript or the author's plan; a summary over 30 articles has no base text, so writing it as a flow would make the flow tools report it. Roles are fixed across venues because they are the shared vocabulary; kinds and functions are not, because they describe the venue.

Alternatives: read the roles from the installed flow plugin at run time (one plugin has no stable path to another plugin's files, and a test could not rely on it); store the Ursatz as a flow directory (rejected by the maintainer).

### Frame order from a hash of seed and DOI

The frame is every journal article Crossref lists for the ISSN in the window, stored as a TSV file. The order of a row is the rank of the SHA-256 digest of the seed, a colon and the lowercase DOI. The draw takes candidates in that order; a replacement for an article that could not be obtained is the next candidate.

Why: Crossref's random sampling cannot be repeated, and the order produced by a language's shuffle depends on the language and its version. A hash order can be recomputed anywhere, so the checker verifies both the stored order and that the sampled articles are the first candidates. The frame is stored because Crossref's answer to the same query changes as articles are published.

Alternatives: Crossref's sample parameter (not reproducible); a seeded shuffle (tied to one implementation).

### Article types come from the venue or are observed

Three methods, recorded in the sample list. With listing, every frame row gets its type from the venue's own listing of its articles before the draw, and quotas are per type. With after-reading, the frame has no types, there is one quota for all articles, and an article's type is what its first page states. With none, the venue has one kind of article. A type is never inferred from a title or a length.

Why: Crossref gives no type for Biometrika, and the quotas the maintainer chose are per type. Whether Biometrika's issue listing separates regular papers, miscellanea and synthesis papers has not been looked at; the Biometrika run starts by looking. If the listing does not separate them, that run falls back to after-reading, and the document says that the per-type quotas were not met. "Every synthesis paper" needs every frame row typed, which only the listing method gives.

Alternatives: infer miscellanea from page counts (Crossref has none, and a short regular paper would be miscounted); require listing and stop otherwise (the first Ursatz would then depend on a fact not yet checked).

### Full texts stay outside the repository

The draw prints a download list with the expected file name for each article. The maintainer downloads the files into a directory outside the repository. The match command pairs files with frame rows by file name, prints the file's SHA-256, and never prints or stores the directory. Readings hold labels, numbers and headings; the schemas reject unknown keys and cap free-text lengths; the checker reports a value that looks like a local path.

Why: the full texts are under the publisher's copyright and the repository is public. The SHA-256 ties a reading to the file it was made from without holding the file.

Alternatives: match by reading the DOI out of each PDF (needs a PDF text extractor the plugin does not depend on); let the skill fetch the files (rejected by the maintainer, and the publisher answers scripts with a challenge page).

### Ursatz files are skipped by suffix

A path is an Ursatz file when its name ends with .ursatz.yaml or one of its directories ends with .ursatz. The record validator, the freshness script and the corpus-wide tests leave such paths out.

Why: the maintainer chose files beside the record, and a YAML sample list is the form the corpus already uses. The alternative that needs no filter is a JSON sample list; it was not taken because multi-line notes and hand review are easier in YAML and the filter is one predicate used in three places.

### Second readings measure agreement

In a complete Ursatz, each article type has a second reading for a fifth of its articles, at least two. The block reports agreement on section kinds, on the function of the idea that covers each paragraph, and on the first role of the ideas both readings cut the same way. Which articles is not a choice: they are the read articles of the type that come last in frame order, which also keeps them away from the pilot articles at the front. A second reader does not see the first reading. The block reports how often the two readings agree on section kinds and on the function of the idea that covers each paragraph, and how much could not be compared. Counts always come from first readings.

Why: every count rests on one reader's labels. Without a second reading the document cannot say how far those labels can be trusted. Paragraph-level agreement needs a unit both readers share, which is why an idea is defined as whole paragraphs.

Alternatives: none (the document would give counts with no indication of their reliability); two full readings of every article (twice the reading for little more information).

### Two changes: the tools first, then the Biometrika run

This change holds the format, the scripts and the skill, verified on an invented venue. The Biometrika run is proposed as the next change under issue 27, after this one is applied.

Why: together they come to about 26 tasks, and the two halves are different kinds of work. The first is code that tests can verify and one implementer can finish. The second produces data, waits on the maintainer downloading about 30 full texts, runs over several sessions, and its tasks depend on how Biometrika labels its article types, which is not known yet. Proposing it after this change is applied means its tasks are written with that fact in hand and with the scripts available to look at the frame.

What the second change starts from, so that nothing the maintainer decided is lost:

| Item | Value |
| --- | --- |
| Venue | `biometrika-trust/biometrika` |
| Window | the 36 calendar months before the sampling date |
| Quotas when types come from the listing | regular 20, miscellanea 10, synthesis all |
| Quota when they do not (a default of this design) | any 30 |
| First task | look at the issue listing in the maintainer's browser and record the type assignment method |
| Acceptance | the complete check passes for Biometrika in the repository |

The cost of splitting: the skill's prose is exercised for the first time in the second change, so the first change verifies the scripts and the stated rules, and the second verifies that the rules are enough to run by. A fault found then is fixed in the second change.

Alternatives: one change of about 26 tasks that stays open until the downloads and the readings are done (its code could not be reviewed and merged before then).

## Implementation Contract

**Files of an Ursatz.** For a venue id made of a publisher and a venue name: the document, the sample list and the readings directory, at the paths the venue-ursatz specification gives. The readings directory holds the frame and the readings. Nothing else is written under the venues directory.

**Sample list.** A YAML mapping with the keys schema_version, venue, sampled_at, window, seed, frame, type_assignment, quotas, threshold, scheme, articles, patterns. Article status is one of pending, read, not-obtained, ineligible. The JSON Schema for it and for a reading reject unknown keys.

**Reading.** A YAML mapping with doi, scheme_version, pages, quantities, sections, ideas. Sections are the top-level sections of the main text; ideas are runs of whole paragraphs that cover each section's paragraphs exactly once.

**Commands.** All take a venue id and an optional root that defaults to the plugin directory.

| Command | Does | Exit status |
| --- | --- | --- |
| ursatz_sample.py frame | builds the frame from Crossref and writes it together with the initial sample list (settings, counts of the frame, default scheme, no articles, no patterns); refuses to overwrite either | 0 written; 2 a file exists, no ISSN, Crossref unreadable, method and quota keys do not go together |
| ursatz_sample.py draw | extends the articles of each quota key in frame order; prints the download list and any shortfall | 0; 1 untyped rows under listing; 2 unreadable input |
| ursatz_sample.py match | pairs PDF files with frame rows by name; prints matched, ambiguous, unmatched, missing | 0; 2 directory inside the root or absent |
| ursatz_check.py check | reports every problem, one per line; with the complete option also what keeps the Ursatz from being complete | 0 none; 1 problems; 2 no sample list, not YAML, malformed venue id |
| ursatz_check.py render | prints the generated block | 0; 1 problems in the inputs |
| ursatz_check.py tabulate | prints the distinct section sequences and idea sequences with their counts | 0; 1 problems in the inputs |

**What the skill edits by hand.** After the frame command has written the sample list, the skill changes it directly: the type column of the frame under the listing method, the status, type, reading date and file digest of an article, the scheme when it is revised and fixed, and the patterns. The draw command only adds articles. Every such edit is covered by the checker.

**Network.** Only the frame command uses the network, and only Crossref's works listing for one ISSN. The function that fetches a page of results is a parameter of the frame builder, so tests pass a function that returns stored rows; no test uses the network.

**Existing tools.** The record validator without arguments, the freshness script and the corpus-wide tests enumerate the same venue records as before when Ursatz files are present. The record validator given an Ursatz file prints one line naming it and does not fail.

**Skill.** The skill file states the ten rules V1 to V10 of the venue-flow specification in one table. It is listed in the plugin README. The plugin and the marketplace each move to the next minor version after the one main holds when the change is applied (0.11.0 and 0.6.0 if main is still at 963b7a6), the two places that state the plugin version agree, and the marketplace description gives the new number of skills.

**Acceptance.**

- The unit tests of the plugin pass, including the new ones, each new test carrying a spec-example marker that names the requirement and the example it covers.
- The marketplace checker and the Claude Code plugin validation pass on the repository.
- The run on the test venue ends with the complete check exiting with status 0, and gives identical files when repeated with the same seed.
- The record validator without arguments reports for the corpus what it reported before the change.

**In scope:** the two scripts and the four modules they share (core, readings, patterns, render), the function that tells venue records from Ursatz files, the two schemas, the default scheme, the skill, the three enumerating places, the README row, the two version numbers, and the invented fixtures.

**Out of scope:** any file for a real venue (the Biometrika run is the next change), the venue schema, every existing venue record, the other skills, the other three plugins, the flow and propositions plugins, issue 34.

**Fixtures.** Every fixture is invented: DOIs under the prefix 10.1234, a venue called journal-of-examples under the publisher test, headings such as "Introduction". No fixture is taken from a real article.

## Risks / Trade-offs

- [How Biometrika labels its article types is not verified] → This change specifies all three methods, so the scripts do not depend on the answer. The Biometrika run's first task looks at the issue listing in the maintainer's browser and records the method, and the document's limits section says which was used.
- [One reader's labels decide every count] → Second readings for a fifth of each type, an agreement table in the block, a scheme fixed after a pilot, and stored readings that anyone can compare with the article.
- [The units of a reading (top-level sections, prose paragraphs, ideas made of whole paragraphs, runs of roles) were fixed without reading a real article, and this change verifies them on invented fixtures only] → The first task is a trial reading of two real full texts the maintainer supplies, read twice each, with nothing committed. If a unit cannot be recorded as specified, the reading requirement is revised before its tests are written. The pilot of a real run revises labels, not units, so this is the one place the units are tried before the Biometrika run.
- [The trial reading (task 0.1, two Biometrika articles, two readers each) changed the units] → Under the first definition, which left theorem-like blocks and remarks out of the paragraph count, the two readers of one article counted 13 and 8 paragraphs in its theory section, because a remark has no end mark, and all four readers reported that the results of a theory section were then in no idea. The definition now counts every text block: each paragraph of a remark or an example, and a theorem-like statement or a proof as one block. Roles are read sentence by sentence, and the agreement report shows how far two readers agree on them, because they agreed least there. Three rounds were read, two readers per article each time: under the final brief the readers gave the same paragraph count in all 10 sections (9 of 10 in the first round), the same section kind in 10 of 10, the same function to 69 of 75 paragraphs, the same first role in 52 of 58 ideas they cut the same way, and the same full list of roles in 27 of 58. The first round's 39 of 40 on functions covered prose only; the later rounds also label theorem-like blocks and remarks. One sentence of the brief (what a paragraph ends on) was added after the last round and has not been read against. These figures are in-sample: the brief was revised three times against the same two articles, both regular papers, and every reader was the same model. The first reading of articles the brief has not seen is the pilot of the Biometrika run.
- [Two readers count the paragraphs of a section differently, because displays and page breaks split paragraphs in a PDF] → Such sections are reported as not comparable and counted, so the agreement figure is not inflated by dropping them silently.
- [The label lists were written before any Biometrika article was read] → They are provisional until the pilot; `other` with a note records what does not fit.
- [The exclusion by title misses a notice or drops a research article] → The frame keeps every row with its exclusion reason, so a wrong exclusion is visible; a notice that gets through is marked ineligible when it is read and replaced by the next candidate.
- [Crossref's listing for the window is incomplete or changes] → The frame is stored with its retrieval date and row count; the Ursatz describes that frame.
- [The count-token rule catches three written forms, the third of them only in English, and not a count spelled in words or written in another language] → It is a guard against the common slip, not a proof; the skill rule V8 says the prose states no count. If the prose of a document is written in Traditional Chinese, the first two forms still apply and the third does not.
- [The roles of a later flow version differ] → The roles are pinned to the version they were copied from; changing them is a change of the default scheme and of every sample list, made on purpose.
- [A run takes several sessions and waits on the maintainer's download] → Article statuses make a run resumable; the Biometrika run is its own change so that this one does not wait on it.
- [The skill's prose is not exercised by a real run in this change] → The test venue run uses the commands in the skill's order; the first real run is the next change and fixes what it finds.
- [A real run reads about 35 full articles and 8 second readings] → Each article is read in its own context with only the file, the scheme and the brief; which model reads is left to the session.
- [Section headings and titles are text from the articles] → They are short bibliographic facts; no sentence of an article is stored, and the schemas have no field that could hold one.

## Migration Plan

Nothing existing changes shape. The suffix filter is added to the three enumerating places first, with its tests, so that Ursatz files can appear without breaking them. Rollback is removing the Ursatz files and the new scripts; the filter can stay.

## Open Questions

- Does Biometrika's issue listing separate regular papers, miscellanea and synthesis papers? Answered by the first task of the Biometrika run, in the next change.
- How many synthesis papers were published in the window? If fewer than five, their patterns are shown as counts only.
- Which language the prose of a document is written in. The venue records carry their notes in Traditional Chinese and the generated block is in English; the default is prose in Traditional Chinese with English pattern statements, unless the maintainer says otherwise before the document is written.
- Whether 0.8 and 5 are the right threshold and minimum. Both are values in the sample list or one constant, and the first document will show whether they separate the patterns usefully.
