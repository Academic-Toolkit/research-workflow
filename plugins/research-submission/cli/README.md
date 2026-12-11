# research-submission (Swift)

The tools of the research-submission plugin as one Swift executable, `research-submission`, one subcommand per
former Python script. **macOS only** (macOS 14 or later).

| Subcommand | Replaces | Network |
|---|---|---|
| `title-census` | `scripts/title_census.py` | none (reads pages saved through safari-browser) |
| `validate` | `scripts/validate.py` | none |
| `verify` | `scripts/verify.py` | fetches the records' primary sources |
| `venue-table` | `scripts/venue_table.py` | none |
| `venue-topic-scan` | `scripts/venue_topic_scan.py` | OpenAlex |
| `sample-review-times` | `scripts/sample_review_times.py` | Crossref, publishers, Europe PMC; safari-browser for MDPI |
| `check-marketplace` | `scripts/check_marketplace.py` | none |

Each subcommand takes the same options as the script it replaces and prints the same output on the same inputs; the
known differences are listed below. Until a signed release of the binary exists, the skills keep calling the Python
scripts (issue #42).

## Build and test

```bash
swift build
swift test
.build/debug/research-submission --help
```

The commands that read the corpus find the plugin folder from `RESEARCH_SUBMISSION_ROOT`, otherwise from the nearest
folder above the executable that holds `venues/` and `schema/`.

## Distribution

Users get a Developer ID–signed, notarized universal binary from a GitHub release; they need no Swift toolchain. The
signing identity and the notary profile are read from the environment (`DEVELOPER_ID`, `NOTARY_PROFILE`) and are never
written into this repository.

## Known differences from the Python scripts

- A usage error exits 64 (ArgumentParser) where argparse exited 2, and abbreviated options (`--ex` for `--examples`)
  are not accepted.
- YAML with a repeated key is refused (Yams); PyYAML kept the last value. No record in the corpus has one.
- `validate` prints a YAML mapping key that is not a string (for example `2026:`) as a string.
- Where a script crashed with a Python traceback, the subcommand prints the final error line and exits 1.
- `verify` reproduces the text extractor of Python 3.13.5's `html.parser`, so stored hashes stay comparable.

## Regenerating the HTML entity table

`Sources/ResearchSubmissionKit/HTMLEntities.swift` is generated from Python's `html.entities.html5`,
`html._invalid_charrefs` and `html._invalid_codepoints`, so that unescaping matches `html.unescape`. Regenerate it
only when Python's tables change:

```python
import html, html.entities
def lit(s):
    return '"' + ''.join(('\\' + c) if c in '"\\' else (c if 0x20 <= ord(c) < 0x7f else '\\u{%x}' % ord(c)) for c in s) + '"'
t = html.entities.html5
out = ["// Generated from Python's html.entities.html5 so that unescaping matches html.unescape exactly.",
       "// Do not edit by hand; regenerate with the snippet in cli/README.md.", "",
       "enum HTMLEntities {", "    static let html5: [String: String] = ["]
out += [f"        {lit(k)}: {lit(t[k])}," for k in sorted(t)]
out += ["    ]", "}", "", "extension HTMLEntities {", "    static let invalidCharrefs: [UInt32: String] = ["]
out += [f"        0x{k:x}: {lit(v)}," for k, v in sorted(html._invalid_charrefs.items())]
cps = sorted(html._invalid_codepoints)
out += ["    ]", "    static let invalidCodepoints: Set<UInt32> = ["]
out += ["        " + ", ".join(f"0x{c:x}" for c in cps[i:i + 8]) + "," for i in range(0, len(cps), 8)]
out += ["    ]", "}", ""]
open("Sources/ResearchSubmissionKit/HTMLEntities.swift", "w").write("\n".join(out))
```
