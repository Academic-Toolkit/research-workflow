## Problem

The second verify round on issue #45 found that the first fix round changed some rules in one place and left the old wording in another, and that two scenarios of the spec no longer agree with the skill.

## Root Cause

The first fix round changed step 4, step 5 and step 1 without rereading the report section, the check table of step 7 and the closing section, which restate the same rules. The spec scenarios for fonts and for the indent were written before the skill gained its conditions on region and on filled-in samples. The archived proposal of that round also says nine requirements were modified where ten were; an archived file is not edited, so the count is corrected here.

## Proposed Solution

- State each rule once and make the places that restate it point to it: evidence for outputs depends on what the form asks, web addresses may be left out in two named cases, a supplementary rules file overrides only the clauses that differ, baseline figures of a report are quoted from the approval, consent for an outside review covers the whole prompt.
- Bring the spec scenarios in line: the font default only on forms of agencies in Taiwan, the indent exception also for a filled-in sample when the template is silent.
- Add two requirements for behaviour the skill already has: working files that stay out of a shared remote, and contributed text that is kept verbatim with one-to-one matching and versioned assembly.
- Make the tests track the kind and length of a code fence, normalise front matter keys and line endings, check list membership in step 8 and a real link in the root README, accept a full-width space in the number patterns, and keep checked text and local paths out of failure messages.

## Non-Goals (optional)

- Another full round of six reviewers: the maintainer decided on one confirming reviewer followed by reading the pull request.
- No design document: each change is a rule with one stated answer.

## Success Criteria

- Each of rows 1 to 28 of the second verify report has a changed rule, requirement or test.
- Every added or modified Example has a test that fails before the change and passes after.
- One confirming reviewer reports no remaining contradiction among skill, spec and tests on those rows.

## Impact

- Affected specs: grant-documents
- Affected code:
  - Modified: plugins/research-grants/skills/grant-documents/SKILL.md
  - Modified: plugins/research-grants/tests/Tests/GrantDocumentsTests/GrantDocumentsTests.swift
  - Modified: plugins/research-grants/tests/Package.swift
