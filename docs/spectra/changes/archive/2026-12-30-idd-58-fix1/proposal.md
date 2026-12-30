## Why

The first verify round of issue 58 found that the check could pass two files that say different things, could fail two files that agree, and read a returned Word file with too little care. The layout, the changes made to reference records, and the cases that stop the program were in no requirement.

## What Changes

- The check gives every paragraph of the Word file whole lines of the PDF, in order, and allows a break only where a table or a figure begins.
- A build notes the state of its source before it reads it and stops when a file changes meanwhile. A build that was cut off does not keep the next one from running.
- Two authors inside parentheses are joined by "&" in both files, and names that begin with a letter such as Ø stand in the same place in both.
- A returned Word file is read under its own name and within limits of size and depth; symbols, embedded documents and an edited page header are listed.
- More markup of other languages stops the program. The check before submission fails while the title page is still the one of the template. The check of statistics sees `t(118)` and `R²`.
- Step 1 also loads the skill with the text rules of APA. The version of another program or of a manual in the same sentence is not taken for the version of the software that is cited.
- Four requirements are new: the APA layout, the changes made to a record, the cases that stop the program, and files that come from someone else.

## Non-Goals

- The order of two works in one pair of parentheses that both shorten to the same names with "et al.".
- Journal formats that need BibTeX or natbib.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `manuscript-create`: what the check compares, how a build treats a source that changes, what stops the program, how files from others are read, and the layout and the records

## Impact

- Affected specs: `manuscript-create`
- Affected code:
  - Modified: plugins/research-manuscript/cli/Sources/ManuscriptKit
  - Modified: plugins/research-manuscript/cli/Sources/research-manuscript/Main.swift
  - Modified: plugins/research-manuscript/cli/Tests/ManuscriptKitTests
  - Modified: plugins/research-manuscript/bin/research-manuscript
  - Modified: plugins/research-manuscript/skills/manuscript-create
  - Modified: plugins/research-manuscript/README.md
