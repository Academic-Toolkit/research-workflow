# grant-documents Specification

## Purpose

Defines the text contract of the `grant-documents` skill in the `research-grants` plugin: the workflow for writing and checking research-grant applications and reports against a funder's template, the split between this funder-neutral skill and funder-specific skills, and how the plugin is registered. It exists so that funder-specific plugins can rely on one shared procedure instead of restating it.

## Requirements

### Requirement: The skill is named grant-documents and its description covers applications and reports

The skill file at plugins/research-grants/skills/grant-documents/SKILL.md SHALL carry front matter whose `name` is `grant-documents`. Its `description` SHALL name applications and the three kinds of report, SHALL say the documents are filled in from a funder's template, and SHALL limit its use to documents of a grant or research project, so that a progress report or a checklist of another kind does not call for it. Each key of the front matter SHALL appear once.

#### Scenario: A user asks for help with a progress report that follows a funder's form

- **WHEN** the request mentions a progress report for a research grant
- **THEN** the description of the skill contains the word for that kind of document

#### Scenario: A progress report that is not a grant document

- **WHEN** the reader of the description decides whether a company's internal progress report calls for the skill
- **THEN** the description states that the skill is used only on documents of a grant or research project

##### Example: Front matter

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| name | grant-documents | the `name` field of the front matter, written once |
| application | 申請書 | the `description` field |
| proposal | 計畫書 | the `description` field |
| progress report | 進度報告 | the `description` field |
| closing report | 結案報告 | the `description` field |
| results report | 成果報告 | the `description` field |
| template | 範本 | the `description` field |
| limit of use | 只在補助或研究計畫的文件上使用 | the `description` field |

---
### Requirement: The workflow has eight steps and leaves submission and signatures to the applicant

The skill SHALL lay out the work as eight numbered steps. Outside code fences, the lines that start with `## Step ` SHALL be exactly eight, numbered 1 to 8 in order, each followed by a full-width colon. Step 8 SHALL hold a list headed by the words for "what is not done for the applicant" that names submission through an online system and signing.

#### Scenario: A reader looks for the step that follows writing the body text

- **WHEN** the reader scans the second-level headings outside code fences
- **THEN** the headings for step 1 through step 8 are present in order and no other heading starts with `## Step `

##### Example: Eight steps

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| the step headings | ## Step 1： to ## Step 8：, eight in all, in order | the second-level headings outside code fences |
| not done for the applicant | 不代做的事 | the block of step 8 |
| submission | 線上系統的送出 | the block of step 8, after 不代做的事 |
| signature | 簽名 | the block of step 8, after 不代做的事 |

---
### Requirement: Template rules come from a funder-specific skill when one exists

Step 1 SHALL direct the reader to ask for the template of the current year, to look first for a skill specific to the funder among the available skills and to load it, to let the user choose when more than one fits, and not to load again a skill that is already loaded. Step 1 SHALL hold a table of public funder-specific plugins with the columns funder, plugin and entry skill. When no funder-specific skill exists, or the one that exists has no rules file for this programme, step 1 SHALL direct the reader to write a rules file in the project folder. A rules file that a funder-specific skill provides SHALL NOT be edited: differences found in the template are recorded in a supplementary rules file in the project folder, which overrides the provided file only for the clauses that differ. Step 1 SHALL state which side wins when the two disagree: facts stated by the template follow the funder-specific rules file, and procedure follows this skill. Step 1 SHALL say how a rules file is written: rules quoted verbatim with their source and the date they were checked, the reader's own reading kept apart, what was not seen marked as such, and a closing list of open questions.

#### Scenario: The funder has its own skill

- **WHEN** a skill whose description names the funder and its template rules is available
- **THEN** step 1 tells the reader to load that skill before writing

#### Scenario: The funder has no skill of its own, or no rules for this programme

- **WHEN** no funder-specific skill is available, or it has no rules file for the programme
- **THEN** step 1 tells the reader to write a rules file in the project folder

#### Scenario: This year's template changed one limit of a provided rules file

- **WHEN** the supplementary file records only that limit
- **THEN** the new limit applies, and every other clause of the provided file still applies

##### Example: Finding the rules

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| template of the year | 當年度的範本 | the block of step 1 |
| look first | 先找該補助單位的專屬 skill | the block of step 1 |
| more than one candidate | 列給使用者選 | the block of step 1 |
| already loaded | 已經載入的不重複載入 | the block of step 1 |
| table header | \| 補助單位 \| plugin \| 入口 skill \| | the block of step 1 |
| fallback | 在專案資料夾建一份規定檔 | the block of step 1 |
| no rules for the programme | 或它沒有這個計畫的規定檔 | the block of step 1 |
| provided file is not edited | 專屬 skill 提供的規定檔不改 | the block of step 1 |
| supplement overrides what differs | 有差異的條目以補充規定檔為準 | the block of step 1 |
| precedence | 範本明訂的事實以專屬 skill 的規定檔為準，做法以本 skill 為準 | the block of step 1 |
| verbatim | 逐字引用 | the block of step 1 |
| date checked | 查證日期 | the block of step 1 |
| reading apart | 讀法 | the block of step 1 |
| open questions | 不知道、要問的事 | the block of step 1 |

---
### Requirement: Reports follow the same workflow and the collection step is conditional

The skill SHALL have a section headed `## 報告類文件` that names progress reports, closing reports and results reports, and that states step 3 is done for a report only when co-investigators each fill in a part of it. The section SHALL say where a report without a collection step records the items listed on someone's behalf. The section SHALL direct that the outputs of a report are checked by their kind as step 4 says, that quantities of the period are computed from the delivered data, and that baseline figures such as the approved targets are quoted from the approval and not recomputed.

#### Scenario: A report has a single author

- **WHEN** the document is a report with no part written by a co-investigator
- **THEN** the section tells the reader that step 3 is not done, and names the place where listed items are recorded instead of the collection sheet

#### Scenario: A report compares what was done with the approved target

- **WHEN** the approved target is ten sessions and twelve were held
- **THEN** twelve is computed from the delivered data and ten is quoted from the approval

##### Example: Report section

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| heading | ## 報告類文件 | a second-level heading outside code fences |
| progress report | 進度報告 | the report section |
| closing report | 結案報告 | the report section |
| results report | 成果報告 | the report section |
| conditional step | Step 3 只在報告有共同主持人各自填寫的部分時才做 | the report section |
| listed items without a collection sheet | 代列的項目 | the report section |
| outputs by kind | 依成果的種類查證 | the report section |
| baseline figures | 基準值引自核定文件 | the report section |

---
### Requirement: Every field answers only what the form asks

Step 2 SHALL give the chapter table a column that records what each field asks, copied from the form. Step 5 SHALL have a subsection headed `### 貼合每一格的要求` that tells the writer to answer only what the field asks, to keep process items out of a field that asks for results only, and to answer both when a field asks for both. Step 7 SHALL require a field-by-field comparison in which content the form did not ask for and questions left unanswered both count as a mismatch. The skill SHALL tell the reader to measure only the shape of a filled-in sample, not to copy its content, and to let limits stated by the template come before the sample.

#### Scenario: A results field lists a meeting that set the direction of the project

- **WHEN** the field asks for results and one item is a process step
- **THEN** the field-by-field comparison of step 7 lists that item as a mismatch

#### Scenario: A field asks for both the process and the results

- **WHEN** the field names both
- **THEN** step 5 tells the writer to answer both

##### Example: Field fit

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| column | 這一格問什麼 | the block of step 2 |
| subsection | ### 貼合每一格的要求 | a line of its own in the block of step 5, outside code fences |
| answer only | 每一格只回答那一格問的事 | the block of step 5 |
| process is not a result | 過程不放進成果 | the block of step 5 |
| both asked | 兩者都答 | the block of step 5 |
| samples | 只量形狀，不抄內容 | the block of step 5 |
| template before sample | 範本明文的上限與必答的項目優先於範例 | the block of step 5 |
| comparison | 逐格對照表格的要求 | the block of step 7 |
| mismatch | 多寫與沒答到都算不貼合 | the block of step 7 |

---
### Requirement: Body-text rules cover abbreviations, the outputs list, web outputs and paragraph indent

Step 5 SHALL count abbreviations per reading unit, SHALL keep a group of institutions listed together consistent, and SHALL treat groups that share a name as one group. Step 4 SHALL make the check of an output depend on what the form asks. When the form asks for outputs supported by the grant, a publication needs a printed acknowledgment that names the grant and an output of another kind needs evidence that it was supported by the grant, not only that it exists. When the form asks only for outputs of a period or a kind, an output is not dropped for want of an acknowledgment. Step 5 SHALL require a web address for every output that is a web page, with two exceptions that are written as the name and whom to ask: an address that carries an access token and has no form without it, and an internal address the principal investigator decides to leave out. Step 5 SHALL require a first-line indent of two characters for prose paragraphs while cells of a table are not indented, unless the template states otherwise or, the template being silent, a filled-in sample differs.

#### Scenario: A report lists three web pages as outputs

- **WHEN** one of the three is listed without a web address and neither exception applies
- **THEN** step 5 tells the writer that every web output carries its address

#### Scenario: An institution is listed with one that cannot be abbreviated, and elsewhere with one that can

- **WHEN** two groups of the same reading unit share that institution
- **THEN** step 5 treats the two as one group, and every member is written in full

#### Scenario: The form asks for the papers published in the period

- **WHEN** a paper carries no acknowledgment of the grant
- **THEN** step 4 keeps the paper, because the form did not ask for support by the grant

#### Scenario: The form asks for patents supported by the grant

- **WHEN** only the publication number and the owner of a patent are found
- **THEN** step 4 treats the support by the grant as not shown, and the principal investigator decides whether it is listed

##### Example: Body rules

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| reading unit | 閱讀單位 | the block of step 5 |
| group consistency | 整組一致 | the block of step 5 |
| groups that share a name | 合成一大組 | the block of step 5 |
| outputs list | 成果一覽表 | the block of step 4 |
| acknowledgment | 致謝 | the block of step 4 |
| other kinds of output | 改查那一種成果自己的憑據 | the block of step 4 |
| evidence of support | 經費歸屬的憑據 | the block of step 4 |
| not asked, not filtered | 不以致謝篩選 | the block of step 4 |
| web address | 網頁類的成果一律附網址 | the block of step 5 |
| access token | 存取權杖 | the block of step 5 |
| name and whom to ask | 只寫名稱，並註明向誰索取 | the block of step 5 |
| indent | 敘述性的段落首行縮排兩個字 | the block of step 5 |
| table cells | 表格內的格子不縮排 | the block of step 5 |
| template states otherwise | 範本明文另有規定時照範本 | the block of step 5 |
| a sample differs | 照範例 | the block of step 5 |

---
### Requirement: Fonts follow the template first and the form's own text is left alone

Step 5 SHALL state that fonts stated by the template come first, and that when the template states the font of one script only, that script follows the template. For forms of agencies in Taiwan where the template is silent on a script, step 5 SHALL name 標楷體 for Chinese and Times New Roman for Latin letters and digits as the default for that script; forms of other regions or languages SHALL NOT get this default, whatever the template states. When the body style of a form of an agency in Taiwan uses other fonts, step 5 SHALL direct that filled-in text uses the default for the scripts the template leaves open and that the form's own text is not changed, unless the user decides to keep the form's fonts, which is followed and recorded. Step 5 SHALL name `pdffonts` as the check on the exported PDF. The check table of step 7 SHALL hold one row for the fonts of filled-in text and one row for the fonts of the form's own text.

#### Scenario: A form whose body style uses another Chinese font

- **WHEN** text is filled into a form of an agency in Taiwan without a font set on the new runs
- **THEN** step 5 tells the writer to set the two fonts on the filled-in text and leave the form's labels as they are

#### Scenario: A form of an agency in Taiwan states the Latin font only

- **WHEN** the template names a Latin font and is silent on Chinese
- **THEN** step 5 keeps the stated Latin font and applies the default to Chinese only

#### Scenario: A bilingual form of another region states the Latin font only

- **WHEN** the template is silent on Chinese
- **THEN** step 5 does not apply the default of forms in Taiwan and follows the practice of that funder

##### Example: Fonts

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| template first | 範本明訂的優先 | the block of step 5 |
| one script stated | 那一種照範本 | the block of step 5 |
| scope | 臺灣的機關表單 | the block of step 5 |
| other regions | 不套這組預設 | the block of step 5 |
| Chinese font | 標楷體 | the block of step 5 |
| Latin font | Times New Roman | the block of step 5 |
| form text | 表格原有的文字不改 | the block of step 5 |
| the user's decision | 照他的決定 | the block of step 5 |
| check | pdffonts | the block of step 5 |
| row for filled-in text | 填寫內容的字型 | the block of step 7 |
| row for form text | 表格原有文字的字型 | the block of step 7 |

---
### Requirement: Each row of the check table carries a measured value

Step 7 SHALL require that every row of the check table holds a measured value or a result that can be located, and SHALL state that writing the word for "conforms" alone does not count. The rows for fonts SHALL be measured on the setting each paragraph has, down to single runs of text, and not on the list of fonts of the whole file. The row for font size SHALL be measured on the size each paragraph has in effect. The row for the budget SHALL hold the comparison of every amount with its source and, for every limit, the limit, the actual value and the difference. The row for the number of copies SHALL use the basis recorded in step 2. The row for web addresses SHALL accept an output written as its name and whom to ask under the two exceptions of step 5. The field-by-field comparison SHALL give a field that is filled in online a row of its own and SHALL NOT count it as unanswered in the document.

#### Scenario: A row says only that the margins conform

- **WHEN** a row of the check table has no measured value
- **THEN** step 7 tells the writer that the row is not acceptable

#### Scenario: A label of the form was set in a font the file already uses

- **WHEN** the list of fonts of the whole file is unchanged
- **THEN** the row for the form's own text still shows the change, because it is measured on each paragraph

#### Scenario: A web output has only an address with an access token

- **WHEN** the document gives its name and whom to ask
- **THEN** the row for web addresses does not fail for that output

##### Example: Check table

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| measured value | 量到的值 | the block of step 7 |
| not enough | 不寫「符合」兩個字就算 | the block of step 7 |
| fonts, per paragraph | 每一段的字型設定 | the block of step 7 |
| size in effect | 實際套用的字級 | the block of step 7 |
| every amount | 逐筆與來源比對 | the block of step 7 |
| every limit | 上限值、實際值與差額 | the block of step 7 |
| basis for the number of copies | Step 2 記下的依據 | the block of step 7 |
| web address left out | 寫了名稱與索取方式 | the block of step 7 |
| fields filled in online | 標成線上填的格子 | the block of step 7 |

---
### Requirement: The skill carries no funder-specific facts

The skill file SHALL NOT name any single funder, programme or person, except that the rows of the table of public funder-specific plugins in step 1 name the funders those plugins serve. The skill file SHALL NOT state a page limit, a word limit, a length or a point size of a particular template: numbers of that kind belong to a rules file. The check for numbers is executable and covers digits of either width. The check for names is a content review before each push, because a list of names to search for would itself name funders and people in this public repository. A failed check SHALL report the number of the line and the kind of number, not the text of the line.

#### Scenario: The procedure of a funder-specific skill is rewritten for this skill

- **WHEN** a line of the skill file carries a page count, a word count, a length or a point size written with digits
- **THEN** the check reports the number of that line and the kind of number

##### Example: No template numbers

| Element | Pattern that SHALL NOT match | Where |
| --- | --- | --- |
| page limit | digits of either width, an optional space, then 頁 | anywhere in the skill file |
| word limit | digits of either width, an optional space, an optional 個, then 字, unless 字 starts 字型, 字級, 字元 or 字體 | anywhere in the skill file |
| length | digits of either width, an optional decimal part, an optional space, then cm, mm or 公分 | anywhere in the skill file |
| point size | digits of either width, an optional decimal part, an optional space, then pt | anywhere in the skill file |

---
### Requirement: The plugin is registered in the marketplace and listed in the READMEs

The plugin manifest at plugins/research-grants/.claude-plugin/plugin.json SHALL carry the name `research-grants` and a version of three numbers separated by dots. The marketplace file SHALL hold an entry of that name with the same version and the source `./plugins/research-grants`. The README at the repository root SHALL link to the plugin directory with a Markdown link, and the README of the plugin SHALL name the skill.

#### Scenario: A user installs the plugin from the marketplace

- **WHEN** the marketplace entry is read
- **THEN** its name, version and source match the plugin manifest and directory

##### Example: Registration

| Element | Value that SHALL appear | Where |
| --- | --- | --- |
| manifest name | research-grants | `name` of plugins/research-grants/.claude-plugin/plugin.json |
| manifest version | three numbers separated by dots | `version` of the manifest |
| marketplace entry | research-grants | `name` of one entry of `plugins` in .claude-plugin/marketplace.json |
| same version | the version of the manifest | `version` of that entry |
| source | ./plugins/research-grants | `source` of that entry |
| root README | ](plugins/research-grants) | README.md at the repository root |
| plugin README | grant-documents | plugins/research-grants/README.md |

---
### Requirement: Figures are measured at their placed width and budgets are checked against every limit

Step 5 SHALL direct that the size of text inside a figure is computed from the size the figure has once it is placed in the document, taking the smaller of the two scale factors of width and height, and that a figure is placed after the paragraph that first mentions it. Step 5 SHALL direct that every amount of the budget comes from one source, that limits are checked by a program, and that a budget over a limit is not written out until the excess is reported. A summary table of the budget that the form did not ask for SHALL NOT be put into a field that asks for something else.

#### Scenario: A figure takes half the width of the text block

- **WHEN** the size of its labels is computed
- **THEN** step 5 uses the placed size of the figure, not the width of the text block

#### Scenario: The budget field asks only for the reasons of each category

- **WHEN** the writer wants to add a table of yearly totals
- **THEN** step 5 keeps the table out of that field and lists it for the principal investigator to decide

##### Example: Figures and budget

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| placed width | 圖放進文件之後的實際寬度 | the block of step 5 |
| both directions | 寬與高兩個方向 | the block of step 5 |
| after the first mention | 圖放在第一次提到它的段落之後 | the block of step 5 |
| one source | 數字只有一個來源 | the block of step 5 |
| limits by program | 上限由程式檢查 | the block of step 5 |
| over the limit | 超過時不輸出預算表 | the block of step 5 |
| summary table not asked for | 總表不放進那一格 | the block of step 5 |

---
### Requirement: Review by another model needs the user's consent to what is sent

The skill SHALL have a section headed `## 請另一個模型審核` that is done only when the user asks for it. Before anything is sent, the section SHALL require that everything that is sent, the files and the whole text of the prompt, and the receiving model are shown to the user and agreed to, again in a later round when what is sent has changed. What was masked in a file SHALL NOT be written back into the prompt. The section SHALL sort review comments into classes, one named 必改 and one for comments that are right but need no change, SHALL stop when a round leaves none of the class 必改, SHALL set a limit on the number of rounds, and SHALL require steps 6 and 7 to be run again after each round of changes.

#### Scenario: The user asks for a review by another model

- **WHEN** the writer is about to send the chapters
- **THEN** the section tells the writer to show the user the list of what is sent and to whom, the prompt included, and to send only after the user agrees

#### Scenario: A reviewer suggests splitting a correct sentence in two

- **WHEN** the comment is right and the text is not wrong
- **THEN** the comment goes into the class that needs no change and does not keep the rounds going

##### Example: Outside review

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| heading | ## 請另一個模型審核 | a second-level heading outside code fences |
| on request | 使用者要求時才做 | the heading line of the section |
| consent | 先給使用者看過並得到同意再送 | the review section |
| the prompt is part of what is sent | 提示的全文 | the review section |
| class that must be changed | 必改 | the review section |
| right but no change needed | 可改可不改 | the review section |
| limit of rounds | 輪數上限 | the review section |
| run again | 重跑 Step 6 與 Step 7 | the review section |

---
### Requirement: Working files that carry template text or unpublished content stay out of a shared remote

Step 1 SHALL list the working files that are kept out of a git remote when the repository of the project is public or readable by others: the rules file, the chapter table, the check table, the collection sheet, the basis of the budget, the progress file, the source files of figures and the records of an outside review, together with the draft.

#### Scenario: The basis of the budget is written as a file of its own

- **WHEN** the project repository is public
- **THEN** step 1 names that file among those that are not pushed

##### Example: Working files

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| not pushed | 不進 git remote | the block of step 1 |
| chapter table | 章節對照表 | the same list in the block of step 1 |
| basis of the budget | 預算依據 | the same list in the block of step 1 |
| progress file | 進度檔 | the same list in the block of step 1 |

---
### Requirement: Contributed text is kept verbatim and each assembly is a new version

Step 3 SHALL direct that text contributed by others is changed in layout only, and that the comparison between what was contributed and the assembled document is one to one in both directions, so that an entry pasted twice is reported. Step 6 SHALL direct that each assembly is saved under a new version and does not overwrite a version the user has seen.

#### Scenario: An entry of a contributed list is pasted twice during assembly

- **WHEN** the two copies both match the one contributed entry
- **THEN** the comparison of step 3 reports the extra copy

##### Example: Collection and assembly

| Element | Text that SHALL appear | Where |
| --- | --- | --- |
| layout only | 只動版面，不改字 | the block of step 3 |
| one to one | 一對一 | the block of step 3 |
| new version | 另存新版本號 | the block of step 6 |
