#!/usr/bin/env python3
"""Check the Ursatz of a venue, print the generated block of its document, or tabulate its readings.

    ursatz_check.py check    <venue-id> [--complete] [--root DIR]
    ursatz_check.py render   <venue-id> [--root DIR]
    ursatz_check.py tabulate <venue-id> [--root DIR]

check     prints each problem on its own line. Exit status: 0 no problem; 1 at least one problem;
          2 the sample list does not exist or is not YAML, or the venue id is not <publisher>/<venue>.
          With --complete it also reports whatever keeps the Ursatz from being complete.
render    prints the generated block of the document: every count a reader sees.
tabulate  prints, for each article type, every distinct section sequence and idea sequence with the
          number of articles that have it. Patterns are proposed from this.
render and tabulate print the problems and exit with status 1 when the sample list, the frame or a
reading has a problem.

DIR holds `venues` and `schema` and defaults to the plugin directory.
Specified in docs/spectra/specs/venue-ursatz and docs/spectra/specs/venue-flow.
"""
import argparse
import json
import re
import sys
from pathlib import Path

from jsonschema import Draft202012Validator

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ursatz_core as core  # noqa: E402
import ursatz_patterns as patterns_of  # noqa: E402
import ursatz_readings as readings_of  # noqa: E402
import ursatz_render as render_of  # noqa: E402

DEFAULT_ROOT = Path(__file__).resolve().parent.parent
LABEL = re.compile(r"[a-z][a-z0-9-]*")
STATUS_LIST = ", ".join(core.STATUSES)


# ---------------------------------------------------------------- schema errors in plain words

def _where(error):
    parts = []
    for part in error.absolute_path:
        parts.append(f"[{part}]" if isinstance(part, int) else (f".{part}" if parts else str(part)))
    return "".join(parts) or "(top level)"


def _plain(error):
    """One line for a JSON Schema error, in the words of the specification where it names the case."""
    where, keyword = _where(error), error.validator
    last = error.absolute_path[-1] if error.absolute_path else None
    if keyword == "additionalProperties":
        extra = sorted(set(error.instance) - set(error.schema.get("properties", {})))
        return f"{where}: the key {', '.join(extra)} is not allowed"
    if keyword == "required":
        missing = [key for key in error.schema["required"] if key not in error.instance]
        return f"{where}: the key {', '.join(missing)} is missing"
    if keyword == "maxLength":
        return f"{where}: the {last} is longer than {error.validator_value} characters"
    if keyword == "enum" and last == "status" and "articles" in error.absolute_path:
        return f"{where}: the status is not one of {STATUS_LIST}"
    if keyword in ("exclusiveMinimum", "maximum") and last == "threshold":
        return f"{where}: the threshold is not greater than 0.5 and at most 1"
    if keyword == "oneOf" and len(error.absolute_path) == 2 and error.absolute_path[0] == "quotas":
        return f"{where}: the quota is not a positive integer or `all`"
    return f"{where}: {error.message}"


def schema_problems(root, schema_name, data, what):
    try:
        schema = json.loads((Path(root) / "schema" / schema_name).read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise core.Unusable(f"cannot read schema/{schema_name}: {type(error).__name__}") from error
    errors = sorted(Draft202012Validator(schema).iter_errors(data), key=lambda e: [str(p) for p in e.absolute_path])
    return [f"{what}: {_plain(error)}" for error in errors]


def local_path_problems(node, what, where=""):
    """Every string value that begins like a path on someone's machine."""
    found = []
    if isinstance(node, dict):
        for key, value in node.items():
            found += local_path_problems(value, what, f"{where}.{key}" if where else str(key))
    elif isinstance(node, list):
        for index, value in enumerate(node):
            found += local_path_problems(value, what, f"{where}[{index}]")
    elif isinstance(node, str) and core.local_path_in(node):
        found.append(f"{what}: {where}: the value is a local path")
    return found


# ---------------------------------------------------------------- sample list and scheme

def sample_list_problems(listed, paths, venue_id):
    found = []
    if listed.get("venue") != venue_id:
        found.append(f"sample list: venue: {listed.get('venue')!r} is not the venue id {venue_id}")
    if paths.record.is_file():
        try:
            record = core.load_yaml(paths.record)
        except core.Unusable:
            record = None
            found.append(f"sample list: venue: the venue record {paths.record.name} beside it cannot be read as YAML")
        if isinstance(record, dict) and record.get("id") != venue_id:
            found.append(f"sample list: venue: the record beside it has the id {record.get('id')!r}")
    else:
        found.append(f"sample list: venue: there is no venue record {paths.record.name} beside it")
    window = listed.get("window")
    if isinstance(window, dict) and window.get("until") != listed.get("sampled_at"):
        found.append("sample list: window: the window does not end on the sampling date")

    seen, keys = set(), {}
    for index, article in enumerate(listed.get("articles") or []):
        if not isinstance(article, dict):
            continue
        doi, status = article.get("doi"), article.get("status")
        if doi in seen:
            found.append(f"sample list: articles[{index}]: the DOI {doi} appears twice")
        seen.add(doi)
        if isinstance(doi, str):
            # two DOIs with one key would share one reading file, and one of them would drop out of every count
            other = keys.setdefault(core.key_of(doi), doi)
            if other != doi:
                found.append(f"sample list: articles[{index}]: {doi} and {other} have the same key {core.key_of(doi)}")
        if status == "ineligible" and not article.get("note"):
            found.append(f"sample list: articles[{index}]: {doi} is ineligible and the note is missing")
        if status == "read":
            for field in ("read_at", "file_sha256"):
                if not article.get(field):
                    found.append(f"sample list: articles[{index}]: {doi} has the status read and {field} is missing")
            if isinstance(doi, str) and not (paths.readings / f"{core.key_of(doi)}.yaml").is_file():
                found.append(f"sample list: articles[{index}]: {doi} has the status read "
                             f"and there is no first reading {core.key_of(doi)}.yaml")
    method = (listed.get("type_assignment") or {}).get("method") if isinstance(listed.get("type_assignment"), dict) else None
    if method in core.METHODS and isinstance(listed.get("quotas"), dict):
        found += [f"sample list: quotas: {line}" for line in core.quota_problems(method, listed["quotas"])]
    return found


def scheme_problems(scheme, default):
    found = []
    if not isinstance(scheme, dict):
        return found
    for name in ("section_kinds", "idea_functions"):
        labels = scheme.get(name)
        if not isinstance(labels, list):
            continue
        for label in labels:
            if not isinstance(label, str) or not LABEL.fullmatch(label):
                found.append(f"scheme: {name}: `{label}` is not a label")
        for label in sorted({l for l in labels if isinstance(l, str) and labels.count(l) > 1}):
            found.append(f"scheme: {name}: `{label}` appears twice")
        if "other" not in labels:
            found.append(f"scheme: {name}: `other` is missing")
    if scheme.get("roles") != (default or {}).get("roles"):
        found.append("scheme: roles: the roles differ from the default scheme")
    return found


# ---------------------------------------------------------------- frame and draw

def frame_problems(rows, listed):
    found = []
    seed = listed.get("seed")
    dois = [row["doi"] for row in rows]
    for doi in sorted({d for d in dois if dois.count(d) > 1}):
        found.append(f"frame: the DOI {doi} appears twice")
    for number, row in enumerate(rows, start=1):
        if row["order"] != str(number):
            found.append(f"frame: the rows are not in order: row {number} has the order {row['order']}")
            break
    if isinstance(seed, int) and not isinstance(seed, bool):
        expected = core.ranked(seed, dois)
        for number, (doi, wanted) in enumerate(zip(dois, expected), start=1):
            if doi != wanted:
                found.append(f"frame: row {number} is {doi}, and the order that follows from the seed {seed} "
                             f"puts {wanted} there")
                break
    allowed = set(core.EXCLUSION_REASONS) | {core.NO_ISSUE, ""}
    for number, row in enumerate(rows, start=1):
        if row["excluded"] not in allowed:
            found.append(f"frame: row {number}: `{row['excluded']}` is not an exclusion reason")

    frame = listed.get("frame")
    if isinstance(frame, dict):
        excluded = {}
        for row in rows:
            if row["excluded"] and row["excluded"] != core.NO_ISSUE:
                excluded[row["excluded"]] = excluded.get(row["excluded"], 0) + 1
        without_issue = sum(1 for row in rows if row["excluded"] == core.NO_ISSUE)
        if frame.get("works") != len(rows):
            found.append(f"sample list: frame.works is {frame.get('works')} and the frame holds {len(rows)} rows")
        if frame.get("excluded") != excluded:
            found.append(f"sample list: frame.excluded is {frame.get('excluded')} and the frame holds {excluded}")
        if frame.get("without_issue") != without_issue:
            found.append(f"sample list: frame.without_issue is {frame.get('without_issue')} "
                         f"and the frame holds {without_issue}")
    return found


def draw_problems(rows, listed, complete):
    found = []
    articles = [a for a in (listed.get("articles") or []) if isinstance(a, dict)]
    quotas = listed.get("quotas") if isinstance(listed.get("quotas"), dict) else {}
    method = (listed.get("type_assignment") or {}).get("method") if isinstance(listed.get("type_assignment"), dict) else None
    by_doi = {row["doi"]: row for row in rows}
    for index, article in enumerate(articles):
        row = by_doi.get(article.get("doi"))
        if row is None:
            found.append(f"sample list: articles[{index}]: the DOI {article.get('doi')} is not in the frame")
        elif row["excluded"]:
            found.append(f"sample list: articles[{index}]: the DOI {row['doi']} is excluded in the frame "
                         f"as {row['excluded']}")
        elif method == "listing":
            if row["type"] not in quotas:
                found.append(f"sample list: articles[{index}]: {row['doi']} has the frame type "
                             f"`{row['type']}`, which is not a quota key")
            elif article.get("type") != row["type"]:
                found.append(f"sample list: articles[{index}]: {row['doi']} has the type `{article.get('type')}` "
                             f"and the frame gives `{row['type']}`")
        elif method == "none" and article.get("type") != core.ANY:
            found.append(f"sample list: articles[{index}]: under the method none the type is `any`")
        elif method == "after-reading" and article.get("status") == "read" and article.get("type") == core.UNASSIGNED:
            found.append(f"sample list: articles[{index}]: {row['doi']} was read and its type is still `unassigned`; "
                         f"write the type its first page states")
    if core.quota_problems(method, quotas) or method not in core.METHODS:
        return found
    taken = {article.get("doi") for article in articles}
    for key, quota in quotas.items():
        key_candidates = core.candidates(rows, key)
        last = max((i for i, row in enumerate(key_candidates) if row["doi"] in taken), default=-1)
        for row in key_candidates[:last + 1]:
            if row["doi"] not in taken:
                found.append(f"sample list: the candidate {row['doi']} of {key} was passed over: "
                             f"the articles of a quota key are its first candidates in frame order")
        if complete and (quota == "all" or (isinstance(quota, int) and not isinstance(quota, bool))):
            mine = [a for a in articles if a.get("doi") in {row["doi"] for row in key_candidates}]
            if not core.draw_ended(quota, mine, key_candidates):
                read = sum(1 for a in mine if a.get("status") == "read")
                found.append(f"not complete: the draw of {key} has not ended: {read} read, quota {quota}, "
                             f"and a candidate is not yet an article")
    return found


# ---------------------------------------------------------------- the whole check

def load(root, venue_id):
    """(paths, sample list). Raises Unusable when there is nothing to check."""
    paths = core.paths(root, venue_id)
    if not paths.sample_list.is_file():
        raise core.Unusable(f"the venue {venue_id} has no sample list")
    listed = core.load_yaml(paths.sample_list)
    if not isinstance(listed, dict):
        raise core.Unusable("the sample list is not a YAML mapping")
    return paths, listed


def readings_problems(root, paths, listed):
    """Problems of the files of the readings directory: unknown files, and every reading."""
    found = []
    first, second, unknown = readings_of.reading_files(paths, listed)
    for path in unknown:
        if path.name.endswith(".yaml"):
            found.append(f"readings: {path.name} belongs to no article of the sample list")
        else:
            found.append(f"readings: {path.name} is neither the frame nor a reading; "
                         f"the readings directory holds nothing else, and no full text")
    by_key = {core.key_of(a["doi"]): a for a in listed.get("articles") or []
              if isinstance(a, dict) and isinstance(a.get("doi"), str)}
    for files in (first, second):
        for key, path in files.items():
            article = by_key[key]
            if article.get("status") != "read":
                found.append(f"readings: {path.name} is a reading of {article['doi']}, "
                             f"whose status is {article.get('status')}")
            try:
                reading = core.load_yaml(path)
            except core.Unusable as reason:
                found.append(f"readings: {reason}")
                continue
            found += schema_problems(root, "ursatz-reading.schema.json", reading, path.name)
            found += readings_of.reading_problems(reading, path.name, article["doi"], listed.get("scheme"))
            found += local_path_problems(reading, path.name)
    return found


def first_readings(paths, listed):
    """{doi: first reading} of the articles that were read."""
    return render_of.load_readings(paths, listed)[0]


def input_problems(root, venue_id):
    """(problems of everything but the document, paths, sample list, frame rows or None)."""
    paths, listed = load(root, venue_id)
    default = core.load_yaml(Path(root) / "schema" / "ursatz-scheme.yaml")
    found = schema_problems(root, "ursatz.schema.json", listed, "sample list")
    rows = None
    try:
        found += sample_list_problems(listed, paths, venue_id)
        found += local_path_problems(listed, "sample list")
        found += scheme_problems(listed.get("scheme"), default)
        if paths.frame.is_file():
            try:
                rows = core.read_frame(paths.frame)
            except core.Unusable as reason:
                found.append(f"frame: {reason}")
            if rows is not None:
                found += frame_problems(rows, listed)
                found += draw_problems(rows, listed, complete=False)
        else:
            found.append("frame: frame.tsv is missing from the readings directory")
        found += readings_problems(root, paths, listed)
        found += patterns_of.pattern_problems(listed)
    except (TypeError, AttributeError, KeyError, ValueError):
        # a value of the wrong shape (a list where a string belongs) is already in the schema problems above;
        # it must end as a problem line, never as a traceback
        rows = None
        found.append("sample list: a value has the wrong shape, so the remaining checks did not run; "
                     "fix the problems above first")
    return found, paths, listed, rows


def completeness_problems(paths, listed, rows):
    """Whatever keeps an Ursatz from being complete."""
    found = []
    if rows is not None:
        found += [line for line in draw_problems(rows, listed, complete=True) if line.startswith("not complete:")]
    for article in listed.get("articles") or []:
        if isinstance(article, dict) and article.get("status") == "pending":
            found.append(f"not complete: {article.get('doi')} has the status pending")
    if isinstance(listed.get("scheme"), dict) and listed["scheme"].get("status") != "fixed":
        found.append("not complete: the scheme has the status provisional")
    if not paths.document.is_file():
        found.append(f"not complete: the document {paths.document.name} does not exist")
    if rows is not None:
        _first, second, _unknown = readings_of.reading_files(paths, listed)
        for dois in render_of.required_second(listed, rows).values():
            for doi in dois:
                if core.key_of(doi) not in second:
                    found.append(f"not complete: the second reading of {doi} is missing "
                                 f"({core.key_of(doi)}.second.yaml)")
    return found


def problems(root, venue_id, complete=False):
    """Every problem of the Ursatz of a venue, one line each. Raises core.Unusable for exit status 2."""
    found, paths, listed, rows = input_problems(root, venue_id)
    if paths.document.is_file():
        try:
            text = paths.document.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as error:
            text = None
            found.append(f"document: cannot be read: {type(error).__name__}")
        if text is not None:
            rendered = evaluated = None
            if not found and rows is not None:
                first, second = render_of.load_readings(paths, listed)
                rendered = render_of.render_block(listed, rows, first, second)
                evaluated = patterns_of.evaluate_all(listed, first)
            else:
                # say so: silence here would read as "the document is fine"
                found.append("document: the generated block and the pattern citations were not checked, "
                             "because the problems above come first")
            found += render_of.document_problems(text, rendered, evaluated)
    if complete:
        found += completeness_problems(paths, listed, rows)
    return found


def main(argv):
    parser = argparse.ArgumentParser(prog="ursatz_check.py", description=__doc__.split("\n\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)
    check = commands.add_parser("check")
    check.add_argument("venue_id")
    check.add_argument("--complete", action="store_true")
    for sub in (check, commands.add_parser("render"), commands.add_parser("tabulate")):
        if sub is not check:
            sub.add_argument("venue_id")
        sub.add_argument("--root", type=Path, default=DEFAULT_ROOT)
    try:
        args = parser.parse_args(argv[1:])
    except SystemExit as stop:
        return 2 if stop.code else 0
    try:
        if args.command == "check":
            found = problems(args.root, args.venue_id, complete=args.complete)
        else:
            found, paths, listed, rows = input_problems(args.root, args.venue_id)
            if not found:
                first, second = render_of.load_readings(paths, listed)
                text = (render_of.render_block(listed, rows, first, second) if args.command == "render"
                        else patterns_of.tabulate(listed, first))
                sys.stdout.write(text)
                return 0
    except core.Unusable as reason:
        print(f"ursatz_check: {reason}", file=sys.stderr)
        return 2
    for line in found:
        print(line)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
