# grant-documents Specification

## Purpose

Defines the text contract of the `grant-documents` skill in the `research-grants` plugin: the workflow for writing and checking research-grant applications and reports against a funder's template, the split between this funder-neutral skill and funder-specific skills, and how the plugin is registered. It exists so that funder-specific plugins can rely on one shared procedure instead of restating it.

## Requirements

### Requirement: The skill is named grant-documents and its description covers applications and reports

The skill file at plugins/research-grants/skills/grant-documents/SKILL.md SHALL carry front matter whose `name` is `grant-documents`. Its `description` SHALL name applications and the three kinds of report, and SHALL say the documents are filled in from a funder's template.

#### Scenario: A user asks for help with a progress report that follows a funder's form

- **WHEN** the request mentions a progress report for a research grant
- **THEN** the description of the skill contains the word for that kind of document

##### Example: Front matter

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| name | grant-documents | the `name` field of the front matter |
| application | 申請書 | the `description` field |
| proposal | 計畫書 | the `description` field |
| progress report | 進度報告 | the `description` field |
| closing report | 結案報告 | the `description` field |
| results report | 成果報告 | the `description` field |
| template | 範本 | the `description` field |

---
### Requirement: The workflow has eight steps and leaves submission and signatures to the applicant

The skill SHALL lay out the work as eight numbered steps, each under a second-level heading that starts with `## Step` followed by the step number and a full-width colon. The skill SHALL state that submitting through an online system and signing are done by the people concerned, not by the assistant.

#### Scenario: A reader looks for the step that follows writing the body text

- **WHEN** the reader scans the second-level headings
- **THEN** the headings for step 1 through step 8 are present in order

##### Example: Eight steps

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| step 1 | ## Step 1： | a second-level heading |
| step 2 | ## Step 2： | a second-level heading after step 1 |
| step 3 | ## Step 3： | a second-level heading after step 2 |
| step 4 | ## Step 4： | a second-level heading after step 3 |
| step 5 | ## Step 5： | a second-level heading after step 4 |
| step 6 | ## Step 6： | a second-level heading after step 5 |
| step 7 | ## Step 7： | a second-level heading after step 6 |
| step 8 | ## Step 8： | a second-level heading after step 7 |
| submission | 線上系統的送出 | the block of step 8 |
| signature | 簽名 | the block of step 8 |

---
### Requirement: Template rules come from a funder-specific skill when one exists

Step 1 SHALL direct the reader to look first for a skill specific to the funder among the available skills and to load it. Step 1 SHALL hold a table of public funder-specific plugins with the columns funder, plugin and entry skill. When no funder-specific skill exists, step 1 SHALL direct the reader to write a rules file in the project folder. Step 1 SHALL state which side wins when the two disagree: facts stated by the template follow the funder-specific rules file, and procedure follows this skill.

#### Scenario: The funder has its own skill

- **WHEN** a skill whose description names the funder and its template rules is available
- **THEN** step 1 tells the reader to load that skill before writing

#### Scenario: The funder has no skill of its own

- **WHEN** no funder-specific skill is available
- **THEN** step 1 tells the reader to write a rules file in the project folder

##### Example: Finding the rules

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| look first | 先找該補助單位的專屬 skill | the block of step 1 |
| table header | \| 補助單位 \| plugin \| 入口 skill \| | the block of step 1 |
| fallback | 在專案資料夾建一份規定檔 | the block of step 1 |
| precedence | 範本明訂的事實以專屬 skill 的規定檔為準，做法以本 skill 為準 | the block of step 1 |

---
### Requirement: Reports follow the same workflow and the collection step is conditional

The skill SHALL have a section headed `## 報告類文件` that names progress reports, closing reports and results reports, and that states step 3 is done for a report only when co-investigators each fill in a part of it.

#### Scenario: A report has a single author

- **WHEN** the document is a report with no part written by a co-investigator
- **THEN** the section tells the reader that step 3 is not done

##### Example: Report section

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| heading | ## 報告類文件 | a second-level heading |
| progress report | 進度報告 | the report section |
| closing report | 結案報告 | the report section |
| results report | 成果報告 | the report section |
| conditional step | Step 3 只在報告有共同主持人各自填寫的部分時才做 | the report section |

---
### Requirement: Every field answers only what the form asks

Step 2 SHALL give the chapter table a column that records what each field asks, copied from the form. Step 5 SHALL have a subsection headed `### 貼合每一格的要求` that tells the writer to answer only what the field asks and to keep process items out of a results field. Step 7 SHALL require a field-by-field comparison in which content the form did not ask for and questions left unanswered both count as a mismatch. The skill SHALL tell the reader to measure only the shape of a filled-in sample and not to copy its content.

#### Scenario: A results field lists a meeting that set the direction of the project

- **WHEN** the field asks for results and one item is a process step
- **THEN** the field-by-field comparison of step 7 lists that item as a mismatch

##### Example: Field fit

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| column | 這一格問什麼 | the block of step 2 |
| subsection | ### 貼合每一格的要求 | the block of step 5 |
| answer only | 每一格只回答那一格問的事 | the block of step 5 |
| process is not a result | 過程不放進成果 | the block of step 5 |
| comparison | 逐格對照表格的要求 | the block of step 7 |
| mismatch | 多寫與沒答到都算不貼合 | the block of step 7 |
| samples | 只量形狀，不抄內容 | the block of step 5 |

---
### Requirement: Body-text rules cover abbreviations, the outputs list, web outputs and paragraph indent

Step 5 SHALL count abbreviations per reading unit and keep a group of institutions listed together consistent. Step 4 SHALL apply the acknowledgment check to the outputs list of a report. Step 5 SHALL require a web address for every output that is a web page, and SHALL require a first-line indent of two characters for prose paragraphs while cells of a table are not indented.

#### Scenario: A report lists three web pages as outputs

- **WHEN** one of the three is listed without a web address
- **THEN** step 5 tells the writer that every web output carries its address

##### Example: Body rules

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| reading unit | 閱讀單位 | the block of step 5 |
| group consistency | 整組一致 | the block of step 5 |
| outputs list | 成果一覽表 | the block of step 4 |
| acknowledgment | 致謝 | the block of step 4 |
| web address | 網頁類的成果一律附網址 | the block of step 5 |
| indent | 敘述性的段落首行縮排兩個字 | the block of step 5 |
| table cells | 表格內的格子不縮排 | the block of step 5 |

---
### Requirement: Fonts follow the template first and the form's own text is left alone

Step 5 SHALL state that fonts stated by the template come first. For forms of agencies in Taiwan where the template is silent, step 5 SHALL name 標楷體 for Chinese and Times New Roman for Latin letters and digits. When the body style of the form uses other fonts and the template text states no Chinese font, step 5 SHALL direct that filled-in text uses those two fonts and that the form's own text is not changed. Step 5 SHALL name `pdffonts` as the check on the exported PDF. The check table of step 7 SHALL hold one row for the fonts of filled-in text and one row for the fonts of the form's own text.

#### Scenario: A form whose body style uses another Chinese font

- **WHEN** text is filled into the form without a font set on the new runs
- **THEN** step 5 tells the writer to set the two fonts on the filled-in text and leave the form's labels as they are

##### Example: Fonts

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| template first | 範本明訂的優先 | the block of step 5 |
| scope | 臺灣的機關表單 | the block of step 5 |
| Chinese font | 標楷體 | the block of step 5 |
| Latin font | Times New Roman | the block of step 5 |
| form text | 表格原有的文字不改 | the block of step 5 |
| check | pdffonts | the block of step 5 |
| row for filled-in text | 填寫內容的字型 | the block of step 7 |
| row for form text | 表格原有文字的字型 | the block of step 7 |

---
### Requirement: Each row of the check table carries a measured value

Step 7 SHALL require that every row of the check table holds a measured value or a result that can be located, and SHALL state that writing the word for "conforms" alone does not count.

#### Scenario: A row says only that the margins conform

- **WHEN** a row of the check table has no measured value
- **THEN** step 7 tells the writer that the row is not acceptable

##### Example: Check table

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| measured value | 量到的值 | the block of step 7 |
| not enough | 不寫「符合」兩個字就算 | the block of step 7 |

---
### Requirement: The skill carries no funder-specific facts

The skill file SHALL NOT name any single funder or programme, and SHALL NOT state a page limit, a word limit, a length or a point size of a particular template: numbers of that kind belong to a rules file. The check for numbers is executable. The check for names is a content review before each push, because a list of names to search for would itself name funders in this public repository.

#### Scenario: The procedure of a funder-specific skill is rewritten for this skill

- **WHEN** a line of the skill file carries a page count, a word count, a length or a point size written with digits
- **THEN** the check reports that line

##### Example: No template numbers

| Element | Pattern that SHALL NOT match | Where |
| --- | --- | --- |
| page limit | digits, an optional space, then 頁 | anywhere in the skill file |
| word limit | digits, an optional space, then 字, unless 字 starts 字型, 字級, 字元 or 字體 | anywhere in the skill file |
| length | digits, an optional decimal part, an optional space, then cm, mm or 公分 | anywhere in the skill file |
| point size | digits, an optional decimal part, an optional space, then pt | anywhere in the skill file |

---
### Requirement: The plugin is registered in the marketplace and listed in the READMEs

The plugin manifest at plugins/research-grants/.claude-plugin/plugin.json SHALL carry the name `research-grants` and a version. The marketplace file SHALL hold an entry of that name with the same version and the source `./plugins/research-grants`. The README at the repository root SHALL link to the plugin directory, and the README of the plugin SHALL name the skill.

#### Scenario: A user installs the plugin from the marketplace

- **WHEN** the marketplace entry is read
- **THEN** its name, version and source match the plugin manifest and directory

##### Example: Registration

| Element | Value that SHALL appear | Where |
| --- | --- | --- |
| manifest name | research-grants | `name` of plugins/research-grants/.claude-plugin/plugin.json |
| marketplace entry | research-grants | `name` of one entry of `plugins` in .claude-plugin/marketplace.json |
| same version | the version of the manifest | `version` of that entry |
| source | ./plugins/research-grants | `source` of that entry |
| root README | plugins/research-grants | README.md at the repository root |
| plugin README | grant-documents | plugins/research-grants/README.md |
