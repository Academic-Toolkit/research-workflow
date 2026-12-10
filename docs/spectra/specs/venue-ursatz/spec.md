# venue-ursatz Specification

## Purpose

Defines the files that hold the Ursatz of a venue, that is, the structure that the sampled published articles of one article type have in common: the labels the files use, how a pattern is counted from the readings of the articles, and what the checker and the renderer do. It exists so that every count a reader of the document sees can be recomputed from the readings of the articles it counts.

## Requirements

### Requirement: An Ursatz is kept in three kinds of file beside the venue record

The Ursatz of the venue whose id is `<publisher>/<venue>` SHALL be kept under the `venues` directory of the plugin, beside the venue record `venues/<publisher>/<venue>.yaml`, in these files and no others:

- the document, `venues/<publisher>/<venue>.ursatz.md`;
- the sample list, `venues/<publisher>/<venue>.ursatz.yaml`;
- the readings directory, `venues/<publisher>/<venue>.ursatz/`, which holds the frame `frame.tsv`, one first reading `<key>.yaml` for each article that was read, and a second reading `<key>.second.yaml` for each article that was read twice.

The key of an article is its DOI in lower case with every character other than `a` to `z`, `0` to `9`, `.`, `_` and `-` replaced by `_`. No two articles of a sample list SHALL have the same key. The readings directory SHALL hold nothing but the frame and the readings: the checker reports every other file or directory in it, and a full text is such a file.

An Ursatz is complete when the document exists, no article of the sample list has the status `pending`, the draw of every quota key has ended as the venue-flow specification defines, the scheme of the sample list has the status `fixed`, and the second readings that the requirement on second readings names exist.

#### Scenario: The files of a venue are located from its id

- **WHEN** the checker is given the venue id `test/journal-of-examples` and a root
- **THEN** it reads `venues/test/journal-of-examples.ursatz.yaml`, the readings under `venues/test/journal-of-examples.ursatz/`, and, when it exists, `venues/test/journal-of-examples.ursatz.md`, all under that root

#### Scenario: A reading of an article that is not marked read

- **WHEN** the readings directory holds a first or second reading of an article whose status in the sample list is not `read`
- **THEN** the checker reports the file and the status of the article

#### Scenario: A file in the readings directory that belongs to no article

- **WHEN** the readings directory holds a YAML file whose name is neither the key of an article of the sample list followed by `.yaml` nor such a key followed by `.second.yaml`
- **THEN** the checker reports that file as a problem

##### Example: article keys

| DOI | Key | First reading | Second reading |
| --- | --- | --- | --- |
| `10.1234/example.2025.001` | `10.1234_example.2025.001` | `10.1234_example.2025.001.yaml` | `10.1234_example.2025.001.second.yaml` |
| `10.1234/EX(25)7` | `10.1234_ex_25_7` | `10.1234_ex_25_7.yaml` | `10.1234_ex_25_7.second.yaml` |

---

#### Scenario: A full text in the readings directory

- **WHEN** the readings directory holds a PDF file
- **THEN** the checker reports the file, and `check --complete` exits with status 1

#### Scenario: Two articles with one key

- **WHEN** the sample list holds the DOIs `10.1234/a(b` and `10.1234/a)b`
- **THEN** the checker reports that the two have the same key

---
### Requirement: Tools that read venue records skip Ursatz files

A path is an Ursatz file when its file name ends with `.ursatz.yaml` or when one of its directory components ends with `.ursatz`. Every tool of the plugin that enumerates the YAML files under `venues` as venue records SHALL leave Ursatz files out: the record validator when it is run without arguments, the freshness script, and every test that reads the whole corpus. Leaving Ursatz files out SHALL be the only change to what each of them enumerates: the record validator run without arguments lists what its recursive glob lists (a file whose name begins with a dot is not listed, and a symlinked directory is followed), and the freshness script and the corpus-wide tests list what their recursive directory walk lists. The record validator given an Ursatz file as an argument SHALL print one line that names the file as an Ursatz file, SHALL NOT validate it against the venue schema, and SHALL NOT count it as a failure. A path given as an argument is judged by the part below its last `venues` directory, and by its file name alone when it has no such directory: a directory above `venues` whose name ends with `.ursatz` does not make a file an Ursatz file.

#### Scenario: The record validator is run on a corpus that holds an Ursatz

- **WHEN** the record validator is run without arguments on a root whose `venues` holds one venue record, its sample list and one reading
- **THEN** it validates the venue record only, and its exit status is the one it has for that record alone

##### Example: which paths are Ursatz files

| Path under `venues` | Ursatz file | Read as a venue record |
| --- | --- | --- |
| `test/journal-of-examples.yaml` | no | yes |
| `test/journal-of-examples.ursatz.yaml` | yes | no |
| `test/journal-of-examples.ursatz/10.1234_example.2025.001.yaml` | yes | no |
| `test/journal-of-examples.ursatz/10.1234_example.2025.001.second.yaml` | yes | no |
| `test/ursatz.yaml` | no | yes |
| `test/journal-of-ursatz.yaml` | no | yes |

---

#### Scenario: A checkout under a directory whose name ends with .ursatz

- **WHEN** the record validator is given a venue record whose path has a directory named `work.ursatz` above its `venues` directory
- **THEN** it validates the record, and prints no line that names it as an Ursatz file

##### Example: what each tool enumerates

The `venues` directory holds `test/journal-of-examples.yaml`, `test/.hidden.yaml`, `test/journal-of-examples.ursatz.yaml`, a reading under `test/journal-of-examples.ursatz/`, and `link`, a symbolic link to a directory outside it that holds `linked.yaml`.

| Tool | Lists |
| --- | --- |
| the record validator without arguments | `link/linked.yaml`, `test/journal-of-examples.yaml` |
| the freshness script | `test/.hidden.yaml`, `test/journal-of-examples.yaml` |

##### Example: arguments given to the record validator

| Argument | Ursatz file |
| --- | --- |
| `checkout.ursatz/plugin/venues/test/journal-of-examples.yaml` | no |
| `plugin/venues/test/journal-of-examples.ursatz.yaml` | yes |
| `plugin/venues/test/journal-of-examples.ursatz/10.1234_example.2025.001.yaml` | yes |
| `work.ursatz/rec.yaml` | no |
| `anywhere/rec.ursatz.yaml` | yes |

---
### Requirement: The sample list records how the sample was drawn

The sample list SHALL be a YAML mapping that validates against `schema/ursatz.schema.json` and holds exactly these keys, all required:

- `schema_version`, the integer 1;
- `venue`, the venue id, equal to the id in the venue record beside it;
- `sampled_at`, a date;
- `window`, a mapping with the dates `from` and `until`, where `until` equals `sampled_at`;
- `seed`, an integer;
- `frame`, a mapping with `source` (the string `crossref`), `issn`, `retrieved_at` (a date), `works` (the number of rows of the frame), `excluded` (a mapping from an exclusion reason to a count) and `without_issue` (a count);
- `type_assignment`, a mapping with `method`, one of `listing`, `after-reading` and `none`, and `source`, a string of at most 200 characters that says where the article types were read;
- `quotas`, a mapping from a quota key to a positive integer or the string `all`; which keys it has is defined with the draw, in the venue-flow specification;
- `threshold`, a number greater than 0.5 and at most 1;
- `scheme`, `articles` and `patterns`, described by the other requirements of this specification.

Each entry of `articles` SHALL hold `doi`, `type` and `status`, where `type` is a label and `status` is one of `pending`, `read`, `not-obtained` and `ineligible`. An entry with the status `read` SHALL also hold `read_at` (a date) and `file_sha256` (64 lowercase hexadecimal digits), and its first reading SHALL exist. An entry with the status `ineligible` SHALL hold `note`. `note` is a string of at most 200 characters and is optional otherwise. No two entries SHALL have the same DOI, and every DOI of `articles` SHALL be a row of the frame that is not excluded.

#### Scenario: A sample list that follows the schema

- **WHEN** the checker reads a sample list that holds every required key with a value of the stated form
- **THEN** it reports no problem for the sample list

#### Scenario: An article marked read without a reading

- **WHEN** an entry of `articles` has the status `read` and the readings directory holds no first reading under its key
- **THEN** the checker reports the DOI of that entry as a problem

##### Example: problems in a sample list

| Sample list | Problem reported |
| --- | --- |
| every key present and well formed | none |
| `status: done` on one article | the status is not one of the four |
| `threshold: 0.5` | the threshold is not greater than 0.5 |
| `window.until` one day after `sampled_at` | the window does not end on the sampling date |
| two entries with the DOI `10.1234/example.2025.001` | the DOI appears twice |
| an entry whose DOI is not a row of the frame | the DOI is not in the frame |
| `status: ineligible` without `note` | the note is missing |
| `quotas: {regular: 0}` | the quota is not a positive integer or `all` |

---
### Requirement: Labels come from the scheme of the sample list

The `scheme` of a sample list SHALL hold `version` (a positive integer), `status` (`provisional` or `fixed`), `section_kinds` and `idea_functions` (each a list of distinct labels that contains the label `other`), and `roles` (a mapping with `source` and `values`). A label is a string of lowercase letters, digits and hyphens that begins with a letter.

The plugin SHALL ship a default scheme at `schema/ursatz-scheme.yaml`. Its `roles.values` SHALL be the nine roles of the flow plugin in the order of the flow format document (`question`, `context`, `definition`, `claim`, `support`, `example`, `contrast`, `scope`, `transition`), and its `roles.source` SHALL name the flow plugin and the version the roles were copied from. The `roles` of every sample list SHALL equal the `roles` of the default scheme. `section_kinds` and `idea_functions` belong to the venue: a sample list is free to differ from the default scheme in them.

Every section kind, idea function and role used in a reading or in a pattern SHALL be a label of the scheme of the sample list. A reading SHALL state `scheme_version`, and that number SHALL equal the `version` of the scheme. A section or an idea labelled `other` SHALL carry a `note` of at most 200 characters.

#### Scenario: A reading that uses a label the scheme does not have

- **WHEN** a reading labels a section `numerical` and `section_kinds` of the scheme does not contain `numerical`
- **THEN** the checker reports the reading, the section number and the label

#### Scenario: A reading made under an earlier scheme version

- **WHEN** the scheme has `version: 2` and a reading states `scheme_version: 1`
- **THEN** the checker reports the reading as made under another scheme version

##### Example: scheme problems

| Scheme or reading | Problem reported |
| --- | --- |
| `roles.values` equal to the default scheme | none |
| `roles.values` with `transition` removed | the roles differ from the default scheme |
| `roles.values` in another order | the roles differ from the default scheme |
| `idea_functions` without `other` | `other` is missing |
| `section_kinds: [introduction, Introduction]` | `Introduction` is not a label |
| an idea with `function: other` and no `note` | the note is missing |

---
### Requirement: A reading records the sections and ideas of one article

A reading SHALL be a YAML mapping that validates against `schema/ursatz-reading.schema.json` and holds exactly `doi`, `scheme_version`, `pages`, `quantities`, `sections` and `ideas`.

- `pages` is the number of pages of the file that was read. `quantities` holds the non-negative integers `tables`, `figures` and `references` and the boolean `abstract_structured`.
- `sections` lists the top-level sections of the main text in reading order. The abstract, acknowledgements, the reference list, appendices and supplementary material are not sections. Each section holds `n` (1 for the first section, increasing by 1), `heading` (the heading as printed, at most 120 characters), `kind` and `paragraphs` (the number of text blocks of the section, 0 or more). In a reading the word paragraph means a text block: a paragraph of prose; each paragraph of a remark or an example that is set off with a label; the whole statement of a theorem, lemma, proposition, corollary, definition, assumption or condition that is set off with a label, as one block; a whole proof, as one block; a displayed algorithm, as one block. A table, a figure, a caption, a footnote and a heading are not paragraphs. Text that goes on after a displayed equation without a new indent belongs to the paragraph before the display.
- `ideas` lists the ideas in reading order. An idea is one or more whole consecutive paragraphs of one section that serve one point. Each idea holds `section` (the `n` of a section), `paragraphs` (a pair of the first and the last paragraph number, counted from 1 inside the section), `function` and `roles` (a non-empty list of roles in which no two neighbours are equal). Roles are read sentence by sentence, with a run of the same role written once; a theorem-like statement, a proof or an algorithm has one role as a whole.
- The ideas of a section SHALL cover its paragraphs from 1 to `paragraphs` once each, in order, with no gap and no overlap. A section with 0 paragraphs has no idea.

#### Scenario: Ideas that leave a paragraph out

- **WHEN** a section has `paragraphs: 5` and its ideas cover the paragraphs 1 to 2 and 4 to 5
- **THEN** the checker reports the reading, the section number and the paragraph 3 as not covered

##### Example: coverage of the paragraphs of a section

| `paragraphs` of the section | Paragraph pairs of its ideas, in order | Problem reported |
| --- | --- | --- |
| 5 | `[1, 2]`, `[3, 3]`, `[4, 5]` | none |
| 5 | `[1, 2]`, `[4, 5]` | paragraph 3 is not covered |
| 5 | `[1, 3]`, `[3, 5]` | paragraph 3 is covered twice |
| 5 | `[1, 2]`, `[3, 6]` | paragraph 6 is outside the section |
| 5 | `[3, 5]`, `[1, 2]` | the ideas are out of order |
| 0 | (none) | none |
| 0 | `[1, 1]` | paragraph 1 is outside the section |

##### Example: roles of an idea

| `roles` | Problem reported |
| --- | --- |
| `[context, contrast, claim]` | none |
| `[context, context, claim]` | two neighbouring roles are equal |
| `[]` | the list is empty |

---
### Requirement: A pattern is a test on a sequence of labels

Each entry of `patterns` SHALL hold `id` (unique in the sample list; a capital letter followed by letters, digits or hyphens), `type` (the type of at least one entry of `articles`), `level` (`section`, `idea` or `role`), `test` (`contains`, `order`, `first` or `last`), `values` (a non-empty list of labels of the level) and `statement` (at most 200 characters, with no count token as defined for the document). A pattern of the level `idea` or `role` SHALL hold `section_kind`; a pattern of the level `role` SHALL also hold `idea_function`.

The sequence of an article for a pattern is taken from its first reading:

- level `section`: the kinds of its sections, in order;
- level `idea`: the functions of the ideas of every section of the kind `section_kind`, in order, with a run of equal neighbouring functions written once;
- level `role`: the roles of the first idea that has the function `idea_function` in a section of the kind `section_kind`.

An article passes the test when, for `contains`, every value occurs in its sequence; for `order`, the values occur in its sequence in the given order, not necessarily next to each other; for `first`, the sequence begins with the values; for `last`, the sequence ends with the values.

#### Scenario: The same reading under the four tests

- **WHEN** the section sequence of an article is `introduction`, `method`, `theory`, `simulation`, `discussion`
- **THEN** the article passes `order` with the values `introduction`, `theory`, `discussion`, passes `last` with the value `discussion`, and fails `first` with the value `method`

##### Example: tests on a sequence

The sequence is `introduction`, `method`, `theory`, `simulation`, `discussion`.

| Test | Values | Passes |
| --- | --- | --- |
| `contains` | `simulation`, `introduction` | yes |
| `contains` | `application` | no |
| `order` | `introduction`, `theory`, `discussion` | yes |
| `order` | `theory`, `method` | no |
| `first` | `introduction`, `method` | yes |
| `first` | `method` | no |
| `last` | `discussion` | yes |
| `last` | `simulation`, `discussion` | yes |
| `last` | `theory`, `discussion` | no |

##### Example: the sequence of an article at each level

| Reading | Pattern | Sequence |
| --- | --- | --- |
| sections of the kinds `introduction`, `method`, `method`, `discussion` | level `section` | `introduction`, `method`, `method`, `discussion` |
| section 2 (`method`) with ideas `aim`, `method-decision`; section 3 (`method`) with ideas `method-decision`, `result` | level `idea`, `section_kind: method` | `aim`, `method-decision`, `result` |
| section 1 (`introduction`) with ideas `background` (roles `context`, `contrast`), `gap` (roles `contrast`, `question`), `background` (roles `context`) | level `role`, `section_kind: introduction`, `idea_function: background` | `context`, `contrast` |

---
### Requirement: Pattern counts are recomputed from the readings

The checker and the renderer SHALL compute, for each pattern, the applicable articles, the number that pass and the class of the pattern, from the first readings and from nothing else. No file of an Ursatz SHALL store these numbers outside the generated block of the document.

- An article is applicable to a pattern when its status is `read`, its type equals the type of the pattern, and, for the level `idea`, it has an idea in a section of the kind `section_kind`, or, for the level `role`, it has an idea with the function `idea_function` in a section of the kind `section_kind`.
- `N` is the number of applicable articles and `n` the number of them that pass the test.
- The class of a pattern is `counts-only` when `N` is less than 5; otherwise `common` when `n` divided by `N` is at least the `threshold` of the sample list; otherwise `other`.

#### Scenario: A pattern at the threshold

- **WHEN** the threshold is 0.8 and 16 of the 20 applicable articles pass
- **THEN** the pattern has `n` 16, `N` 20 and the class `common`

##### Example: class of a pattern at threshold 0.8

| `n` | `N` | Class |
| --- | --- | --- |
| 16 | 20 | `common` |
| 15 | 20 | `other` |
| 4 | 5 | `common` |
| 4 | 4 | `counts-only` |
| 0 | 0 | `counts-only` |
| 0 | 7 | `other` |

##### Example: which articles are applicable

| Article | Pattern | Applicable |
| --- | --- | --- |
| `read`, type `regular` | type `regular`, level `section` | yes |
| `read`, type `miscellanea` | type `regular`, level `section` | no |
| `not-obtained`, type `regular` | type `regular`, level `section` | no |
| `read`, type `regular`, no section of the kind `discussion` | type `regular`, level `idea`, `section_kind: discussion` | no |
| `read`, type `regular`, a `discussion` section with 0 paragraphs | type `regular`, level `idea`, `section_kind: discussion` | no |
| `read`, type `regular`, an `introduction` section with no idea of the function `gap` | type `regular`, level `role`, `section_kind: introduction`, `idea_function: gap` | no |

---
### Requirement: The document shows counts only inside its generated block

The document SHALL hold exactly one line `<!-- ursatz:generated:start -->` and, after it, exactly one line `<!-- ursatz:generated:end -->`. The text between the two lines is the generated block. The renderer SHALL print the generated block for a venue to standard output, and two runs on the same files SHALL print the same bytes. The checker SHALL report a document whose generated block differs from what the renderer prints.

The generated block SHALL contain: for each quota key, its quota; for each article type, the number of articles with each status; for each article type, its patterns grouped by class, each with its id, level, `n`, `N`, statement and the keys of the applicable articles that fail the test when there are at most 5 of them, or their number otherwise; for each article type, the median, the smallest and the largest value of pages, sections, tables, figures and references over the articles that were read; for each article type, the number of articles read whose abstract has labelled parts; the number of sections and of ideas labelled `other` in each article type; and the agreement of the second readings.

Outside the generated block the document SHALL NOT contain a count token. A count token is one of:

- two runs of digits joined by a slash or a full-width slash, with or without spaces around it, where the character before the first run and the character after the second run is not a letter, a digit, a slash or a hyphen, the first run does not follow a digit and a dot, and the second run is not followed by a dot and a digit. A dot that ends a sentence does not keep the token from being one;
- a run of digits, with or without a decimal part, followed by a percent sign or a full-width percent sign, with or without a space between them;
- a run of digits, the word `of` or the words `out of`, and a run of digits.

Outside the generated block a pattern is cited as `(pattern <id>)`. A cited id SHALL be the id of a pattern of the sample list. Any other parenthesis that begins with the word `pattern` or `patterns`, in any letter case, SHALL be reported as not being a pattern citation. An Ursatz section is a heading of level 2 or deeper whose text begins with the word `Ursatz`, together with everything up to the next heading of the same or a higher level. A heading that begins with `Ursatz` inside an open Ursatz section does not open another one. A heading is a line with at most three spaces before its number signs. A level-1 heading never opens an Ursatz section, so the title of the document is free to hold the word. A pattern cited inside an Ursatz section SHALL have the class `common`.

A line outside the generated block that holds a local path, as defined for the files of an Ursatz, SHALL be reported. When the sample list, the frame or a reading has a problem, the checker does not compare the generated block or check the citations, and SHALL print one line that says so.

#### Scenario: A document whose block was edited by hand

- **WHEN** the generated block of the document shows `15/20` for a pattern and the renderer prints `16/20` for it
- **THEN** the checker reports that the generated block differs from the rendering

#### Scenario: A count in the prose

- **WHEN** a line outside the generated block reads "most introductions (17/20) open with the state of the literature"
- **THEN** the checker reports the line number and the token `17/20`

##### Example: count tokens outside the generated block

| Text outside the block | Reported |
| --- | --- |
| `17/20 of the regular papers` | `17/20` |
| `17 / 20` | `17 / 20` |
| `85% of the sample` | `85%` |
| `85.5 % of the sample` | `85.5 %` |
| `17 of 20 articles` | `17 of 20` |
| `17 out of 20` | `17 out of 20` |
| `https://doi.org/10.1234/2025.001` | nothing |
| `sampled on 2026-12-15` | nothing |
| `section 2/3 of flow-0.1.3/docs` | `2/3` |
| `(pattern R1)` | nothing |
| `open with the literature in 17/20.` | `17/20` |
| `4/5. Next` | `4/5` |
| `85％ 的文章` | `85％` |
| `17／20 篇` | `17／20` |
| `version 1.2/3.4 of the tool` | nothing |

##### Example: pattern citations

| Citation | Where | Class of the pattern | Reported |
| --- | --- | --- | --- |
| `(pattern R1)` | under `## Ursatz of regular papers` | `common` | nothing |
| `(pattern R4)` | under `## Variants`, in a document whose title is `# Ursatz of the Journal of Examples` | `other` | nothing |
| `(pattern R4)` | under `## The Ursatz in short` | `other` | nothing, because the heading does not begin with `Ursatz` |
| `(pattern R4)` | under `## Variants`, which follows `## Ursatz of regular papers` | `other` | nothing |
| `(pattern R4)` | under `## Ursatz of regular papers` | `other` | R4 is not common |
| `(pattern R4)` | under `## Variants` | `other` | nothing |
| `(pattern S1)` | under `### Synthesis papers`, itself under `## Ursatz` | `counts-only` | S1 is not common |
| `(pattern R4)` | under `### Variants`, after `### Ursatz in detail`, both under `## Ursatz of regular papers` | `other` | R4 is not common |
| `(pattern Z9)` | anywhere outside the block | no such pattern | Z9 is not a pattern |
| `(patterns R2 and R1)` | anywhere outside the block | (not a citation) | it is not a pattern citation |
| `(Pattern R2)` | anywhere outside the block | (not a citation) | it is not a pattern citation |
| `(pattern R2, R1)` | anywhere outside the block | (not a citation) | it is not a pattern citation |
| `(pattern R4)` | under a heading `## Ursatz of regular papers` that has two spaces before it | `other` | R4 is not common |

---

#### Scenario: A count at the end of a sentence

- **WHEN** a line outside the generated block ends with "in 17/20."
- **THEN** the checker reports the token `17/20`

#### Scenario: The document is not checked while another problem stands

- **WHEN** the prose cites a pattern that does not exist and a note of the sample list is a local path
- **THEN** the checker reports the local path and prints a line saying that the generated block and the pattern citations were not checked

---
### Requirement: Second readings are compared with first readings

A second reading SHALL follow the same rules as a first reading and SHALL be used only to report agreement; patterns are counted from first readings. The renderer SHALL report, for each article type, over the articles that have a second reading:

- the number of articles whose two readings do not have the same number of sections, as not comparable;
- over the other articles, the number of sections and the number of them whose `kind` is the same in both readings;
- the number of sections whose `paragraphs` differ between the two readings, as sections whose paragraphs are not comparable;
- over the other sections, the number of paragraphs and the number of them for which the idea that covers the paragraph has the same `function` in both readings;
- over the same sections, the number of ideas that both readings give with the same section and the same pair of paragraphs, and the number of them whose first role is the same in both readings.

The last two numbers are there because the roles are the unit two readers agree on least: in the trial reading of two articles under the final reading brief, two readers gave the same number of paragraphs in all 10 sections and the same function to 69 of 75 paragraphs, while the ideas they cut the same way opened with the same role in 52 of 58 cases and had the same full list of roles in 27 of 58. These figures come from the two articles the brief was revised against, both regular papers, read by readers of one model; they say which unit is weakest, not how well a new article will be read.

In a complete Ursatz, each article type with at least one article of the status `read` SHALL have second readings for a number of its articles equal to the smaller of two numbers: the number of its articles that were read, and the larger of 2 and one fifth of that number rounded up. The articles that need a second reading are not chosen: they are the articles of the type with the status `read` that come last in the order of the frame. A second reading of any other article is allowed and enters the agreement report.

#### Scenario: Two readings that disagree on one paragraph

- **WHEN** both readings of an article have 2 sections with the same kinds and the same numbers of paragraphs, 3 and 2, and the covering ideas have the same function for 4 of the 5 paragraphs
- **THEN** the renderer reports 2 sections compared with 2 in agreement, 5 paragraphs compared with 4 in agreement, and 1 idea with the same paragraphs in both readings

##### Example: second readings a complete Ursatz needs

| Articles read in the type | Second readings needed |
| --- | --- |
| 20 | 4 |
| 10 | 2 |
| 6 | 2 |
| 3 | 2 |
| 1 | 1 |
| 0 | 0 |

##### Example: which articles need a second reading

The type has six articles that were read, a1 to a6 in the order of the frame, so two second readings are needed.

| Second readings present | Reported by `check --complete` |
| --- | --- |
| a5, a6 | nothing |
| a1, a5, a6 | nothing |
| a1, a2 | the second readings of a5 and a6 are missing |
| a6 | the second reading of a5 is missing |

##### Example: what is compared

| First reading | Second reading | Reported |
| --- | --- | --- |
| 5 sections | 6 sections | the article is not comparable |
| section 2 with 4 paragraphs | section 2 with 5 paragraphs | the paragraphs of section 2 are not comparable; its kind is still compared |
| section 1 `introduction` | section 1 `background` | one section compared, none in agreement |

---
### Requirement: No Ursatz file holds article text or a local path

The sample list, the readings and the frame SHALL hold no sentence of an article. The only text of an article they hold is its DOI, its title in the frame, and its section headings in a reading. The schemas SHALL reject any key they do not name, and every free-text value (`note`, `statement`, `source`, `heading`) SHALL be within the length stated for it. A local path is a value that begins with `/`, or that holds, at its beginning or right after a space or one of the characters `"`, `'`, `(`, `=`, `:`, `,` and `;`, one of `/Users/`, `/home/`, `~/` and `file://`, or a letter followed by `:\` or `:/`. No string value of the sample list or of a reading SHALL be a local path, and no line of the document outside the generated block SHALL hold one.

#### Scenario: A reading with a key the schema does not name

- **WHEN** an idea of a reading holds the key `quote`
- **THEN** the checker reports the reading and the key

##### Example: values that are reported

| File and value | Problem reported |
| --- | --- |
| a reading with `heading` of 121 characters | the heading is longer than 120 characters |
| a sample list with `note` of 201 characters | the note is longer than 200 characters |
| a sample list with a `note` that begins with `/Users/` | the value is a local path |
| a sample list with `type_assignment.source` that begins with `~/Downloads` | the value is a local path |
| a sample list with `type_assignment.source: https://example.org/issues` | none |
| a reading with the key `fulltext_path` | the key is not allowed |
| a sample list with the `note` `downloaded to /Users/someone/Downloads/x.pdf` | the value is a local path |
| a sample list with the `note` `see file:///tmp/x.pdf` | the value is a local path |
| a sample list with the `note` `kept on C:/texts` | the value is a local path |
| a sample list with the `note` `the ratio and/or the count` | none |

---
### Requirement: The Ursatz checker exits non-zero when it reports a problem

The checker script SHALL be runnable as `python3 plugins/research-submission/scripts/ursatz_check.py check <venue-id> [--complete] [--root DIR]`, where `DIR` holds `venues` and `schema` and defaults to the plugin directory. It SHALL print each problem on its own line, exit with status 1 when there is at least one problem and with status 0 when there is none. With `--complete` it SHALL also report whatever keeps the Ursatz from being complete. When the sample list of the venue does not exist, is not YAML, or the venue id is not of the form `<publisher>/<venue>`, it SHALL exit with status 2 and print no problem line. A venue record beside the sample list that cannot be read is a problem line, not a reason for status 2. A value of the wrong shape in the sample list (a list or a mapping where a string belongs) SHALL end as problem lines and status 1, never as an uncaught error.

The same script SHALL offer `render <venue-id> [--root DIR]`, which prints the generated block, and `tabulate <venue-id> [--root DIR]`, which prints, for each article type, every distinct section sequence with the number of articles that have it, and, for each section kind, every distinct idea sequence with the number of articles that have it. `render` and `tabulate` SHALL exit with status 1 and print the problems when the sample list or a reading has a problem.

#### Scenario: A venue without problems

- **WHEN** `check` is run on a venue whose sample list, readings and document follow every requirement of this specification
- **THEN** it prints no problem line and exits with status 0

#### Scenario: A venue whose Ursatz is not finished

- **WHEN** `check --complete` is run on a venue that has an article of the status `pending` and no other problem
- **THEN** it prints a line that names the pending article and exits with status 1, while `check` without `--complete` exits with status 0

##### Example: exit status of the Ursatz checker

| Venue | Command | Exit status |
| --- | --- | --- |
| every file follows the requirements, the document exists, nothing pending | `check --complete` | 0 |
| the same, with one article `pending` | `check` | 0 |
| the same, with one article `pending` | `check --complete` | 1 |
| the same, with the scheme status `provisional` | `check --complete` | 1 |
| the same, with a quota of 5, three articles read, none pending and a candidate of the key left | `check --complete` | 1 |
| the same, with a quota of 5, three articles read, none pending and no candidate of the key left | `check --complete` | 0 |
| no document yet, nothing else wrong | `check` | 0 |
| no document yet, nothing else wrong | `check --complete` | 1 |
| a reading that uses an unknown label | `check` | 1 |
| a reading that uses an unknown label | `render` | 1 |
| no sample list for the venue id | `check` | 2 |
| a sample list that is not YAML | `check` | 2 |
| the venue id `journal-of-examples` | `check` | 2 |
| a sample list whose first article has a list as its DOI | `check` | 1 |
| a sample list whose first pattern has a mapping as its type | `check` | 1 |
