#!/usr/bin/env python3
"""Patterns of an Ursatz: a pattern is a test on a sequence of labels, and its counts are
recomputed from the first readings every time.

Specified in docs/spectra/specs/venue-ursatz (requirements on patterns and on pattern counts).
"""
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ursatz_core as core  # noqa: E402
import ursatz_readings as readings_of  # noqa: E402

MIN_APPLICABLE = 5      # below this a pattern is shown as counts only


def passes(test, values, sequence):
    """Whether a sequence of labels passes one of the four tests."""
    values, sequence = list(values), list(sequence)
    if test == "contains":
        return all(value in sequence for value in values)
    if test == "order":
        rest = iter(sequence)
        return all(any(value == label for label in rest) for value in values)
    if test == "first":
        return sequence[:len(values)] == values
    if test == "last":
        return len(sequence) >= len(values) and sequence[len(sequence) - len(values):] == values
    return False


def classify(n, applicable, threshold):
    if applicable < MIN_APPLICABLE:
        return "counts-only"
    return "common" if n / applicable >= threshold else "other"


def sequence_of(pattern, reading):
    """The sequence of an article for a pattern, or None when the article is not applicable."""
    level = pattern.get("level")
    if level == "section":
        return readings_of.section_sequence(reading)
    if level == "idea":
        return readings_of.idea_sequence(reading, pattern.get("section_kind")) or None
    if level == "role":
        return readings_of.role_sequence(reading, pattern.get("section_kind"), pattern.get("idea_function"))
    return None


def article_types(listed):
    return [a.get("type") for a in listed.get("articles") or [] if isinstance(a, dict)]


def pattern_problems(listed):
    found = []
    patterns = [p for p in listed.get("patterns") or [] if isinstance(p, dict)]
    scheme = listed.get("scheme") if isinstance(listed.get("scheme"), dict) else {}
    kinds = scheme.get("section_kinds") if isinstance(scheme.get("section_kinds"), list) else []
    functions = scheme.get("idea_functions") if isinstance(scheme.get("idea_functions"), list) else []
    roles = (scheme.get("roles") or {}).get("values") if isinstance(scheme.get("roles"), dict) else []
    labels = {"section": (kinds, "section kind"), "idea": (functions, "idea function"),
              "role": (roles if isinstance(roles, list) else [], "role")}
    types = set(article_types(listed))
    ids = [p.get("id") for p in patterns]
    for pattern_id in sorted({i for i in ids if isinstance(i, str) and ids.count(i) > 1}):
        found.append(f"patterns: {pattern_id} appears twice")
    for pattern in patterns:
        where = f"patterns: {pattern.get('id')}"
        level = pattern.get("level")
        if pattern.get("type") not in types:
            found.append(f"{where}: `{pattern.get('type')}` is not the type of an article of the sample list")
        if level in ("idea", "role"):
            if "section_kind" not in pattern:
                found.append(f"{where}: section_kind is missing for a pattern of the level {level}")
            elif pattern["section_kind"] not in kinds:
                found.append(f"{where}: `{pattern['section_kind']}` is not a section kind of the scheme")
        if level == "role":
            if "idea_function" not in pattern:
                found.append(f"{where}: idea_function is missing for a pattern of the level role")
            elif pattern["idea_function"] not in functions:
                found.append(f"{where}: `{pattern['idea_function']}` is not an idea function of the scheme")
        if level in labels:
            allowed, name = labels[level]
            for value in pattern.get("values") or []:
                if value not in allowed:
                    found.append(f"{where}: `{value}` is not a {name} of the scheme")
        for token in core.count_tokens(str(pattern.get("statement") or "")):
            found.append(f"{where}: the statement holds the count token `{token}`; counts come from the renderer")
    return found


def evaluate(pattern, listed, first):
    """n, N, class and the applicable articles of one pattern, from first readings only."""
    passing, failing = [], []
    for article in listed.get("articles") or []:
        if not isinstance(article, dict) or article.get("status") != "read" \
                or article.get("type") != pattern.get("type") or article.get("doi") not in first:
            continue
        sequence = sequence_of(pattern, first[article["doi"]])
        if sequence is None:
            continue
        (passing if passes(pattern.get("test"), pattern.get("values") or [], sequence) else failing).append(article["doi"])
    applicable = len(passing) + len(failing)
    threshold = listed.get("threshold") if isinstance(listed.get("threshold"), (int, float)) else 1
    return {"id": pattern.get("id"), "type": pattern.get("type"), "level": pattern.get("level"),
            "statement": pattern.get("statement") or "", "n": len(passing), "N": applicable,
            "class": classify(len(passing), applicable, threshold), "passing": passing, "failing": failing}


def evaluate_all(listed, first):
    return [evaluate(p, listed, first) for p in listed.get("patterns") or [] if isinstance(p, dict)]


def types_in_order(listed):
    """Article types: the quota keys that occur first, in their order, then the others by name."""
    occurring = [t for t in article_types(listed) if isinstance(t, str)]
    quotas = listed.get("quotas") if isinstance(listed.get("quotas"), dict) else {}
    ordered = [key for key in quotas if key in occurring]
    return ordered + sorted(set(occurring) - set(ordered))


def tabulate(listed, first):
    """Every distinct section sequence and idea sequence of each article type, with its count."""
    lines = []
    scheme = listed.get("scheme") if isinstance(listed.get("scheme"), dict) else {}
    kinds = scheme.get("section_kinds") if isinstance(scheme.get("section_kinds"), list) else []
    for article_type in types_in_order(listed):
        mine = [first[a["doi"]] for a in listed.get("articles") or []
                if isinstance(a, dict) and a.get("type") == article_type and a.get("status") == "read"
                and a.get("doi") in first]
        if not mine:
            continue
        lines.append(f"# {article_type}: section sequences ({len(mine)} articles read)")
        lines += _counted(Counter(", ".join(map(str, readings_of.section_sequence(r))) for r in mine))
        for kind in kinds:
            sequences = [readings_of.idea_sequence(r, kind) for r in mine]
            sequences = [s for s in sequences if s]
            if sequences:
                lines.append(f"# {article_type}: idea sequences in {kind} ({len(sequences)} articles)")
                lines += _counted(Counter(", ".join(map(str, s)) for s in sequences))
    return "\n".join(lines) + ("\n" if lines else "")


def _counted(counter):
    return [f"{count}\t{sequence}" for sequence, count in sorted(counter.items(), key=lambda kv: (-kv[1], kv[0]))]
