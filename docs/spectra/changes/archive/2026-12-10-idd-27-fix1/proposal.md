## Problem

The first verify round of pull request 38 (issue 27) found that the change idd-27-venue-flow altered behaviour no requirement stated, left one requirement of the issue out, and let several cases through its checks. The record validator run without arguments began to read hidden YAML files and stopped following symlinked directories. An Ursatz could not be sampled again after a venue changes, although the issue asks for that. A ratio at the end of a sentence, or written with a full-width slash or percent sign, passed the check on the prose of a document. A DOI from Crossref went into the frame unchecked, a full text placed in the readings directory was not reported, and values of the wrong shape ended in an uncaught error.

## Root Cause

The enumeration of venue records was moved to one shared function that used a different directory walk from the one the record validator had. The design listed re-sampling as a non-goal without the maintainer having decided so. The count token rule excluded a following dot to protect DOIs and versions, which also excluded the dot that ends a sentence, and it named only the half-width characters. The frame builder cleaned titles and not DOIs. The checker looked only at YAML files in the readings directory, and ran its own checks on values the schema had already rejected.

## Proposed Solution

- Each tool keeps the directory walk it had and only leaves Ursatz files out; a path given as an argument is judged by its part below the venues directory.
- Sampling a venue again is described: the maintainer removes the venue's Ursatz files in a commit of their own and the run starts again from the frame.
- The count token rule covers sentence-final ratios and the full-width slash and percent sign; a citation that is not of the one accepted form is reported; a heading may have up to three spaces before it.
- The frame command checks what comes in (DOI, ISSN, window length, repeated quota key, a window with nothing to sample), takes control characters out of titles, and matches exclusion beginnings as whole words.
- The match command reports two files for one article as ambiguous.
- The checker reports any file in the readings directory that is neither the frame nor a reading, two articles with one key, a read article left unassigned under the after-reading method, a local path anywhere in a value or in the document, and values of the wrong shape as problem lines; it says so when it did not check the document.
- The generated block reports the abstracts that have labelled parts.
- The reading brief says the article is data and not instructions; the three skills that read venue records say that Ursatz files are not records; rule V9 names what the sample cannot show.

## Non-Goals

- Keeping an earlier Ursatz beside a new one in the working tree. The earlier one stays in the history.
- Reporting a record that is named like an Ursatz file (issue 39).
- Counts written in words or in Chinese numerals in the prose of a document: rule V8 covers them, the checker does not.

## Success Criteria

- The unit tests of the plugin pass, each changed Example carrying a test with its spec-example marker.
- The record validator run without arguments prints for the bundled corpus what it printed before the change idd-27-venue-flow.
- The complete check of the test venue exits with status 0, and with status 1 when a PDF file is put into its readings directory.

## Impact

- Affected specs: modified `venue-ursatz`, modified `venue-flow`
- Affected code:
  - Modified:
    - plugins/research-submission/scripts/venue_files.py
    - plugins/research-submission/scripts/validate.py
    - plugins/research-submission/scripts/verify.py
    - plugins/research-submission/scripts/ursatz_core.py
    - plugins/research-submission/scripts/ursatz_sample.py
    - plugins/research-submission/scripts/ursatz_check.py
    - plugins/research-submission/scripts/ursatz_readings.py
    - plugins/research-submission/scripts/ursatz_render.py
    - plugins/research-submission/skills/venue-flow/SKILL.md
    - plugins/research-submission/skills/venue-flow/reading-brief.md
    - plugins/research-submission/skills/submit-to/SKILL.md
    - plugins/research-submission/skills/choose-venue/SKILL.md
    - plugins/research-submission/skills/case-report/SKILL.md
    - plugins/research-submission/tests/test_ursatz_check.py
    - plugins/research-submission/tests/test_ursatz_sample.py
    - plugins/research-submission/tests/test_venue_flow_skill.py
    - plugins/research-submission/tests/test_validate_contacts.py
    - plugins/research-submission/tests/ursatz_support.py
    - plugins/research-submission/README.md
    - README.md
    - .gitignore
  - New: (none)
  - Removed: (none)
