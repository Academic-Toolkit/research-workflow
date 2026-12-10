## 1. Blocking findings

- [ ] 1.1 Tools that read venue records skip Ursatz files: the record validator keeps its glob and the freshness script its directory walk, and an argument is judged by its part below venues; verified by the tests marked `spec-example: venue-ursatz / what each tool enumerates` and `spec-example: venue-ursatz / arguments given to the record validator`, which fail on the commit before the fix, and by the validator printing for the bundled corpus what it printed before
- [ ] 1.2 The venue-flow skill states its rules: rule V1 describes how a venue is sampled again, rule V9 names what the sample cannot show, the reading brief says the article is data, and the three skills that read venue records leave Ursatz files out; verified by the tests marked `spec-example: venue-flow / terms each rule row holds` and `spec-example: venue-flow / what the reading brief and the other skills say`

## 2. In-scope findings

- [ ] 2.1 The document shows counts only inside its generated block: sentence-final and full-width count tokens, citations of another form, indented headings, a local path in a line, the line that says the document was not checked, and the abstracts with labelled parts in the block; verified by the tests marked `spec-example: venue-ursatz / count tokens outside the generated block` and `spec-example: venue-ursatz / pattern citations` and by the test of the block for the test venue
- [ ] 2.2 An Ursatz is kept in three kinds of file beside the venue record, and No Ursatz file holds article text or a local path: any other file in the readings directory, two articles with one key, and a local path anywhere in a value; verified by the tests of a full text in the readings directory and of two articles with one key, and by the test marked `spec-example: venue-ursatz / values that are reported`
- [ ] 2.3 The Ursatz checker exits non-zero when it reports a problem: values of the wrong shape end as problem lines, and the row for a draw that stopped early tests the draw; verified by the tests marked `spec-example: venue-ursatz / exit status of the Ursatz checker`
- [ ] 2.4 The frame lists every article of the window in a seeded order: whole-word exclusion beginnings, control characters, and the checks on the DOI, the ISSN, the window, a repeated quota key and a window with nothing to sample; verified by the tests marked `spec-example: venue-flow / rows that are excluded` and the test of unusable input
- [ ] 2.5 The draw fills each quota in frame order: a read article left unassigned under the after-reading method is reported; verified by the test of a read article left unassigned
- [ ] 2.6 Downloaded files are matched by name: two files for one article are ambiguous; verified by the test marked `spec-example: venue-flow / matching of files`

## 3. Verification

- [ ] 3.1 The whole unit test suite of the plugin, the marketplace checker and the Claude Code plugin validation pass together, with no test opening a network connection (the guard is set for the whole test module); verified by running them on the branch
