# manuscript-create Specification

## Purpose

Defines the `manuscript-create` skill of the `research-manuscript` plugin and the program it runs: how the materials of a study become one APA 7 manuscript whose Word file and PDF come from the same source, and how the two files are checked. It exists so that a manuscript cannot differ between its files, carry numbers copied by hand without notice, or look finished where no material exists.

## Requirements

### Requirement: The skill is named manuscript-create and says where its work ends

The skill file at plugins/research-manuscript/skills/manuscript-create/SKILL.md SHALL carry front matter whose `name` is `manuscript-create`. Its `description` SHALL name APA, Word and PDF, SHALL send questions about the rules of a journal to `submit-to`, and SHALL state that the skill does not submit.

#### Scenario: A user asks for the results of a study to be written up in APA style

- **WHEN** the analysis is done and the user asks for an APA manuscript
- **THEN** the description of the skill covers the request and names the skill that covers the rules of a journal

##### Example: Front matter

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| name | manuscript-create | the `name` field |
| style | APA | the `description` field |
| files | Word 與 PDF | the `description` field |
| other skill | 期刊的規定由 submit-to 查 | the `description` field |
| limit | 不代為投稿 | the `description` field |

---
### Requirement: The work has eight steps and starts with the tools

The skill SHALL lay out the work as eight steps, each under a second-level heading that starts with `## Step` followed by the step number and a full-width colon. Step 1 SHALL check the tools, the biblatex-apa style among them, and that the skill with the text rules of APA, `che-axiom-systems:apa7-style`, can be loaded, and the skill SHALL direct the reader to stop when one is missing instead of using another method. Submission SHALL be left to the authors.

#### Scenario: A tool is missing

- **WHEN** the check of step 1 reports a missing tool or a missing biblatex-apa
- **THEN** the work stops and the user is told which tool is missing and where it comes from

##### Example: Eight steps

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| steps | ## Step 1： to ## Step 8： | second-level headings, in order |
| text rules | che-axiom-systems:apa7-style | the block of step 1 |
| missing tool | 就停下來 | the block of step 1 |
| no substitute | 不用別的方法代替 | the block of step 1 |
| submission | 送出由作者本人做 | the block of step 8 |

---
### Requirement: A section without material is not written as if it were finished

The skill SHALL allow three cases for a section and no other: written text where material exists, an outline where it does not, and an open item addressed to a person where only that person knows the content. The program SHALL print open items so that they can be told from the text, SHALL list each of them with its file and line, and SHALL fail the check before submission while one remains, or while the title or the running head is still the one of the template. In the template, every printed line that is neither the title nor a heading SHALL be an open item.

#### Scenario: Only one person knows how the participants were recruited

- **WHEN** the source holds an open item addressed to that person
- **THEN** both files show the item with the name, and the build lists it with its file and line

##### Example: Three cases

| Source | Printed |
| --- | --- |
| a paragraph of text | the text |
| `::: outline` with one point per line | `[Outline: …]`, one paragraph for each point |
| `::: blank B. Sample` | `[B. Sample to write: …]` |
| `::: todo A. Example` | `[A. Example to do: …]` |
| the title and the running head of the template | as they are; the check before submission fails |
| the authors and their departments in the template | `[the first author to do: …]` |

---
### Requirement: Numbers, tables and figures come from the analysis

The program SHALL replace `{{name}}` by the value of that name in the `values` folder and `{{ref:name}}` by the label of the table or figure of that name. A value SHALL be printed as it stands, so that a star of significance stays a star. Labels SHALL follow the order of appearance. A name that does not exist SHALL stop the program with the file and the line. The check SHALL list every number that was typed with digits in the text, the title of the manuscript, a heading, or the title or note of a table or figure. The template SHALL hold R functions that write values, tables and figures, writing a value SHALL keep the values already written, whatever the locale of the R session, and a table that would lose cells or row names SHALL stop.

#### Scenario: A value was renamed in the analysis

- **WHEN** the text asks for a value that no file in `values` holds
- **THEN** the program stops and names the file, the line and the value

##### Example: Values and labels

| Source | Result |
| --- | --- |
| `{{N}} adults` where N is 120 | 120 adults |
| `{{ref:recall}}` for the first table | Table 1 |
| `{{ref:items}}` for a table marked as supplement | Table S1 |
| `{{A}} for boys and {{B}} for girls` where A is `1.30*` and B is `0.80**` | 1.30* for boys and 0.80** for girls, no italics |
| `{{Nope}} adults` on line 1 of sections/body.md | stops with `sections/body.md:1` and `Nope` |
| `*p* = .023` typed in the text | the check lists `.023` |

##### Example: R functions

| Call | Result |
| --- | --- |
| `write_value("B", -0.12)`, then `write_value("N", 412)`, each in its own R session with the C locale | the file holds both values, and the minus sign is U+2212 |
| `write_table` with a data frame that mixes text and numbers | the numbers carry no padding spaces |
| `write_table` with the number 100000 | 100000, not 1e+05 |
| `write_table` with four columns and two headings | stops |

---
### Requirement: Markup the program does not know stops it

The program SHALL give a meaning only to the markup listed in the skill. The Markdown, HTML and LaTeX markup of the Example, words after a directive that takes none, and text beside a comment SHALL stop it with the file and the line, so that a habit from another language is not printed raw or dropped without notice. A sign that only looks like such markup SHALL be printed when a backslash stands before it.

#### Scenario: A list is written with hyphens

- **WHEN** a line of a section starts with a hyphen and a space
- **THEN** the program stops and names the file and the line

##### Example: Unknown markup

| Source | Result |
| --- | --- |
| `- item` | stops |
| `**bold**` | stops |
| `#### Four` | stops |
| `::: tabel recall` | stops |
| `[cite:a review]` | stops |
| `_x_`, `[a](url)`, `[a][b]`, `<https://x.org>`, `$x^2$`, `$2x+1$`, `` `code` ``, `~~x~~`, `==x==` | stops |
| `<b>`, `<B>`, `<section>`, `<video src="a">`, `<!DOCTYPE html>`, `&nbsp;` | stops |
| `Note[^1]`, `x^2^`, `H~2~O` | stops |
| `a) item`, a line of `=====` under a heading, `: definition` | stops |
| `::: noindent First sentence` | stops |
| `<!-- a --> Text. <!-- b -->` | stops |
| `#2 and number 7`, `values <LOD>`, `R^2 and S^2`, `US$5–$10` | printed as text |

---
### Requirement: References are entered into Akashic before they are cited

The skill SHALL direct the reader to enter a missing work into Akashic before it is cited, with the user's approval of the dry run, and to correct a wrong record there instead of in the exported file. The program SHALL export exactly the works that the text of any format cites. A source that has not been read SHALL stay in the text as `[cite: …]`. The PDF SHALL be set by biblatex-apa and the Word file by macdoc from the same records.

#### Scenario: The text cites software in two versions

- **WHEN** the text states a version just before it cites software, and the record cited has another version
- **THEN** the check fails and names both versions

#### Scenario: macdoc sets a reference wrong

- **WHEN** references/word.json gives the text of that reference for the Word file
- **THEN** the Word file prints that text, and the check compares it with the PDF, which does not read the file

##### Example: References

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| skill to load | akashic-mcp:akashic-bootstrap | the block of step 6 |
| approval | 同意後才寫入 | the block of step 6 |
| corrections | 書目的錯改在 Akashic | the block of step 6 |
| unread source | [cite: 說明] | the block of step 6 |

##### Example: Software versions

| Text, where the record has version 4.6.2 | Result of the check |
| --- | --- |
| `R, version 4.6.2 [@key]` | passes |
| `R 4.5.0 [@key]`, `R [@key], version 4.6.1` | a failure that names both versions |
| `version 3 of the questionnaire in R [@key]` | passes |
| `RStudio (version 2024.12.1) and R [@key]`, `the R package psych (version 2.4.1), all in R [@key]` | passes, because the version is of something else |
| `version 4.5.0 of the programming language R [@key]` | a failure that names both versions |

##### Example: Corrections of the Word file

| references/word.json | Result |
| --- | --- |
| a reference that macdoc sets wrong | the Word file prints the corrected text |
| a work the text does not cite | stops |
| the same text as macdoc | stops, because the correction is no longer needed |

---
### Requirement: The Word file and the PDF are made from one source and compared

One build SHALL write both files, and a build that fails SHALL leave the files of the last good build. The check SHALL compare the paragraphs, the styles, the italics, the table cells with their italics, and the pictures of the Word file with the source, the letters of every paragraph of the Word file with the PDF, where a paragraph SHALL take whole lines that follow each other and are interrupted only where a table or a figure begins, the number of each character in the two files, and the text and order of the two reference lists. A build SHALL stop before it overwrites a file of the last build that somebody has edited, or a file it has no record of, and SHALL stop when a file it read changes before it ends. A build that was cut off while it put its files in place SHALL NOT keep the next one from running. The check SHALL fail when a file the build read, also a file that the layout loads, has changed since, and when a file the build wrote has been edited. A table or figure taller than the page SHALL stop the build. The skill SHALL say that table cells are compared by the number of characters only, that the order of the paragraphs is not compared, and that the italics of the PDF are not compared.

#### Scenario: The source changed after the build

- **WHEN** a sentence is added to the source and the check runs without a new build
- **THEN** the check fails and asks for a new build

##### Example: Two files, one source

| State | Result of the check |
| --- | --- |
| both files from the present source | eleven passes, no failure |
| a year printed as 1949 in one file and 1994 in the other | a failure that quotes the paragraph |
| the same words with "not" in the other half of the sentence | a failure that quotes the paragraph |
| a table that cuts a paragraph right before its last short line | no failure |
| a section saved with other words while the build runs | the build stops and names the file |
| the text, a value, a picture or the layout changed after the build | a failure that asks for a new build and names the file |
| the Word file or the PDF edited after the build | a failure that names the file |
| a build that stopped with an error | the files of the last good build, and a failure that asks for a new build |
| `--final` with open items and an unread source | two failures |

---
### Requirement: A returned Word file is compared with the version that was sent

The program SHALL list the paragraphs and table cells that a co-author changed, added, deleted or moved, and the comments and notes in the file, and SHALL say when a picture or the page header is not the one that was sent and when the file holds an embedded document, which it does not compare. A symbol inserted from a symbol font SHALL be shown by its font and number. Text of the returned file SHALL stay on one line of the report and SHALL show control characters by their code, so that it cannot be taken for a line of the report. It SHALL say that changes of format alone are not listed. In a file whose program dropped the numbers Word gives to paragraphs, a new paragraph in the place of one that is gone SHALL be listed as that one changed. The skill SHALL direct the reader to keep the snapshot of the version that was sent and to carry the changes back into the source.

#### Scenario: A co-author moved a paragraph and left a comment

- **WHEN** the returned file holds the same paragraphs in another order and one comment
- **THEN** the program lists the moved paragraph and the comment with its author

##### Example: A returned file

| Returned file | Listed |
| --- | --- |
| unchanged | the totals only |
| one paragraph rewritten, one added, one deleted, one cell changed | the four changes and the totals |
| the last paragraph moved to the front | a moved paragraph |
| one comment or footnote | its text, and the author of a comment |
| an equation added to a paragraph | the changed paragraph |
| the mark between two paragraphs deleted in tracked changes | one paragraph changed, one deleted |
| a picture replaced | the picture |
| words added to the page header | the page header |
| a symbol of the Symbol font inserted | the changed paragraph |
| a document embedded in the file | that it is there and was not compared |
| one paragraph rewritten in LibreOffice, which drops the numbers of the paragraphs | the changed paragraph |

---
### Requirement: A journal format is added after the venue is chosen

The skill SHALL keep the APA format as the only one until a journal is chosen. `submit-to` SHALL check and SHALL NOT edit; manuscript-create SHALL make the changes. A journal format SHALL have its own layout file and list of sections, and its build SHALL write a PDF only. The skill SHALL say that the references of every format are set by biblatex, so that a journal's `.bst` file or a class that needs natbib cannot be used. The check before submission SHALL ask which format is submitted when there are several.

#### Scenario: A journal asks for numbered references

- **WHEN** a second format with a numbered style is added to manuscript.json
- **THEN** its build writes a PDF with numbered references and leaves the APA files as they are

##### Example: Journal format

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| when | 選定期刊後才做 | the block of step 8 |
| who checks | research-submission:submit-to | the block of step 8 |
| who edits | 它不改稿 | the block of step 8 |
| files | 期刊格式只產生 PDF | the block of step 8 |
| references | 期刊給的 `.bst` 用不上 | the block of step 8 |
| layout files | 只用期刊官網或 CTAN 的檔 | the block of step 8 |

---
### Requirement: Starting a manuscript folder never overwrites work

The command that starts a folder SHALL refuse a folder that already holds a file, and SHALL leave it unchanged.

#### Scenario: The folder exists

- **WHEN** the folder named by the user already holds a file
- **THEN** the command fails and the file is unchanged

##### Example: Starting a folder

| Folder | Result |
| --- | --- |
| does not exist | created from the template, with `.gitignore` |
| holds a file | refused, the file unchanged |

---
### Requirement: The plugin is registered in the marketplace and listed in the READMEs

The marketplace SHALL hold one entry named research-manuscript whose version equals the version of the plugin manifest. The README of the repository SHALL list the plugin and its install command, and the README of the plugin SHALL list the skill.

#### Scenario: A user looks for the plugin

- **WHEN** the user reads the plugin table of the repository README
- **THEN** the table holds a row for research-manuscript

##### Example: Registration

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| source | ./plugins/research-manuscript | the marketplace entry |
| version | the version of plugin.json | the marketplace entry |
| row | [`research-manuscript`] | README.md |
| install | /plugin install research-manuscript@research-workflow | README.md |
| skill | \| `manuscript-create` \| | plugins/research-manuscript/README.md |

---
### Requirement: Both files of the APA format have the APA page layout

The Word file and the PDF of the `apa` format SHALL have the layout of the Example. The layout SHALL lie in files of the manuscript folder, so that the user can change it.

#### Scenario: The template is built without a change

- **WHEN** a new manuscript folder is built
- **THEN** both files have the layout of the Example

##### Example: APA layout

| Element | Layout |
| --- | --- |
| page | US letter, margins of 1 inch, 12-point Times New Roman |
| text | double spacing, first lines indented 0.5 inch, left aligned, no words broken |
| every page | the running head in capitals at the left, the page number at the right |
| headings | level 1 centred and bold, level 2 bold, level 3 bold and italic |
| tables | the number in bold and the title in italics above, rules above, under the headings and below, the note below |
| reference list | hanging indent of 0.5 inch |
| two authors inside parentheses | joined by "&", also for `{@key}` in both files |

---
### Requirement: A record is changed only in how it is presented

The program SHALL set the references from the records as they were exported, with the changes of the Example and no other. It SHALL order the works in one pair of parentheses as in the reference list, and a name that begins with a letter such as Ø or Ł SHALL stand with O or L in both files. The Word file SHALL print the article number and the version of software where macdoc leaves them out.

#### Scenario: A record holds more than APA prints

- **WHEN** a journal article has a full date and an ISSN
- **THEN** both files print its year and no ISSN, and references/akashic.bib keeps them

##### Example: Changes to a record

| Record | Used for both files |
| --- | --- |
| a journal article with a full date | the year alone; an article of a magazine or newspaper keeps its date |
| software with an organization | the organization as the publisher, no place, and the type "Computer software" |
| a capital that belongs to a name, an abbreviation, or a word of `protectedWords` in a title | protected, so that sentence case keeps it |
| straight quotes in a title | curly quotes |
| a bare `&`, `%`, `#` or `_` outside an address | printed as that sign |
| annotation, abstract, keywords, file, language, ISSN | left out |
| an author named Øst | listed under O |

---
### Requirement: What would be set or read wrongly stops the program

The program SHALL stop, or its check SHALL fail, with a message that names the place, in the cases of the Example. A case SHALL NOT change the output of a manuscript that it does not stop.

#### Scenario: A figure has no description

- **WHEN** the description of a figure for readers who cannot see it is empty
- **THEN** the program stops and names the file of the figure

##### Example: Cases that stop

| Case | Stops |
| --- | --- |
| a running head of more than 50 characters | every command |
| a figure without a description, or one that is not a PNG | every command |
| a table or figure placed twice | every command |
| a value with a pair of stars around a letter | every command |
| citations without a place for the reference list | the build |
| a character the font does not have | the build |
| two works that would be printed with the same authors and year | the build |
| a file of manuscript.json that lies outside the manuscript folder | every command |
| `p = .02`, `t(118) = 2.31` or `R² = .12` without italics; `*p*=.02` without spaces | the check |
| a table or figure that the text does not mention, or mentions out of order | the check |

---
### Requirement: Files that come from someone else are read as data

A returned Word file and a bibliography record SHALL NOT make the program open another file, run a command, or grow without limit. The program SHALL read the file that was named, SHALL stop in the cases of the Example, and SHALL keep what it unpacks where other users of the computer cannot read it. The skill SHALL say that a layout file is a program and comes only from the journal or from CTAN.

#### Scenario: A co-author's file was saved with a number in brackets

- **WHEN** the folder holds `reply1.docx` and `reply[1].docx` and the second is compared
- **THEN** the program reads the second

##### Example: Files from others

| File | Result |
| --- | --- |
| a Word file with a link, or a part with a document type or in another encoding than UTF-8 | stops |
| a Word file that unpacks to more than 500 MB, or a part of more than 50 MB or 256 levels | stops |
| a picture whose place lies outside the Word file | reported as missing, not opened |
| a record with a LaTeX command that is not for a letter, an accent or the look of a word | stops |
| a record with `^^`, an invisible character, or a brace without its partner | stops |
| a record whose type, key or field name holds other signs than letters, numbers and `_:.+-` | stops |
