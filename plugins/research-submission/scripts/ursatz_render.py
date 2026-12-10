#!/usr/bin/env python3
"""The generated block of an Ursatz document, the comparison of second readings with first
readings, and the checks on the document around the block.

Every count a reader of the document sees is printed here, from the sample list and the readings.
Specified in docs/spectra/specs/venue-ursatz (requirements on the document and on second readings).
"""
import math
import re
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ursatz_core as core  # noqa: E402
import ursatz_patterns as patterns_of  # noqa: E402
import ursatz_readings as readings_of  # noqa: E402

START = "<!-- ursatz:generated:start -->"
END = "<!-- ursatz:generated:end -->"
CITATION = re.compile(r"\(pattern ([^)\s]+)\)")
ANY_CITATION = re.compile(r"\(\s*patterns?\b[^)]*\)", re.IGNORECASE)
HEADING = re.compile(r"^ {0,3}(#{1,6})\s+(.*)$")
URSATZ_HEADING = re.compile(r"Ursatz(?![A-Za-z])")
MAX_LISTED = 5
count_tokens = core.count_tokens


# ---------------------------------------------------------------- second readings

def second_readings_needed(read):
    """The smaller of: the articles read, and the larger of 2 and a fifth of them rounded up."""
    return min(read, max(2, math.ceil(read / 5)))


def required_second(listed, rows):
    """{type: [DOIs]}: the read articles of each type that come last in the order of the frame."""
    position = {row["doi"]: index for index, row in enumerate(rows)}
    out = {}
    for article_type in patterns_of.types_in_order(listed):
        read = [a["doi"] for a in listed.get("articles") or []
                if isinstance(a, dict) and a.get("type") == article_type and a.get("status") == "read"
                and a.get("doi") in position]
        read.sort(key=position.get)
        needed = second_readings_needed(len(read))
        out[article_type] = read[len(read) - needed:] if needed else []
    return out


def compare(first, second):
    """How far two readings of one article agree, on section kinds and on the function of each paragraph."""
    a, b = first.get("sections") or [], second.get("sections") or []
    result = {"comparable": len(a) == len(b), "sections": 0, "kinds_agree": 0, "sections_not_comparable": 0,
              "paragraphs": 0, "functions_agree": 0, "ideas_same_paragraphs": 0, "first_roles_agree": 0}
    if not result["comparable"]:
        return result
    for one, two in zip(a, b):
        result["sections"] += 1
        result["kinds_agree"] += one.get("kind") == two.get("kind")
        if one.get("paragraphs") != two.get("paragraphs"):
            result["sections_not_comparable"] += 1
            continue
        mine = readings_of.covering_functions(first, one.get("n"))
        theirs = readings_of.covering_functions(second, two.get("n"))
        for paragraph in range(1, (one.get("paragraphs") or 0) + 1):
            result["paragraphs"] += 1
            result["functions_agree"] += mine.get(paragraph) is not None and mine.get(paragraph) == theirs.get(paragraph)
        # the ideas both readers cut the same way, and whether they open with the same role
        spans = {tuple(i.get("paragraphs") or []): i for i in second.get("ideas") or [] if i.get("section") == two.get("n")}
        for idea in first.get("ideas") or []:
            other = spans.get(tuple(idea.get("paragraphs") or []))
            if idea.get("section") == one.get("n") and other is not None:
                result["ideas_same_paragraphs"] += 1
                result["first_roles_agree"] += bool(idea.get("roles")) and (idea.get("roles") or [None])[0] == (other.get("roles") or [None])[0]
    return result


# ---------------------------------------------------------------- the generated block

def _number(value):
    return str(int(value)) if float(value).is_integer() else f"{value:.1f}"


def _table(header, rows):
    lines = ["| " + " | ".join(header) + " |", "| " + " | ".join("---" for _ in header) + " |"]
    lines += ["| " + " | ".join(str(cell) for cell in row) + " |" for row in rows]
    return lines


def render_block(listed, rows, first, second):
    """The text of the generated block: the same bytes for the same files."""
    frame = listed.get("frame") or {}
    window = listed.get("window") or {}
    scheme = listed.get("scheme") or {}
    articles = [a for a in listed.get("articles") or [] if isinstance(a, dict)]
    types = patterns_of.types_in_order(listed)
    excluded = dict(frame.get("excluded") or {})
    excluded_text = ", ".join(f"{reason} {excluded[reason]}" for reason in core.EXCLUSION_REASONS if reason in excluded)
    lines = [
        "### Sample", "",
        f"- Frame: {frame.get('works')} works from Crossref for the ISSN {frame.get('issn')}, "
        f"published from {window.get('from')} to {window.get('until')}, retrieved on {frame.get('retrieved_at')}.",
        f"- Left out of the frame's candidates: {excluded_text or 'none by title'}; "
        f"without an issue {frame.get('without_issue')}.",
        f"- Order: seed {listed.get('seed')}. Article types: method `{(listed.get('type_assignment') or {}).get('method')}`.",
        f"- Scheme: version {scheme.get('version')}, {scheme.get('status')}. "
        f"Roles from {((scheme.get('roles') or {}).get('source') or {}).get('plugin')} "
        f"{((scheme.get('roles') or {}).get('source') or {}).get('version')}.",
        f"- A pattern is common when at least {patterns_of.MIN_APPLICABLE} articles are applicable and the share "
        f"that pass is at least {listed.get('threshold')}.",
        "",
    ]
    lines += _table(["Quota key", "Quota"], [[key, quota] for key, quota in (listed.get("quotas") or {}).items()])
    lines.append("")
    lines += _table(["Article type"] + list(core.STATUSES),
                    [[t] + [sum(1 for a in articles if a.get("type") == t and a.get("status") == s)
                            for s in core.STATUSES] for t in types])
    lines.append("")

    evaluated = patterns_of.evaluate_all(listed, first)
    titles = {"common": "Common", "other": "Other patterns",
              "counts-only": f"Counts only (fewer than {patterns_of.MIN_APPLICABLE} applicable articles)"}
    for article_type in types:
        mine = [e for e in evaluated if e["type"] == article_type]
        if not mine:
            continue
        lines += [f"### Patterns: {article_type}", ""]
        for name in ("common", "other", "counts-only"):
            group = [e for e in mine if e["class"] == name]
            if not group:
                continue
            lines += [f"{titles[name]}", ""]
            table = []
            for e in group:
                failing = e["failing"]
                shown = ", ".join(core.key_of(doi) for doi in failing) if len(failing) <= MAX_LISTED else str(len(failing))
                table.append([e["id"], e["level"], f"{e['n']}/{e['N']}", e["statement"], shown or "none"])
            lines += _table(["Id", "Level", "Pass", "Statement", "Applicable articles that fail"], table)
            lines.append("")

    lines += ["### Quantities", ""]
    quantity_rows = []
    for article_type in types:
        read = [first[a["doi"]] for a in articles if a.get("type") == article_type and a.get("status") == "read"
                and a.get("doi") in first]
        if not read:
            continue
        values = {"pages": [r.get("pages") for r in read], "sections": [len(r.get("sections") or []) for r in read]}
        for name in ("tables", "figures", "references"):
            values[name] = [(r.get("quantities") or {}).get(name) for r in read]
        for name, numbers in values.items():
            numbers = [n for n in numbers if isinstance(n, int) and not isinstance(n, bool)]
            if numbers:
                quantity_rows.append([article_type, len(numbers), name, _number(statistics.median(numbers)),
                                      min(numbers), max(numbers)])
    lines += _table(["Article type", "Articles read", "Quantity", "Median", "Smallest", "Largest"], quantity_rows)
    lines.append("")

    lines += _table(["Article type", "Articles read", "Abstracts with labelled parts"],
                    [[t, n, k] for t, n, k in (
                        (t, len(read), sum(1 for r in read if (r.get("quantities") or {}).get("abstract_structured") is True))
                        for t, read in ((t, [first[a["doi"]] for a in articles if a.get("type") == t
                                             and a.get("status") == "read" and a.get("doi") in first]) for t in types))
                     if n])
    lines.append("")

    lines += ["### Labelled `other`", ""]
    other_rows = []
    for article_type in types:
        read = [first[a["doi"]] for a in articles if a.get("type") == article_type and a.get("status") == "read"
                and a.get("doi") in first]
        other_rows.append([article_type,
                           sum(1 for r in read for s in r.get("sections") or [] if s.get("kind") == "other"),
                           sum(1 for r in read for i in r.get("ideas") or [] if i.get("function") == "other")])
    lines += _table(["Article type", "Sections", "Ideas"], other_rows)
    lines.append("")

    lines += ["### Agreement of second readings", ""]
    agreement_rows = []
    for article_type in types:
        pairs = [(first[a["doi"]], second[a["doi"]]) for a in articles
                 if a.get("type") == article_type and a.get("doi") in first and a.get("doi") in second]
        results = [compare(one, two) for one, two in pairs]
        agreement_rows.append([
            article_type, len(results), sum(1 for r in results if not r["comparable"]),
            sum(r["sections"] for r in results), sum(r["kinds_agree"] for r in results),
            sum(r["sections_not_comparable"] for r in results),
            sum(r["paragraphs"] for r in results), sum(r["functions_agree"] for r in results),
            sum(r["ideas_same_paragraphs"] for r in results), sum(r["first_roles_agree"] for r in results)])
    lines += _table(["Article type", "Articles read twice", "Articles not comparable", "Sections compared",
                     "Kinds in agreement", "Sections whose paragraphs are not comparable", "Paragraphs compared",
                     "Functions in agreement", "Ideas with the same paragraphs", "First roles in agreement"],
                    agreement_rows)
    return "\n".join(lines) + "\n"


def load_readings(paths, listed):
    """({doi: first reading}, {doi: second reading}) of the read articles; files that do not load are left out."""
    keys = {core.key_of(a["doi"]): a["doi"] for a in listed.get("articles") or []
            if isinstance(a, dict) and isinstance(a.get("doi"), str) and a.get("status") == "read"}
    first_files, second_files, _unknown = readings_of.reading_files(paths, listed)
    out = []
    for files in (first_files, second_files):
        loaded = {}
        for key, path in files.items():
            if key not in keys:
                continue
            try:
                reading = core.load_yaml(path)
            except core.Unusable:
                continue
            if isinstance(reading, dict):
                loaded[keys[key]] = reading
        out.append(loaded)
    return out[0], out[1]


def render(root, venue_id):
    paths = core.paths(root, venue_id)
    listed = core.load_yaml(paths.sample_list)
    if not isinstance(listed, dict):
        raise core.Unusable("the sample list is not a YAML mapping")
    rows = core.read_frame(paths.frame)
    first, second = load_readings(paths, listed)
    return render_block(listed, rows, first, second)


# ---------------------------------------------------------------- the document around the block

def split_document(text):
    """(problems, block or None, [(line number, line)] outside the block)."""
    lines = text.split("\n")
    starts = [i for i, line in enumerate(lines) if line.strip() == START]
    ends = [i for i, line in enumerate(lines) if line.strip() == END]
    found = []
    if len(starts) != 1:
        found.append(f"document: the line {START} occurs {len(starts)} times; it occurs exactly once")
    if len(ends) != 1:
        found.append(f"document: the line {END} occurs {len(ends)} times; it occurs exactly once")
    if found:
        return found, None, list(enumerate(lines, start=1))
    start, end = starts[0], ends[0]
    if end < start:
        return [f"document: {END} comes before {START}"], None, list(enumerate(lines, start=1))
    block = "".join(line + "\n" for line in lines[start + 1:end])
    outside = [(number, line) for number, line in enumerate(lines, start=1) if number - 1 < start or number - 1 > end]
    return found, block, outside


def document_problems(text, rendered, evaluated):
    """Problems of a document. `rendered` and `evaluated` are None when the inputs have problems of their own."""
    found, block, outside = split_document(text)
    if block is not None and rendered is not None and block != rendered:
        found.append("document: the generated block differs from the rendering; "
                     "replace it with the output of render")
    classes = {e["id"]: e["class"] for e in evaluated} if evaluated is not None else None
    ursatz_level = None
    for number, line in outside:
        heading = HEADING.match(line)
        if heading:
            level = len(heading.group(1))
            if ursatz_level is not None and level <= ursatz_level:
                ursatz_level = None
            # An Ursatz heading nested inside an open Ursatz section does not open a new one:
            # the outer section runs on to the next heading of ITS level or higher.
            if ursatz_level is None and level >= 2 and URSATZ_HEADING.match(heading.group(2).strip()):
                ursatz_level = level
        for token in count_tokens(line):
            found.append(f"document: line {number}: the count token `{token}` stands outside the generated block")
        if core.local_path_in(line):
            found.append(f"document: line {number}: the line holds a local path")
        for written in ANY_CITATION.findall(line):
            if not CITATION.fullmatch(written):
                found.append(f"document: line {number}: `{written}` is not a pattern citation; "
                             f"write (pattern <id>), one id in each")
        if classes is None:
            continue
        for pattern_id in CITATION.findall(line):
            if pattern_id not in classes:
                found.append(f"document: line {number}: {pattern_id} is not a pattern of the sample list")
            elif ursatz_level is not None and classes[pattern_id] != "common":
                found.append(f"document: line {number}: {pattern_id} is not common "
                             f"(its class is {classes[pattern_id]}); an Ursatz section cites common patterns only")
    return found
