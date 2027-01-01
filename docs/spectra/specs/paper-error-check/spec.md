# paper-error-check Specification

## Purpose

Defines the text contract of the `paper-error-check` skill in the research-replication plugin: how a claim that a paper, a formula or an author's program is wrong is checked before anyone is told. It exists because such a claim is hard to take back and its first wording is often stronger than the evidence.

## Requirements

### Requirement: Every claim goes through five steps

The skill SHALL split the input into single claims and SHALL take each through five numbered steps: find the original text and look at the page, compute it again in another way, look for the most reasonable explanation in the author's favour, ask what is affected, and rewrite the claim so that the evidence carries it.

#### Scenario: A claim that rests on a matching number

- **WHEN** the only evidence is that leaving out a term reproduces the printed number
- **THEN** the skill leads to 只是推論 and to a question, not to a statement that the author left it out

##### Example: The five steps

| Number | Starts with |
| --- | --- |
| 1 | 找到原文 |
| 2 | 另外算一次 |
| 3 | 替作者找最合理的解釋 |
| 4 | 問影響到哪裡 |
| 5 | 改寫成證據撐得住的句子 |

---
### Requirement: There are exactly four conclusions

The skill SHALL give each claim one of 確認, 部分成立, 只是推論 and 推翻, SHALL say that no other grade is added, and SHALL choose 只是推論 when 確認 and 只是推論 cannot be told apart.

#### Scenario: A doubtful case

- **WHEN** the reader cannot tell a confirmed claim from an inference
- **THEN** the conclusion is 只是推論

##### Example: The list of conclusions

| Conclusion | Given when |
| --- | --- |
| 確認 | the text was found, it was computed again, and no explanation in the author's favour holds |
| 部分成立 | the core holds but the range, the size or one item says too much |
| 只是推論 | the numbers fit a cause, but no program or statement of the author proves it |
| 推翻 | the text does not say so, or the paper is right after computing again |

---
### Requirement: Nothing is sent

The skill SHALL hand drafts of letters and issues to the user and SHALL NOT contact the author or open an issue in the author's repository. Each claim SHALL list what cannot be said.

#### Scenario: A request to write to the author

- **WHEN** the user asks for a letter about a claim
- **THEN** the skill checks the claim first and returns a draft

##### Example: Output for each claim

| Field | Present |
| --- | --- |
| 編號與結論 | yes |
| 原文在哪裡 | yes |
| 白話說明 | yes |
| 影響 | yes |
| 證據 | yes |
| 不能說的部分 | yes |
