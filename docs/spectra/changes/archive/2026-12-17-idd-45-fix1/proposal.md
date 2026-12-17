## Problem

The first verify round on issue #45 found that the grant-documents skill contradicts itself in several places, that some of its rules produce a wrong document when followed, and that the spec does not state behaviour the skill has.

## Root Cause

The skill was rewritten from a funder-specific text, and its rules were not checked against each other for cases the original never met (a template that fixes only one script's font, a name shared by two groups, a report without a collection step, outputs that carry no acknowledgment). The first spec named only ten properties and left the figure, budget and outside-review rules unstated. The tests matched phrases by line prefix, so text inside a code fence counted as a heading.

## Proposed Solution

- Rewrite the affected rules of the skill so that each case has one answer: fonts per script and region, evidence per kind of output, groups that share a name merged, listed items of a single-author report recorded in the check table, consent before anything is sent to another model, no access tokens in web addresses, figures measured at their placed width.
- State the exceptions and the missing behaviour in the spec: nine requirements modified, two added.
- Make the tests read headings outside code fences only, require exactly eight steps, follow the number patterns of the spec, check the README link and a non-empty version.
- Limit the ignore rule to the new package and state the compiler version the tests need.

## Non-Goals (optional)

- Funder-specific plugins adding their pointer to this skill: tracked in their own repositories.
- Tests that prove meaning rather than text. The checks stay text checks; the limit is stated in the test file.
- No design document: each change is a rule with one stated answer.

## Success Criteria

- Each finding of rows 1 to 26 of the first verify report has a changed rule, a changed requirement or a changed test.
- Every added or modified Example has a test that fails before the change and passes after.
- A second verify round reports no blocking finding.

## Impact

- Affected specs: grant-documents
- Affected code:
  - Modified: plugins/research-grants/skills/grant-documents/SKILL.md
  - Modified: plugins/research-grants/tests/Tests/GrantDocumentsTests/GrantDocumentsTests.swift
  - Modified: plugins/research-grants/tests/Package.swift
  - Modified: plugins/research-grants/README.md
  - Modified: .gitignore
