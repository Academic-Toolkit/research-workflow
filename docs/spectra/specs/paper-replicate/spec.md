# paper-replicate Specification

## Purpose

Defines the text contract of the `paper-replicate` skill in the research-replication plugin, the method page and templates it ships with, and the fictional paper that demonstrates it. It exists so that anyone can reproduce the simulation study of a paper with margins fixed before the results are seen, and without access to another project.

## Requirements

### Requirement: The skill works without another project

The skill SHALL carry the definitions and templates it needs: `references/method.md`, `references/discrepancies.md`, `references/chance.R`, `templates/paper.json` and `templates/SPEC.md`. When the project has its own `docs/method.md`, that file SHALL take precedence. When it has none, the skill SHALL direct the reader to ask the user where the replication goes before creating files. The skill SHALL NOT require a particular statistics package or language.

#### Scenario: A project without a method page

- **WHEN** the project folder has no `docs/method.md`
- **THEN** the skill tells the reader to use the bundled rules and to ask the user which folder to use

##### Example: Files that the skill names

| File | Where it is named |
| --- | --- |
| `references/method.md` | 開始之前 |
| `templates/paper.json` | 開始之前 |
| `templates/SPEC.md` | 開始之前 |
| `references/discrepancies.md` | step 7 |
| `${CLAUDE_PLUGIN_ROOT}/scripts/replication` | step 7 |

---
### Requirement: Margins are fixed before the simulation runs

The skill SHALL lay out nine numbered steps. The step that fixes the margins and the criteria of the conclusions SHALL come before the step that runs the simulation and SHALL require a commit in between. The skill SHALL state that margins set after seeing results are marked `afterRun`, and that margins, seeds and replications are not changed to make a cell pass. Before the run, the skill SHALL have the reader compare each margin with the error of the paper's number, which no number of new replications removes, and SHALL have the reader choose the number of new replications from the margins. The formula in the skill SHALL include rounding and SHALL cover means as well as proportions. For proportions with fewer than ten expected events it is not accurate, and the skill SHALL point to `references/chance.R`, which applies the rule of the command. The skill SHALL separate three cases: cells that can never be 一致, cells that can but with a chance below 80%, and cells where more replications reach 3 standard errors.

#### Scenario: A user asks to widen a margin after the run

- **WHEN** three cells miss the margin by a little and the user asks to widen it
- **THEN** the skill tells the reader that margins are not changed for that reason and that a margin set afterwards is marked `afterRun`

#### Scenario: Too few new replications

- **WHEN** a margin is less than 3 standard errors of the difference and more replications would change that
- **THEN** the skill tells the reader to raise the number of replications before the run

##### Example: Margin divided by the part of the error that comes from the paper

| Ratio | What the specification says |
| --- | --- |
| below 1.645 | never 一致, whatever the number of new replications |
| 1.645 to 3 | the chance that is left |
| above 3 | the number of new replications that reaches 3 |

##### Example: The nine steps

| Number | Heading contains |
| --- | --- |
| 1 | 做得成 |
| 2 | 寫規格 |
| 3 | 依公式實作 |
| 4 | 跑之前訂好門檻 |
| 5 | 跑模擬 |
| 6 | 作者的程式對照 |
| 7 | 逐格判定 |
| 8 | 整理發現 |
| 9 | 結束前的檢查 |

---
### Requirement: The method page defines four levels and four verdicts

`references/method.md` SHALL define the four levels (formula, same data, table, conclusions), the four verdicts, the standard error of a difference, how a margin is chosen and recorded, the columns of `comparison.csv`, and how to run the command for one paper and for a folder of papers. It SHALL show how to write `comparison.csv` from R.

#### Scenario: A reader who has only the plugin

- **WHEN** the reader wants to know what 精度不足 means
- **THEN** the method page answers without a link to another project

##### Example: Terms on the method page

| Group | Terms |
| --- | --- |
| levels | 公式, 同資料對照, 表格, 結論 |
| verdicts | 一致, 差距微小, 精度不足, 不一致 |
| R | `write.csv`, `row.names = FALSE` |

---
### Requirement: A fictional paper shows a complete replication

`examples/fictional-paper/` SHALL hold an invented paper, marked as invented in its first lines, and its complete replication: specification, margins, simulation in R without extra packages, results and report. The report SHALL hold each of the four verdicts at least once. The text SHALL explain how the differing cells were traced.

#### Scenario: Running the example

- **WHEN** `replication check` runs on the folder of the fictional paper
- **THEN** it reports that the files are up to date

##### Example: Content of the example

| Checked | Expected |
| --- | --- |
| first lines of `PAPER.md` | contain 虛構 |
| counts of the four verdicts | each greater than zero |
| a new run of `simulate.R` | writes the same `comparison.csv` |

---
### Requirement: The plugin names no real paper as wrong

No text of the plugin SHALL say of a real paper that it has an error, and no text SHALL state results of replications that are not published. Examples in the skills use invented cases.

#### Scenario: Reading an example sentence

- **WHEN** a sentence of a skill describes an error in a paper
- **THEN** the paper is the fictional one or is not identified

##### Example: Text checked by the tests

| Checked | Expected |
| --- | --- |
| every text file of the plugin | no absolute path of a home folder |
| every DOI in the plugin | starts with `10.0000/` or is a placeholder |

---
### Requirement: The plugin is registered

The plugin SHALL be listed in `.claude-plugin/marketplace.json` and in the table of the repository's README, with the same version in `plugin.json` and in the marketplace entry. Its README SHALL say how the command is obtained on each platform and that Windows was not tested.

#### Scenario: Looking for the plugin

- **WHEN** a user reads the table of plugins in the README
- **THEN** it has a row that links to `plugins/research-replication`

##### Example: Registration

| Checked | Expected |
| --- | --- |
| `plugin.json` | name research-replication, license MIT |
| marketplace entry | source `./plugins/research-replication`, same version |
| repository README | a row and an install command |
