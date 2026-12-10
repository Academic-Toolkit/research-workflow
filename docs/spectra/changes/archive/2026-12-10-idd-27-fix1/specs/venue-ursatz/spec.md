## MODIFIED Requirements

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
