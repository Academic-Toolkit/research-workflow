#!/usr/bin/env python3
"""What the Ursatz scripts share: where the files of a venue are, the frame and its order,
the candidates of a quota key, and the rules that tie quota keys to the type assignment method.

Specified in docs/spectra/specs/venue-ursatz and docs/spectra/specs/venue-flow.
"""
import csv
import datetime
import hashlib
import re
from collections import namedtuple
from pathlib import Path

import yaml

FRAME_COLUMNS = ["order", "doi", "published", "volume", "issue", "title", "type", "excluded"]
STATUSES = ("pending", "read", "not-obtained", "ineligible")
METHODS = ("listing", "after-reading", "none")
EXCLUSION_REASONS = ("correction", "retraction", "editorial", "discussion")
NO_ISSUE = "no-issue"
ANY = "any"
UNASSIGNED = "unassigned"
VENUE_ID = re.compile(r"[a-z0-9][a-z0-9-]*/[a-z0-9][a-z0-9-]*")

Paths = namedtuple("Paths", "record document sample_list readings frame")


class Unusable(Exception):
    """The input cannot be used at all (exit status 2), as opposed to a problem that is reported."""


def split_venue_id(venue_id):
    if not isinstance(venue_id, str) or not VENUE_ID.fullmatch(venue_id):
        raise Unusable(f"venue id is not of the form <publisher>/<venue>: {venue_id!r}")
    publisher, venue = venue_id.split("/")
    return publisher, venue


def paths(root, venue_id):
    publisher, venue = split_venue_id(venue_id)
    base = Path(root) / "venues" / publisher
    readings = base / f"{venue}.ursatz"
    return Paths(record=base / f"{venue}.yaml", document=base / f"{venue}.ursatz.md",
                 sample_list=base / f"{venue}.ursatz.yaml", readings=readings, frame=readings / "frame.tsv")


def key_of(doi):
    """The DOI in lower case with every character other than a-z, 0-9, '.', '_' and '-' replaced by '_'."""
    return re.sub(r"[^a-z0-9._-]", "_", doi.lower())


# ---------------------------------------------------------------- count tokens

# A count written out for a reader. Outside the generated block of a document, and in the statement
# of a pattern, none of these is allowed: counts come from the renderer.
_COUNT_TOKENS = re.compile(
    # 17/20, 17 / 20, 17／20. Not inside a DOI, a URL or a version: a letter, digit, slash or hyphen
    # next to it rules it out, and so does a dot that has a digit on its other side (10.1234/2025.001).
    # A dot that ends the sentence does not: "in 17/20." is a count.
    r"(?<![A-Za-z0-9/／-])(?<!\d\.)\d+\s*[/／]\s*\d+(?![A-Za-z0-9/／-])(?!\.\d)"
    r"|\d+(?:\.\d+)?\s?[%％]"                                  # 85%, 85.5 %, 85％
    r"|\b\d+\s+(?:out\s+of|of)\s+\d+\b"                       # 17 of 20, 17 out of 20
)


def count_tokens(text):
    """Every count token of a text, in order."""
    return [match.group(0) for match in _COUNT_TOKENS.finditer(text)]


_LOCAL_PATH = re.compile(r"(?:^|[\s\"'(=:,;])(?:/Users/|/home/|~/|[A-Za-z]:[\\/]|file://)|^/")


def local_path_in(text):
    """Whether a string holds something that reads as a path on someone's machine, anywhere in it."""
    return bool(_LOCAL_PATH.search(text))


_CONTROL = re.compile("[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2060-\u2064\ufeff]")


def one_line(text):
    """External text made safe for one TSV cell and for a terminal: control characters out, whitespace runs to one space."""
    return re.sub(r"\s+", " ", _CONTROL.sub("", text or "")).strip()


DOI = re.compile(r"10\.\d{4,9}/\S+")
ISSN = re.compile(r"\d{4}-\d{3}[\dXx]")


# ---------------------------------------------------------------- YAML

def normalize_dates(node):
    """YAML reads an unquoted 2026-12-15 as a date; the files mean the string."""
    if isinstance(node, dict):
        return {k: normalize_dates(v) for k, v in node.items()}
    if isinstance(node, list):
        return [normalize_dates(v) for v in node]
    if isinstance(node, (datetime.date, datetime.datetime)):
        return node.isoformat()
    return node


def load_yaml(path):
    try:
        return normalize_dates(yaml.safe_load(Path(path).read_text(encoding="utf-8")))
    except (OSError, UnicodeDecodeError, yaml.YAMLError) as error:
        raise Unusable(f"cannot read {Path(path).name} as YAML: {type(error).__name__}") from error


def write_yaml(path, data):
    text = yaml.safe_dump(data, sort_keys=False, allow_unicode=True, default_flow_style=False, width=100)
    Path(path).write_text(text, encoding="utf-8")


# ---------------------------------------------------------------- frame

def order_digest(seed, doi):
    return hashlib.sha256(f"{seed}:{doi.lower()}".encode("utf-8")).hexdigest()


def ranked(seed, dois):
    """DOIs in the order of the frame: ascending SHA-256 of '<seed>:<lowercase doi>'."""
    return sorted(dois, key=lambda doi: order_digest(seed, doi))


def read_frame(path):
    try:
        with open(path, encoding="utf-8", newline="") as handle:
            reader = csv.reader(handle, delimiter="\t", quoting=csv.QUOTE_NONE)
            lines = list(reader)
    except (OSError, UnicodeDecodeError, csv.Error) as error:
        raise Unusable(f"cannot read {Path(path).name}: {type(error).__name__}") from error
    if not lines or lines[0] != FRAME_COLUMNS:
        raise Unusable(f"{Path(path).name} does not begin with the columns {', '.join(FRAME_COLUMNS)}")
    rows = []
    for number, cells in enumerate(lines[1:], start=2):
        if len(cells) != len(FRAME_COLUMNS):
            raise Unusable(f"{Path(path).name} line {number} does not have {len(FRAME_COLUMNS)} columns")
        rows.append(dict(zip(FRAME_COLUMNS, cells)))
    return rows


def write_frame(path, rows):
    with open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write("\t".join(FRAME_COLUMNS) + "\n")
        for row in rows:
            handle.write("\t".join(str(row[column]) for column in FRAME_COLUMNS) + "\n")


def candidates(rows, key):
    """The rows that are not excluded, in frame order, whose type is the key; all of them for `any`."""
    return [row for row in rows if not row["excluded"] and (key == ANY or row["type"] == key)]


# ---------------------------------------------------------------- quotas and the draw

def quota_problems(method, quotas):
    """What is wrong with the keys of `quotas` under the type assignment method."""
    found = []
    if not isinstance(quotas, dict) or not quotas:
        return ["quotas has no key"]
    if method == "listing":
        for key in quotas:
            if key in (UNASSIGNED, ANY):
                found.append(f"`{key}` is not a quota key under the method listing: the keys are article types")
    elif method in ("after-reading", "none"):
        if list(quotas) != [ANY]:
            found.append(f"the method {method} needs the single quota key `any`; found {', '.join(map(str, quotas))}")
        elif isinstance(quotas[ANY], bool) or not isinstance(quotas[ANY], int):
            found.append(f"the quota of `any` is not an integer under the method {method}")
    return found


def articles_of_key(articles, rows, key):
    """The articles of a quota key, in the order of the sample list."""
    dois = {row["doi"] for row in candidates(rows, key)}
    return [article for article in articles if article.get("doi") in dois]


def draw_ended(quota, articles, key_candidates):
    """Whether the draw of a key has ended: quota met by `read`, or no candidate left to add."""
    taken = {article.get("doi") for article in articles}
    none_left = all(row["doi"] in taken for row in key_candidates)
    if quota == "all":
        return none_left
    read = sum(1 for article in articles if article.get("status") == "read")
    return read >= quota or none_left
