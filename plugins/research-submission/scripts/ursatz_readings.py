#!/usr/bin/env python3
"""The readings of an Ursatz: what is wrong with one, and the label sequences it yields.

A reading records the top-level sections of one article and the ideas inside them.
Specified in docs/spectra/specs/venue-ursatz (requirements on readings, labels and patterns).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ursatz_core as core  # noqa: E402

SECOND = ".second.yaml"


def reading_files(paths, listed):
    """({key: path} of first readings, {key: path} of second readings, [everything else but the frame])."""
    keys = {core.key_of(a["doi"]): a for a in (listed.get("articles") or [])
            if isinstance(a, dict) and isinstance(a.get("doi"), str)}
    first, second, unknown = {}, {}, []
    if not paths.readings.is_dir():
        return first, second, unknown
    for path in sorted(paths.readings.iterdir(), key=lambda p: p.name):
        if path.name in ("frame.tsv", ".DS_Store"):
            continue
        if not path.is_file() or not path.name.endswith(".yaml"):
            unknown.append(path)        # a PDF, a note, a sub-directory: nothing else belongs here
            continue
        if path.name.endswith(SECOND) and path.name[:-len(SECOND)] in keys:
            second[path.name[:-len(SECOND)]] = path
        elif path.name[:-len(".yaml")] in keys:
            first[path.name[:-len(".yaml")]] = path
        else:
            unknown.append(path)
    return first, second, unknown


def coverage_problems(paragraphs, pairs):
    """What is wrong with the paragraph pairs of the ideas of one section, given in file order."""
    found = []
    starts = [a for a, _b in pairs]
    if starts != sorted(starts):
        return ["the ideas are out of order"]
    covered = 0
    for first, last in pairs:
        if last < first:
            found.append(f"the pair [{first}, {last}] ends before it begins")
            continue
        for paragraph in range(first, min(last, covered) + 1):
            found.append(f"paragraph {paragraph} is covered twice")
        for paragraph in range(covered + 1, first):
            if paragraph <= paragraphs:
                found.append(f"paragraph {paragraph} is not covered")
        outside = [p for p in range(max(first, paragraphs + 1), last + 1)]
        if outside:
            found.append(f"paragraph {outside[0]} is outside the section")
        covered = max(covered, last)
    for paragraph in range(covered + 1, paragraphs + 1):
        found.append(f"paragraph {paragraph} is not covered")
    return found


def role_problems(roles):
    if not roles:
        return ["the list of roles is empty"]
    if any(a == b for a, b in zip(roles, roles[1:])):
        return ["two neighbouring roles are equal"]
    return []


def reading_problems(reading, name, doi, scheme):
    """Every problem of one reading that the schema does not express. `name` is the file name."""
    found = []
    if not isinstance(reading, dict):
        return [f"{name}: the reading is not a YAML mapping"]
    if reading.get("doi") != doi:
        found.append(f"{name}: the DOI {reading.get('doi')!r} is not the DOI {doi} the file is named after")
    scheme = scheme if isinstance(scheme, dict) else {}
    if reading.get("scheme_version") != scheme.get("version"):
        found.append(f"{name}: made under another scheme version: the reading states "
                     f"{reading.get('scheme_version')} and the scheme has version {scheme.get('version')}")
    kinds = scheme.get("section_kinds") if isinstance(scheme.get("section_kinds"), list) else []
    functions = scheme.get("idea_functions") if isinstance(scheme.get("idea_functions"), list) else []
    roles = (scheme.get("roles") or {}).get("values") if isinstance(scheme.get("roles"), dict) else []
    roles = roles if isinstance(roles, list) else []

    sections = [s for s in (reading.get("sections") or []) if isinstance(s, dict)]
    numbers = [s.get("n") for s in sections]
    if numbers != list(range(1, len(sections) + 1)):
        found.append(f"{name}: the sections are not numbered 1, 2, … in order: {numbers}")
    for section in sections:
        where = f"{name}: section {section.get('n')}"
        if section.get("kind") not in kinds:
            found.append(f"{where}: `{section.get('kind')}` is not a section kind of the scheme")
        elif section.get("kind") == "other" and not section.get("note"):
            found.append(f"{where}: labelled `other` and the note is missing")

    ideas = [i for i in (reading.get("ideas") or []) if isinstance(i, dict)]
    by_section = {}
    order = [idea.get("section") for idea in ideas if isinstance(idea.get("section"), int)]
    if order != sorted(order):
        found.append(f"{name}: the ideas are not in reading order: their sections run {order}")
    for position, idea in enumerate(ideas, start=1):
        where = f"{name}: idea {position} (section {idea.get('section')})"
        if idea.get("section") not in numbers:
            found.append(f"{where}: there is no section {idea.get('section')}")
        else:
            by_section.setdefault(idea["section"], []).append(idea)
        if idea.get("function") not in functions:
            found.append(f"{where}: `{idea.get('function')}` is not an idea function of the scheme")
        elif idea.get("function") == "other" and not idea.get("note"):
            found.append(f"{where}: labelled `other` and the note is missing")
        idea_roles = idea.get("roles") if isinstance(idea.get("roles"), list) else []
        for role in idea_roles:
            if role not in roles:
                found.append(f"{where}: `{role}` is not a role of the scheme")
        found += [f"{where}: {line}" for line in role_problems(idea_roles)]
    for section in sections:
        if not isinstance(section.get("paragraphs"), int) or isinstance(section.get("paragraphs"), bool):
            continue
        pairs = [tuple(i["paragraphs"]) for i in by_section.get(section.get("n"), [])
                 if isinstance(i.get("paragraphs"), list) and len(i["paragraphs"]) == 2
                 and all(isinstance(p, int) and not isinstance(p, bool) for p in i["paragraphs"])]
        for line in coverage_problems(section["paragraphs"], pairs):
            found.append(f"{name}: section {section.get('n')}: {line}")
    return found


# ---------------------------------------------------------------- sequences

def _collapse(labels):
    out = []
    for label in labels:
        if not out or out[-1] != label:
            out.append(label)
    return out


def section_sequence(reading):
    return [s.get("kind") for s in reading.get("sections") or []]


def idea_sequence(reading, section_kind):
    """The functions of the ideas of every section of the kind, in order, runs written once."""
    numbers = {s.get("n") for s in reading.get("sections") or [] if s.get("kind") == section_kind}
    return _collapse([i.get("function") for i in reading.get("ideas") or [] if i.get("section") in numbers])


def role_sequence(reading, section_kind, idea_function):
    """The roles of the first idea with the function in a section of the kind; None when there is none."""
    numbers = {s.get("n") for s in reading.get("sections") or [] if s.get("kind") == section_kind}
    for idea in reading.get("ideas") or []:
        if idea.get("section") in numbers and idea.get("function") == idea_function:
            return list(idea.get("roles") or [])
    return None


def covering_functions(reading, section_number):
    """{paragraph number: function of the idea that covers it} for one section."""
    out = {}
    for idea in reading.get("ideas") or []:
        pair = idea.get("paragraphs")
        if idea.get("section") == section_number and isinstance(pair, list) and len(pair) == 2:
            for paragraph in range(pair[0], pair[1] + 1):
                out[paragraph] = idea.get("function")
    return out
