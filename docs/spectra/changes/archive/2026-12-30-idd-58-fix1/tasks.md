## 1. Program

- [x] 1.1 Requirement: The Word file and the PDF are made from one source and compared. Give each paragraph whole lines of the PDF in order, note the source before it is read, and let a build run after one that was cut off. Verification: the tests marked `Two files, one source` build two manuscripts whose sentences differ only in the place of one word, one with a table before the last short line of a paragraph, and one whose source is saved during the build.
- [x] 1.2 Requirement: A returned Word file is compared with the version that was sent. List symbols, embedded documents and an edited page header, and match paragraphs of a file saved by LibreOffice. Verification: the tests marked `A returned file` pass.
- [x] 1.3 Requirement: Files that come from someone else are read as data. Read the file that was named, and limit its size and depth. Verification: the tests marked `Files from others` pass.
- [x] 1.4 Requirements: Markup the program does not know stops it; What would be set or read wrongly stops the program; Numbers, tables and figures come from the analysis. Stop more markup of other languages, keep manuscript.json inside its folder, and list numbers in the title. Verification: the tests marked `Unknown markup`, `Cases that stop` and `Values and labels` pass.
- [x] 1.5 Requirements: A record is changed only in how it is presented; References are entered into Akashic before they are cited. Order names that begin with a letter such as Ø. Verification: the tests marked `Changes to a record` and `Software versions` pass.

## 2. Skill and template

- [x] 2.1 Requirements: Both files of the APA format have the APA page layout; A section without material is not written as if it were finished. Join two authors inside parentheses by "&", and make the title page an open item. Verification: the tests marked `APA layout` and `Three cases` pass, and the check before submission fails on the untouched template.
- [x] 2.2 Requirements: The work has eight steps and starts with the tools; A journal format is added after the venue is chosen. Check biblatex-apa, and say which journal files cannot be used. Verification: the tests marked `Eight steps` and `Journal format` pass.
