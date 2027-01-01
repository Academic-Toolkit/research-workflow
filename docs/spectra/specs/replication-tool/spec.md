# replication-tool Specification

## Purpose

Defines the `replication` command of the research-replication plugin: which folders and files it reads, the verdict it gives to each cell of a paper's table, how it fails, and how a user obtains it on each platform. It exists so that two people with the same files get the same report, whichever language they wrote their simulation in.

## Requirements

### Requirement: The command handles one paper or a folder of papers

`replication write [folder]` SHALL write the reports and `replication check [folder]` SHALL compare them with the files on disk without writing. Without a folder, the current folder is used. When the folder itself holds `paper.json`, only `results/agreement.md` of that paper is produced. Otherwise every folder one level below that holds `paper.json` gets its `results/agreement.md`, and the folder gets `STATUS.md`. A link to another paper in the same folder SHALL be left out, so that no paper counts twice. When neither is the case, the command SHALL stop with an error and SHALL NOT write a file. `check` SHALL exit with 1 when a report is out of date.

#### Scenario: The folder of one paper

- **WHEN** `replication write` runs in a folder that holds `paper.json`
- **THEN** it writes `results/agreement.md` and no `STATUS.md`

#### Scenario: A folder without papers

- **WHEN** neither the folder nor the folders one level below it hold `paper.json`
- **THEN** the command exits with 1, says that no `paper.json` was found, and writes nothing

##### Example: Which files are produced

| Content of the folder | Files |
| --- | --- |
| `paper.json` | `results/agreement.md` |
| `a-2025/paper.json` | `a-2025/results/agreement.md`, `STATUS.md` |
| `a-2025/paper.json` and a link `latest` to `a-2025` | `a-2025/results/agreement.md`, `STATUS.md` |
| nothing | none, exit status 1, message contains 找不到 paper.json |

---
### Requirement: Each cell gets one of four verdicts

The command SHALL compare each cell of the paper's table with the new result. The standard error of the difference SHALL count the simulation error of both sides and the rounding of the printed number. Two questions decide the verdict: whether a difference is detected, with a critical value corrected for the number of cells so that the overall error rate is 5%, and whether the 90% interval of the difference lies inside the margin.

For a proportion, the interval SHALL be the one of Newcombe (1998): a Wilson interval for each side, combined. The pooled standard error assumes that both sides are equal, so it SHALL be used only for the first question. When the true difference equals the margin, the interval SHALL lie inside the margin in about 5% of the cases. A cell SHALL be reported as limited by the paper only when no number of new replications can make it 一致; for a proportion this SHALL depend on the paper's number alone. The report SHALL NOT say that more replications cannot change the verdict, and SHALL print the interval of each cell that it lists.

#### Scenario: Few replications do not earn agreement

- **WHEN** no difference is detected and the interval of the difference is wider than the margin
- **THEN** the verdict is 精度不足, not 一致

#### Scenario: Both sides print 1.000

- **WHEN** a coverage is 1.000 on both sides after 20 replications each and the margin is .02
- **THEN** the verdict is 精度不足, because 20 successes only show that the proportion is above about .86

##### Example: Proportions at the edge, margin .02

| Paper | New result | Verdict |
| --- | --- | --- |
| 1.000 of 20 | 1.000 of 20 | 精度不足, limited by the paper |
| 0.000 of 10,000 | 0.000 of 20 | 精度不足, not limited by the paper |
| 0.000 of 10,000 | 0.000 of 100,000 | 一致 |

##### Example: The four verdicts

| Difference detected | Interval inside the margin | Verdict |
| --- | --- | --- |
| no | yes | 一致 |
| yes | yes | 差距微小 |
| no | no | 精度不足 |
| yes | no | 不一致 |

---
### Requirement: The command reads files written by common tools and names what is wrong

`comparison.csv` SHALL be read when it was written by `write.csv` of R with `row.names = FALSE` (quoted header, `NA` for a missing `mcse`, `1e+05` for 100000) and when it has Windows line endings or a byte order mark. A row that breaks a rule, and a second row for the same table, cell and metric, SHALL stop the command with the number of the line in the file, empty lines included in the count. A missing or wrong field of `paper.json` SHALL stop the command with the path of the field; so SHALL a margin that is negative or zero, a margin that is only relative for a cell whose number in the paper is 0, and a field name of a margin that is not known. No row SHALL be skipped. Cells of the kind `exact` need no counts of replications.

#### Scenario: A file written by R

- **WHEN** the same table is written by `write.csv` and by hand
- **THEN** both are read as the same cells

##### Example: Input that is read and input that is refused

| Input | Result |
| --- | --- |
| header in double quotes, `mcse` is `NA`, `reps` is `1e+05` | read; no `mcse`, 100000 replications |
| `\r\n` line endings after a byte order mark | read |
| `paper_reps` is `1.5`, `0`, `-3` or `NA` | refused, message contains 第 2 行 |
| `paper` is `NA` | refused, message contains 第 2 行 |
| a line break inside double quotes | read as part of the field |
| two rows for the same table, cell and metric | refused, message names both lines |
| a double quote that is not closed | refused, message contains 引號 |
| `paper.json` without the basis of the margin `coverage` | refused, message contains `metrics.coverage.basis` |
| a margin with `relatve` in place of `relative` | refused, message contains `relatve` |

---
### Requirement: The reports fit any project

The text of the reports SHALL NOT name a statistics package, a repository or a path that only one project has, apart from the public page of the method, which is linked by its full address.

Text that comes from the user's files SHALL NOT break a table of a report. The report SHALL say when a metric has a margin but no cell, when `paper.json` has margins but there are no results yet, and how many of the paper's numbers have more decimals than `digits` says.

#### Scenario: A name with a vertical bar

- **WHEN** the name of a cell is `P(|t| > 1.96)`
- **THEN** its row has as many columns as the header

#### Scenario: A report in someone else's repository

- **WHEN** a report is read outside this repository
- **THEN** the link to the method still opens

##### Example: Text of a report

| Checked text | Expected |
| --- | --- |
| the line under the title | names `replication` and links to `skills/paper-replicate/references/method.md` at github.com |
| the list of packages in `STATUS.md` | starts with 使用的套件 |

---
### Requirement: The command is obtained safely on each platform

`scripts/replication` SHALL pass its arguments to the tool and SHALL exit with the tool's status. It SHALL keep the tool in a cache folder of the user, one folder per version, system and processor, SHALL say how to choose another folder when it cannot write there, and SHALL NOT write into the plugin folder. On macOS it SHALL download the version it names from this repository's GitHub release, never `latest`, and SHALL run it only after both the SHA-256 and the signature are as expected; when either is not, it SHALL stop and SHALL NOT fall back to another source. When the download itself fails and Swift can be used, it SHALL build the tool from the bundled source and say so. On macOS `/usr/bin/swift` without developer tools does not count as Swift. On other systems it SHALL build from the bundled source. Where Swift is needed and missing, it SHALL stop with a message that tells how to install it. A failed attempt SHALL leave no tool in the cache.

#### Scenario: The downloaded file is not the expected one

- **WHEN** the SHA-256 or the signature of the download differs from what is expected
- **THEN** the command exits with 1, says which check failed, and the cache holds no tool

#### Scenario: No Swift on Linux

- **WHEN** the command runs for the first time on a system without Swift that is not macOS
- **THEN** it exits with 1 and the message contains the address of the installation page

##### Example: How the tool is obtained

| System | Situation | Result |
| --- | --- | --- |
| any | the version is in the cache | runs it, no download, no build |
| macOS | download passes both checks | runs it; the next run does not download |
| macOS | SHA-256 differs | exit 1, cache empty, no build |
| macOS | signature differs | exit 1, cache empty, no build |
| macOS | download fails, Swift installed | says so, builds, runs |
| macOS | download fails, no Swift, or only `/usr/bin/swift` without developer tools | exit 1, names both ways out |
| macOS | download fails, Swift installed, build fails | exit 1, names both ways out, cache empty |
| any | the cache cannot be written, or `HOME` is not set | exit 1, message contains `REPLICATION_CACHE` |
| Linux | no Swift | exit 1, message contains `https://www.swift.org/install` |
| Linux | build fails | exit 1, cache empty |
