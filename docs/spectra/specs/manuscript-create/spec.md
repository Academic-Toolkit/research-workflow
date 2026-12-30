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

The skill SHALL lay out the work as eight steps, each under a second-level heading that starts with `## Step` followed by the step number and a full-width colon. Step 1 SHALL check the tools and that the skill with the text rules of APA, `che-axiom-systems:apa7-style`, can be loaded, and the skill SHALL direct the reader to stop when one is missing instead of using another method. Submission SHALL be left to the authors.

#### Scenario: A tool is missing

- **WHEN** the check of step 1 reports a missing tool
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

The skill SHALL allow three cases for a section and no other: written text where material exists, an outline where it does not, and an open item addressed to a person where only that person knows the content. The program SHALL print open items so that they can be told from the text, SHALL list each of them with its file and line, and SHALL fail the check before submission while one remains. In the template, every printed line that is neither the title nor a heading SHALL be an open item.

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

---
### Requirement: Numbers, tables and figures come from the analysis

The program SHALL replace `{{name}}` by the value of that name in the `values` folder and `{{ref:name}}` by the label of the table or figure of that name. A value SHALL be printed as it stands, so that a star of significance stays a star. Labels SHALL follow the order of appearance. A name that does not exist SHALL stop the program with the file and the line. The check SHALL list every number that was typed with digits in the text, a heading, or the title or note of a table or figure. The template SHALL hold R functions that write values, tables and figures, writing a value SHALL keep the values already written, whatever the locale of the R session, and a table that would lose cells or row names SHALL stop.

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

The program SHALL accept only the markup listed in the skill. Other Markdown, HTML and LaTeX markup, words after a directive that takes none, and text beside a comment SHALL stop it with the file and the line, so that nothing is printed raw or dropped.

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
| `_x_`, `[a](url)`, `$x^2$`, `<b>` | stops |
| `::: noindent First sentence` | stops |
| `<!-- a --> Text. <!-- b -->` | stops |
| `#2 and number 7` | printed as text |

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

##### Example: Corrections of the Word file

| references/word.json | Result |
| --- | --- |
| a reference that macdoc sets wrong | the Word file prints the corrected text |
| a work the text does not cite | stops |
| the same text as macdoc | stops, because the correction is no longer needed |

---
### Requirement: The Word file and the PDF are made from one source and compared

One build SHALL write both files, and a build that fails SHALL leave the files of the last good build. The check SHALL compare the paragraphs, the styles, the italics, the table cells and the pictures of the Word file with the source, the letters of every paragraph of the Word file, in their order, with the PDF, the number of each character in the two files, and the text and order of the two reference lists. A build SHALL stop before it overwrites a file of the last build that somebody has edited. The check SHALL fail when a file the build read, also a file that the layout loads, has changed since the build began, and when a file the build wrote has been edited. A table or figure taller than the page SHALL stop the build. The skill SHALL say that table cells are compared by the number of characters only, that the order of the paragraphs is not compared, and that the italics of the PDF are not compared.

#### Scenario: The source changed after the build

- **WHEN** a sentence is added to the source and the check runs without a new build
- **THEN** the check fails and asks for a new build

##### Example: Two files, one source

| State | Result of the check |
| --- | --- |
| both files from the present source | eleven passes, no failure |
| a year printed as 1949 in one file and 1994 in the other | a failure that quotes the paragraph |
| the text, a value, a picture or the layout changed after the build, or while it ran | a failure that asks for a new build and names the file |
| the Word file or the PDF edited after the build | a failure that names the file |
| a build that stopped with an error | the files of the last good build, and a failure that asks for a new build |
| `--final` with open items and an unread source | two failures |

---
### Requirement: A returned Word file is compared with the version that was sent

The program SHALL list the paragraphs and table cells that a co-author changed, added, deleted or moved, and the comments and notes in the file, and SHALL say when a picture or the page header is not the one that was sent. It SHALL say that changes of format alone are not listed. The skill SHALL direct the reader to keep the snapshot of the version that was sent and to carry the changes back into the source.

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

---
### Requirement: A journal format is added after the venue is chosen

The skill SHALL keep the APA format as the only one until a journal is chosen. `submit-to` SHALL check and SHALL NOT edit; manuscript-create SHALL make the changes. A journal format SHALL have its own layout file and list of sections, and its build SHALL write a PDF only. The check before submission SHALL ask which format is submitted when there are several.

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
