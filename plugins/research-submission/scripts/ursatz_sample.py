#!/usr/bin/env python3
"""The sample behind the Ursatz of a venue: frame, draw, match.

    ursatz_sample.py frame <venue-id> --sampled-at DATE --seed N --method METHOD --type-source TEXT
                           --quota KEY=VALUE [--quota KEY=VALUE ...] [--months M] [--threshold T] [--root DIR]
    ursatz_sample.py draw  <venue-id> [--root DIR]
    ursatz_sample.py match <venue-id> --fulltext-dir PATH [--root DIR]

frame  lists every journal article Crossref has for the venue's ISSN in the window, orders the
       list by a hash of the seed and the DOI, and writes the frame and the initial sample list.
       It is the only command that uses the network, and it never overwrites a file.
draw   adds the next candidates of each quota key to the sample list, in frame order, and prints
       the download list. It never removes, reorders or changes an entry.
match  pairs the PDF files of a directory outside the repository with frame rows, by file name.
       It writes nothing and prints no directory.

Exit status: 0 done; 1 a problem that is reported (draw: rows without a type under `listing`);
2 input that cannot be used. Specified in docs/spectra/specs/venue-flow.

This is not sample_review_times.py: that script uses Crossref's own random sampling, which no
seed reproduces. Here the whole window is listed and ordered locally, so the draw can be repeated.
"""
import argparse
import calendar
import datetime
import hashlib
import json
import math
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ursatz_core as core  # noqa: E402

DEFAULT_ROOT = Path(__file__).resolve().parent.parent
UA = "research-submission (+https://github.com/Academic-Toolkit/research-workflow)"
CROSSREF = "https://api.crossref.org/journals/{issn}/works"

# Titles that are not research articles. Closed lists: these beginnings and these whole titles
# are the only ones. An article that turns out not to be a research article when it is read
# gets the status `ineligible` in the sample list instead.
WHOLE_TITLES = {"correction": "correction", "retraction": "retraction", "editorial": "editorial"}
BEGINNINGS = (
    ("correction", ("correction to", "correction:", "corrigendum", "erratum")),
    ("retraction", ("retraction of", "retraction:", "retraction notice")),
    ("editorial", ("editorial:",)),
    ("discussion", ("discussion of", "rejoinder")),
)
LEADING = " \t\r\n\"'“”‘’«»`"


# ---------------------------------------------------------------- frame

def window(sampled_at, months):
    """(from, until): `sampled_at` minus `months` calendar months, clamped to the month's last day."""
    until = datetime.date.fromisoformat(sampled_at)
    index = until.year * 12 + (until.month - 1) - months
    year, month = divmod(index, 12)
    month += 1
    day = min(until.day, calendar.monthrange(year, month)[1])
    return datetime.date(year, month, day).isoformat(), until.isoformat()


def exclusion(title, issue):
    """The reason a Crossref row is not a candidate, or '' when it is one."""
    if issue is None or not str(issue).strip():
        return core.NO_ISSUE
    text = (title or "").lstrip(LEADING).lower()
    whole = text.rstrip(LEADING + ".")
    if whole in WHOLE_TITLES:
        return WHOLE_TITLES[whole]
    for reason, beginnings in BEGINNINGS:
        for beginning in beginnings:
            # a beginning is whole words: "Discussion of" does not match "Discussion offers …"
            if text.startswith(beginning) and not re.match(r"[\w-]", text[len(beginning):len(beginning) + 1]
                                                          if beginning[-1].isalnum() else ""):
                return reason
    return ""


def _published(item):
    for field in ("published", "issued"):
        parts = ((item.get(field) or {}).get("date-parts") or [[]])[0]
        if parts and parts[0]:
            return "-".join(f"{int(p):02d}" if i else f"{int(p):04d}" for i, p in enumerate(parts[:3]))
    return ""


_one_line = core.one_line


def default_fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def list_crossref(issn, date_from, date_until, fetch):
    """Every journal article of the ISSN published in the window, following the cursor to the end."""
    items, cursor = [], "*"
    while True:
        query = urllib.parse.urlencode({
            "filter": f"from-pub-date:{date_from},until-pub-date:{date_until},type:journal-article",
            "select": "DOI,title,issue,volume,published,issued", "rows": 200, "cursor": cursor})
        message = fetch(f"{CROSSREF.format(issn=issn)}?{query}")["message"]
        page = message.get("items") or []
        if not page:
            return items
        items.extend(page)
        cursor = message.get("next-cursor")
        if not cursor:
            return items


def build_frame(items, seed):
    """Frame rows from Crossref items: one per DOI, with the exclusion reason and the seeded order."""
    by_doi = {}
    for item in items:
        doi = str(item.get("DOI") or "").lower()
        # A DOI goes into the frame as it is, so it is checked here, where it comes in: one that holds
        # a tab, a line break or any other control character would break or forge rows of the frame.
        if not core.DOI.fullmatch(doi) or core.one_line(doi) != doi:
            raise core.Unusable("Crossref returned a DOI that is not a DOI; nothing was written")
        if doi not in by_doi:
            by_doi[doi] = item
    rows = []
    for position, doi in enumerate(core.ranked(seed, by_doi), start=1):
        item = by_doi[doi]
        title = _one_line((item.get("title") or [""])[0])
        issue = item.get("issue")
        rows.append({"order": str(position), "doi": doi, "published": _published(item),
                     "volume": _one_line(str(item.get("volume") or "")), "issue": _one_line(str(issue or "")),
                     "title": title, "type": "", "excluded": exclusion(title, issue)})
    return rows


def frame_counts(rows):
    """(works, excluded by reason other than no-issue, without issue), as the sample list states them."""
    excluded = {}
    for row in rows:
        if row["excluded"] and row["excluded"] != core.NO_ISSUE:
            excluded[row["excluded"]] = excluded.get(row["excluded"], 0) + 1
    without_issue = sum(1 for row in rows if row["excluded"] == core.NO_ISSUE)
    return len(rows), {reason: excluded[reason] for reason in core.EXCLUSION_REASONS if reason in excluded}, without_issue


def _issn_of(record):
    issn = ((record or {}).get("identity") or {}).get("issn") or {}
    if isinstance(issn, dict):
        for field in ("electronic", "print"):
            if isinstance(issn.get(field), str) and issn[field].strip():
                return issn[field].strip()
    return None


def cmd_frame(root, venue_id, sampled_at, seed, method, type_source, quotas, months=36, threshold=0.8,
              fetch=None, today=None):
    try:
        paths = core.paths(root, venue_id)
        if paths.frame.exists() or paths.sample_list.exists():
            raise core.Unusable("the frame or the sample list of this venue exists; a frame is never rebuilt")
        if method not in core.METHODS:
            raise core.Unusable(f"the method is not one of {', '.join(core.METHODS)}")
        mismatch = core.quota_problems(method, quotas)
        if mismatch:
            raise core.Unusable("; ".join(mismatch))
        if not paths.record.is_file():
            raise core.Unusable(f"the venue {venue_id} has no record; add it with add-venue first")
        issn = _issn_of(core.load_yaml(paths.record))
        if not issn:
            raise core.Unusable("the venue record holds no ISSN string")
        if not core.ISSN.fullmatch(issn):
            raise core.Unusable("the ISSN of the venue record is not of the form NNNN-NNNN")
        if isinstance(months, bool) or not isinstance(months, int) or months < 1:
            raise core.Unusable("the window is a positive number of months")
        if isinstance(threshold, bool) or not isinstance(threshold, (int, float)) or not 0.5 < threshold <= 1:
            raise core.Unusable("the threshold is greater than 0.5 and at most 1")
        scheme_path = Path(root) / "schema" / "ursatz-scheme.yaml"
        scheme = core.load_yaml(scheme_path)
        try:
            date_from, date_until = window(sampled_at, months)
        except ValueError as error:
            raise core.Unusable(f"the sampling date is not a date: {sampled_at}") from error
        try:
            items = list_crossref(issn, date_from, date_until, fetch or default_fetch)
        except (OSError, ValueError, KeyError, TypeError, urllib.error.URLError) as error:
            raise core.Unusable(f"Crossref cannot be read: {type(error).__name__}") from error
        rows = build_frame(items, seed)
        if not any(not row["excluded"] for row in rows):
            raise core.Unusable("Crossref lists no article of this venue in the window that could be sampled; "
                                "nothing was written")
    except core.Unusable as reason:
        print(f"ursatz_sample frame: {reason}", file=sys.stderr)
        return 2

    works, excluded, without_issue = frame_counts(rows)
    listed = {
        "schema_version": 1, "venue": venue_id, "sampled_at": date_until,
        "window": {"from": date_from, "until": date_until}, "seed": seed,
        "frame": {"source": "crossref", "issn": issn,
                  "retrieved_at": today or datetime.date.today().isoformat(),
                  "works": works, "excluded": excluded, "without_issue": without_issue},
        "type_assignment": {"method": method, "source": type_source},
        "quotas": dict(quotas), "threshold": threshold, "scheme": scheme, "articles": [], "patterns": [],
    }
    paths.readings.mkdir(parents=True, exist_ok=True)
    core.write_frame(paths.frame, rows)
    core.write_yaml(paths.sample_list, listed)
    print(f"frame: {works} rows, window {date_from} to {date_until}, seed {seed}")
    for reason, number in excluded.items():
        print(f"excluded as {reason}: {number}")
    print(f"excluded as {core.NO_ISSUE}: {without_issue}")
    print(f"candidates: {works - without_issue - sum(excluded.values())}")
    return 0


# ---------------------------------------------------------------- draw

def _load(root, venue_id):
    paths = core.paths(root, venue_id)
    if not paths.sample_list.is_file():
        raise core.Unusable(f"the venue {venue_id} has no sample list; run frame first")
    listed = core.load_yaml(paths.sample_list)
    if not isinstance(listed, dict) or not isinstance(listed.get("articles"), list) \
            or not isinstance(listed.get("quotas"), dict):
        raise core.Unusable("the sample list does not have the expected shape")
    return paths, listed, core.read_frame(paths.frame)


def expected_file_name(row, rows):
    """The name the match expects: the part of the DOI after its last slash, or the key when that is shared."""
    last = row["doi"].rsplit("/", 1)[-1]
    shared = sum(1 for other in rows if other["doi"].rsplit("/", 1)[-1] == last) > 1
    return f"{core.key_of(row['doi']) if shared else last}.pdf"


def cmd_draw(root, venue_id):
    try:
        paths, listed, rows = _load(root, venue_id)
        method = (listed.get("type_assignment") or {}).get("method")
        mismatch = core.quota_problems(method, listed["quotas"]) if method in core.METHODS else ["unknown method"]
        if mismatch:
            raise core.Unusable("; ".join(mismatch))
    except core.Unusable as reason:
        print(f"ursatz_sample draw: {reason}", file=sys.stderr)
        return 2

    if method == "listing":
        untyped = [row["doi"] for row in rows if not row["excluded"] and not row["type"].strip()]
        if untyped:
            print("rows of the frame that are not excluded and have no type; nothing was added:")
            for doi in untyped:
                print(f"untyped\t{doi}")
            return 1

    articles = listed["articles"]
    taken = {article.get("doi") for article in articles}
    by_doi = {row["doi"]: row for row in rows}
    type_of_new = {"listing": None, "after-reading": core.UNASSIGNED, "none": core.ANY}[method]
    reserve_lines, shortfall_lines, added = [], [], 0

    for key, quota in listed["quotas"].items():
        key_candidates = core.candidates(rows, key)
        mine = [a for a in articles if a.get("doi") in {row["doi"] for row in key_candidates}]
        active = sum(1 for a in mine if a.get("status") in ("read", "pending"))
        left = [row for row in key_candidates if row["doi"] not in taken]
        while left and (quota == "all" or active < quota):
            row = left.pop(0)
            articles.append({"doi": row["doi"], "type": type_of_new or row["type"], "status": "pending"})
            taken.add(row["doi"])
            active += 1
            added += 1
        if quota != "all":
            for row in left[:math.ceil(quota / 5)]:
                reserve_lines.append("\t".join(["reserve", row["doi"], row["issue"],
                                                expected_file_name(row, rows), row["title"]]))
            if active < quota:
                shortfall_lines.append("\t".join(["shortfall", key, str(quota), str(active)]))

    if added:
        core.write_yaml(paths.sample_list, listed)
    for article in articles:
        if article.get("status") == "pending" and article.get("doi") in by_doi:
            row = by_doi[article["doi"]]
            print("\t".join(["pending", row["doi"], row["issue"], expected_file_name(row, rows), row["title"]]))
    for line in reserve_lines + shortfall_lines:
        print(line)
    return 0


# ---------------------------------------------------------------- match

def _repository_of(path):
    """The top of the git repository that holds a path, or None."""
    for candidate in (path, *path.parents):
        if (candidate / ".git").exists():
            return candidate
    return None


def cmd_match(root, venue_id, fulltext_dir):
    try:
        folder, base = Path(fulltext_dir).resolve(), Path(root).resolve()
        if not folder.is_dir():
            raise core.Unusable("the full-text directory does not exist")
        if folder == base or base in folder.parents:
            raise core.Unusable("the full-text directory lies inside the root; full texts stay outside the repository")
        repository = _repository_of(base)
        if repository is not None and (folder == repository or repository in folder.parents):
            raise core.Unusable("the full-text directory lies inside the repository; full texts stay outside it")
        _paths, listed, rows = _load(root, venue_id)
    except core.Unusable as reason:
        print(f"ursatz_sample match: {reason}", file=sys.stderr)
        return 2

    open_rows = [row for row in rows if not row["excluded"]]
    files = [path for path in sorted(folder.iterdir(), key=lambda p: p.name)
             if path.is_file() and path.suffix.lower() == ".pdf"]
    hits_of = {}
    for path in files:
        stem = path.name[:-len(path.suffix)].lower()
        hits_of[path.name] = [row["doi"] for row in open_rows
                              if stem in (core.key_of(row["doi"]), row["doi"].rsplit("/", 1)[-1].lower())]
    # A file is matched when it names exactly one row AND no other file names that row: two files for
    # one article have two digests, and choosing between them is not this command's to do.
    claims = {}
    for name, hits in hits_of.items():
        if len(hits) == 1:
            claims.setdefault(hits[0], []).append(name)
    matched = set()
    for path in files:
        hits = hits_of[path.name]
        if len(hits) == 1 and len(claims[hits[0]]) == 1:
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            matched.add(hits[0])
            print("\t".join(["matched", hits[0], path.name, digest]))
        elif hits:
            print("\t".join(["ambiguous", path.name]))
        else:
            print("\t".join(["unmatched", path.name]))
    for article in listed["articles"]:
        if article.get("status") == "pending" and article.get("doi") not in matched:
            print("\t".join(["missing", str(article.get("doi"))]))
    return 0


# ---------------------------------------------------------------- command line

class _OneQuotaPerKey(argparse.Action):
    """--quota KEY=VALUE, repeatable; the same key twice is refused, not silently overwritten."""

    def __call__(self, parser, namespace, value, option_string=None):
        pairs = list(getattr(namespace, self.dest) or [])
        if value[0] in [key for key, _quota in pairs]:
            parser.error(f"the quota key {value[0]} is given twice")
        pairs.append(value)
        setattr(namespace, self.dest, pairs)


def _quota(text):
    key, sep, value = text.partition("=")
    if not sep or not key or not value:
        raise argparse.ArgumentTypeError(f"a quota is KEY=VALUE, a positive integer or `all`: {text}")
    if value == "all":
        return key, "all"
    if not value.isdigit() or int(value) < 1:
        raise argparse.ArgumentTypeError(f"a quota is a positive integer or `all`: {text}")
    return key, int(value)


def main(argv, fetch=None):
    parser = argparse.ArgumentParser(prog="ursatz_sample.py", description=__doc__.split("\n\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)
    frame = commands.add_parser("frame")
    frame.add_argument("venue_id")
    frame.add_argument("--sampled-at", required=True)
    frame.add_argument("--seed", type=int, required=True)
    frame.add_argument("--method", required=True, choices=core.METHODS)
    frame.add_argument("--type-source", required=True)
    frame.add_argument("--quota", type=_quota, action=_OneQuotaPerKey, required=True)
    frame.add_argument("--months", type=int, default=36)
    frame.add_argument("--threshold", type=float, default=0.8)
    draw = commands.add_parser("draw")
    draw.add_argument("venue_id")
    match = commands.add_parser("match")
    match.add_argument("venue_id")
    match.add_argument("--fulltext-dir", required=True, type=Path)
    for sub in (frame, draw, match):
        sub.add_argument("--root", type=Path, default=DEFAULT_ROOT)
    try:
        args = parser.parse_args(argv[1:])
    except SystemExit as stop:
        return 2 if stop.code else 0
    if args.command == "frame":
        return cmd_frame(args.root, args.venue_id, args.sampled_at, args.seed, args.method, args.type_source,
                         dict(args.quota), months=args.months, threshold=args.threshold, fetch=fetch)
    if args.command == "draw":
        return cmd_draw(args.root, args.venue_id)
    return cmd_match(args.root, args.venue_id, args.fulltext_dir)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
