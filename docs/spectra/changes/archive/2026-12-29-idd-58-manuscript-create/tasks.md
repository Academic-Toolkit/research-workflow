## 1. Program

- [x] 1.1 Requirements: Markup the program does not know stops it; Numbers, tables and figures come from the analysis; A section without material is not written as if it were finished. Write the source parser of `plugins/research-manuscript/cli/Sources/ManuscriptKit`. Verification: the tests marked `Values and labels`, `Unknown markup` and `Three cases` pass.
- [x] 1.2 Requirement: References are entered into Akashic before they are cited. Write the export from Akashic, the preparation of the records and the two reference styles. Verification: the tests marked `References` pass.
- [x] 1.3 Requirement: The Word file and the PDF are made from one source and compared. Write the two renderers, the build and the check. Verification: the test marked `Two files, one source` builds an invented manuscript with the real programs and passes.
- [x] 1.4 Requirement: A returned Word file is compared with the version that was sent. Write the comparison of a returned file, including moved paragraphs and comments. Verification: the tests marked `A returned file` pass.
- [x] 1.5 Requirement: A journal format is added after the venue is chosen. Allow several formats with their own layout and sections. Verification: the test marked `Journal format` builds a PDF with numbered references.
- [x] 1.6 Requirement: Starting a manuscript folder never overwrites work. Write the command that starts a folder. Verification: the tests marked `Starting a folder` pass.

## 2. Skill, template and plugin

- [x] 2.1 Requirements: The skill is named manuscript-create and says where its work ends; The work has eight steps and starts with the tools; A section without material is not written as if it were finished. Write `plugins/research-manuscript/skills/manuscript-create/SKILL.md`. Verification: the tests marked `Front matter`, `Eight steps`, `References` and `Journal format` pass.
- [x] 2.2 Requirement: Numbers, tables and figures come from the analysis. Write the template folder with its R functions. Verification: the test marked `R functions` runs them with the C locale, and the template builds and passes the check.
- [x] 2.3 Requirement: The plugin is registered in the marketplace and listed in the READMEs. Verification: the test marked `Registration` passes, and the existing tests of the repository pass as before.

## 3. Acceptance

- [x] 3.1 Requirement: The Word file and the PDF are made from one source and compared. Set a real manuscript outside this repository with the program. Verification: the PDF holds the same text as the PDF made earlier by the scripts written for that manuscript; only the place of one page break differs, because a statistic is no longer broken over two lines.
