"""Tests for the sampling script (capability venue-flow): frame, draw, match.

Each test carries a `spec-example:` marker naming the Example it checks.
No test opens a network connection: the frame builder is given a function that answers from
stored, invented Crossref rows.
"""
import contextlib
import hashlib
import io
import socket
import tempfile
import unittest
from pathlib import Path

import yaml

from ursatz_support import (TEST_TYPES, VENUE_ID, build_complete_venue, load_script, make_root, paged_fetch,
                            stored_items)

core = load_script("ursatz_core")
sample = load_script("ursatz_sample")
check = load_script("ursatz_check")


def run(function, *args, **kwargs):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        status = function(*args, **kwargs)
    return status, out.getvalue()


def frame_args(**over):
    args = dict(sampled_at="2026-12-15", seed=7, method="listing", type_source="issue listing of the test venue",
                quotas={"regular": 5, "short": "all"}, months=36, threshold=0.8, today="2026-12-15")
    args.update(over)
    return args


def build_frame(root, **over):
    fetch = over.pop("fetch", None) or paged_fetch(stored_items())
    return run(sample.cmd_frame, Path(root), VENUE_ID, fetch=fetch, **frame_args(**over))


def write_types(root, types=TEST_TYPES):
    paths = core.paths(Path(root), VENUE_ID)
    rows = core.read_frame(paths.frame)
    for row in rows:
        if not row["excluded"]:
            row["type"] = types[row["doi"]]
    core.write_frame(paths.frame, rows)


def one_key_venue(root, quota, before=(), method="listing"):
    """A venue whose frame has seven candidates c1..c7 of one key, and the given articles before the draw."""
    make_root(root)
    paths = core.paths(Path(root), VENUE_ID)
    key = "regular" if method == "listing" else "any"
    dois = [f"10.1234/example.2025.{n:03d}" for n in range(1, 8)]
    ordered = core.ranked(7, dois)
    rows = [{"order": str(i + 1), "doi": doi, "published": "2025-03-14", "volume": "12", "issue": "1",
             "title": f"A test for examples {doi[-3:]}", "type": "regular" if method == "listing" else "",
             "excluded": ""} for i, doi in enumerate(ordered)]
    paths.readings.mkdir(parents=True)
    core.write_frame(paths.frame, rows)
    scheme = yaml.safe_load((Path(root) / "schema" / "ursatz-scheme.yaml").read_text(encoding="utf-8"))
    article_type = {"listing": "regular", "after-reading": "unassigned", "none": "any"}[method]
    listed = {
        "schema_version": 1, "venue": VENUE_ID, "sampled_at": "2026-12-15",
        "window": {"from": "2023-12-15", "until": "2026-12-15"}, "seed": 7,
        "frame": {"source": "crossref", "issn": "1234-5678", "retrieved_at": "2026-12-15", "works": 7,
                  "excluded": {}, "without_issue": 0},
        "type_assignment": {"method": method, "source": "issue listing of the test venue"},
        "quotas": {key: quota}, "threshold": 0.8, "scheme": scheme,
        "articles": [{"doi": ordered[i], "type": article_type, "status": status} for i, status in before],
        "patterns": [],
    }
    core.write_yaml(paths.sample_list, listed)
    return paths, ordered


_REAL_CONNECT = socket.socket.connect


def _refuse_connection(*_args, **_kwargs):
    raise AssertionError("a test tried to open a network connection")


def setUpModule():
    # for every test of this module, not for one of them: a test that forgot to pass a stored fetch fails here
    socket.socket.connect = _refuse_connection


def tearDownModule():
    socket.socket.connect = _REAL_CONNECT


class NoNetwork(unittest.TestCase):
    def test_the_guard_is_on_for_the_whole_module(self):
        self.assertIs(socket.socket.connect, _refuse_connection)

    def test_the_default_fetch_would_be_refused(self):
        with self.assertRaises((AssertionError, OSError)):
            sample.default_fetch("https://api.crossref.org/journals/1234-5678/works?rows=1")

    def test_a_frame_from_stored_rows_opens_no_connection(self):
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            status, _ = build_frame(tmp)
            self.assertEqual(status, 0)


class Frame(unittest.TestCase):
    """Requirement: The frame lists every article of the window in a seeded order."""

    def test_rows_that_are_excluded(self):
        # spec-example: venue-flow / rows that are excluded
        rows = [
            ("A test for examples", "2", ""),
            ("Correction to: 'A test for examples'", "2", "correction"),
            ('"Erratum: A test for examples"', "3", "correction"),
            ("corrigendum", "3", "correction"),
            ("Correction", "3", "correction"),
            ("Retraction: A test for examples", "1", "retraction"),
            ("Editorial", "1", "editorial"),
            ("Discussion of 'A test for examples'", "4", "discussion"),
            ("Rejoinder", "4", "discussion"),
            ("Corrections for multiplicity in examples", "4", ""),
            ("Editorial boards and their examples", "4", ""),
            ("Retraction of 'A test for examples'", "4", "retraction"),
            ("A test for examples", None, "no-issue"),
            ("Correction tools for multiple testing", "1", ""),
            ("Discussion offers a new view", "1", ""),
            ("Retraction offsets in examples", "1", ""),
            ("Erratum-free coding", "1", ""),
            ("Rejoindering", "1", ""),
            ("Rejoinder to the discussion", "1", "discussion"),
            ("Erratum to: A test for examples", "1", "correction"),
            ('"Editorial"', "1", "editorial"),
            ("Correction.", "1", "correction"),
            ("On discussion papers", "1", ""),
        ]
        for title, issue, expected in rows:
            with self.subTest(title=title, issue=issue):
                self.assertEqual(sample.exclusion(title, issue), expected)

    def test_the_window(self):
        # spec-example: venue-flow / the window
        rows = [
            ("2026-12-15", 36, ("2023-12-15", "2026-12-15")),
            ("2026-12-31", 1, ("2026-11-30", "2026-12-31")),
            ("2027-03-31", 1, ("2027-02-28", "2027-03-31")),
            ("2028-03-31", 1, ("2028-02-29", "2028-03-31")),
        ]
        for sampled_at, months, expected in rows:
            with self.subTest(sampled_at=sampled_at, months=months):
                self.assertEqual(sample.window(sampled_at, months), expected)

    def test_frame_and_initial_sample_list(self):
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            fetch = paged_fetch(stored_items())
            status, text = build_frame(tmp, fetch=fetch)
            self.assertEqual(status, 0, text)
            paths = core.paths(Path(tmp), VENUE_ID)
            rows = core.read_frame(paths.frame)
            self.assertEqual(len(rows), 12)
            self.assertEqual([r["order"] for r in rows], [str(i) for i in range(1, 13)])
            digests = [hashlib.sha256(f"7:{r['doi']}".encode()).hexdigest() for r in rows]
            self.assertEqual(digests, sorted(digests))
            self.assertTrue(all(r["doi"] == r["doi"].lower() and r["type"] == "" for r in rows))
            excluded = {r["doi"]: r["excluded"] for r in rows if r["excluded"]}
            self.assertEqual(excluded, {"10.1234/example.2025.011": "correction",
                                        "10.1234/example.2025.012": "no-issue"})
            # the cursor was followed until a page came back empty: 5 + 5 + 2 rows, then none
            self.assertEqual(len(fetch.calls), 4)
            self.assertIn("1234-5678", fetch.calls[0])
            self.assertIn("from-pub-date%3A2023-12-15", fetch.calls[0].replace(":", "%3A"))
            listed = core.load_yaml(paths.sample_list)
            self.assertEqual(listed["frame"], {"source": "crossref", "issn": "1234-5678",
                                               "retrieved_at": "2026-12-15", "works": 12,
                                               "excluded": {"correction": 1}, "without_issue": 1})
            self.assertEqual(listed["window"], {"from": "2023-12-15", "until": "2026-12-15"})
            self.assertEqual(listed["scheme"]["status"], "provisional")
            self.assertEqual((listed["articles"], listed["patterns"]), ([], []))
            self.assertIn("12", text)
            # the initial sample list passes the checker
            self.assertEqual(check.problems(Path(tmp), VENUE_ID), [])

    def test_the_same_seed_gives_the_same_order(self):
        with tempfile.TemporaryDirectory() as one, tempfile.TemporaryDirectory() as two:
            for tmp in (one, two):
                make_root(tmp)
                build_frame(tmp)
            a, b = (core.paths(Path(t), VENUE_ID) for t in (one, two))
            self.assertEqual(a.frame.read_bytes(), b.frame.read_bytes())
            self.assertEqual(a.sample_list.read_bytes(), b.sample_list.read_bytes())
        with tempfile.TemporaryDirectory() as three:
            make_root(three)
            build_frame(three, seed=8)
            self.assertNotEqual(core.paths(Path(three), VENUE_ID).frame.read_bytes(), b"")

    def test_a_title_with_a_tab_or_a_line_break(self):
        items = stored_items()
        items[0]["title"] = ["A test\tfor\nexamples   of      spacing"]
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            build_frame(tmp, fetch=paged_fetch(items))
            rows = core.read_frame(core.paths(Path(tmp), VENUE_ID).frame)
            self.assertIn("A test for examples of spacing", [r["title"] for r in rows])

    def test_a_title_with_control_characters(self):
        items = stored_items()
        items[0]["title"] = ["A \x1b[31mred\x1b[0m test\u200b for examples"]
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            build_frame(tmp, fetch=paged_fetch(items))
            paths = core.paths(Path(tmp), VENUE_ID)
            self.assertIn("A [31mred[0m test for examples", [r["title"] for r in core.read_frame(paths.frame)])
            self.assertNotIn("\x1b", paths.frame.read_text(encoding="utf-8"))

    def test_a_quota_key_given_twice_is_refused(self):
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            fetch = paged_fetch(stored_items())
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                status, _text = run(sample.main, ["ursatz_sample.py", "frame", VENUE_ID, "--sampled-at", "2026-12-15",
                                                  "--seed", "7", "--method", "listing", "--type-source", "listing",
                                                  "--quota", "regular=5", "--quota", "regular=10", "--root", tmp],
                                    fetch=fetch)
            self.assertEqual(status, 2)
            self.assertEqual(fetch.calls, [])
            self.assertFalse(core.paths(Path(tmp), VENUE_ID).frame.exists())

    def test_an_existing_frame_or_sample_list_is_not_overwritten(self):
        for existing in ("frame", "sample_list"):
            with self.subTest(existing=existing), tempfile.TemporaryDirectory() as tmp:
                make_root(tmp)
                paths = core.paths(Path(tmp), VENUE_ID)
                target = getattr(paths, existing)
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text("kept\n", encoding="utf-8")
                fetch = paged_fetch(stored_items())
                status, _ = build_frame(tmp, fetch=fetch)
                self.assertEqual(status, 2)
                self.assertEqual(target.read_text(encoding="utf-8"), "kept\n")
                other = paths.sample_list if existing == "frame" else paths.frame
                self.assertFalse(other.exists())
                self.assertEqual(fetch.calls, [])

    def test_unusable_input(self):
        def with_doi(doi):
            items = stored_items()
            items[0]["DOI"] = doi
            return paged_fetch(items)

        cases = {
            "no venue record": dict(record=None),
            "no ISSN string": dict(record="issn"),
            "an ISSN that is not an ISSN": dict(record="bad-issn"),
            "method and quota keys do not go together": dict(over={"method": "none"}),
            "Crossref cannot be read": dict(fetch="broken"),
            "a DOI with a tab": dict(fetch=with_doi("10.1234/evil\tx")),
            "a DOI with a line break and a forged row": dict(fetch=with_doi("10.1234/evil\n99\t10.1234/forged")),
            "a DOI that is not a DOI": dict(fetch=with_doi("not-a-doi")),
            "a window of no months": dict(over={"months": 0}),
            "a window of negative months": dict(over={"months": -3}),
            "no article that could be sampled": dict(fetch=paged_fetch([stored_items()[10], stored_items()[11]])),
            "no article at all": dict(fetch=paged_fetch([])),
        }
        for name, case in cases.items():
            with self.subTest(case=name), tempfile.TemporaryDirectory() as tmp:
                venue_dir = make_root(tmp)
                record = venue_dir / "journal-of-examples.yaml"
                if case.get("record") is None and "record" in case:
                    record.unlink()
                elif case.get("record") == "issn":
                    record.write_text(record.read_text(encoding="utf-8").replace(
                        'issn: {electronic: "1234-5678"}', "issn: {electronic: {status: not_found}}"),
                        encoding="utf-8")
                elif case.get("record") == "bad-issn":
                    record.write_text(record.read_text(encoding="utf-8").replace(
                        'issn: {electronic: "1234-5678"}', 'issn: {electronic: "1234-5678/../../members"}'),
                        encoding="utf-8")
                fetch = case.get("fetch") if callable(case.get("fetch")) else None
                if case.get("fetch") == "broken":
                    def fetch(_url):
                        raise OSError("unreachable")
                status, _ = build_frame(tmp, fetch=fetch, **case.get("over", {}))
                self.assertEqual(status, 2)
                paths = core.paths(Path(tmp), VENUE_ID)
                self.assertFalse(paths.frame.exists())
                self.assertFalse(paths.sample_list.exists())

    def test_the_checker_reports_a_frame_with_a_wrong_order(self):
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            build_frame(tmp)
            paths = core.paths(Path(tmp), VENUE_ID)
            rows = core.read_frame(paths.frame)
            rows[0], rows[1] = rows[1], rows[0]
            core.write_frame(paths.frame, rows)
            found = check.problems(Path(tmp), VENUE_ID)
            self.assertTrue(any("order" in line for line in found), found)
            # renumbering the swapped rows hides the swap from the row order but not from the seed
            for i, row in enumerate(rows):
                row["order"] = str(i + 1)
            core.write_frame(paths.frame, rows)
            found = check.problems(Path(tmp), VENUE_ID)
            self.assertTrue(any("seed" in line for line in found), found)

    def test_the_checker_reports_frame_counts_that_differ(self):
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            build_frame(tmp)
            paths = core.paths(Path(tmp), VENUE_ID)
            listed = core.load_yaml(paths.sample_list)
            listed["frame"]["works"] = 11
            core.write_yaml(paths.sample_list, listed)
            found = check.problems(Path(tmp), VENUE_ID)
            self.assertTrue(any("frame.works" in line for line in found), found)


class Draw(unittest.TestCase):
    """Requirement: The draw fills each quota in frame order."""

    def test_draws_for_one_quota_key(self):
        # spec-example: venue-flow / draws for one quota key
        rows = [
            (3, [], ["pending"] * 3, ["c4"], None),
            (3, [(0, "read"), (1, "not-obtained"), (2, "pending")],
             ["read", "not-obtained", "pending", "pending"], ["c5"], None),
            (3, [(0, "read"), (1, "read"), (2, "read")], ["read"] * 3, ["c4"], None),
            (5, [], ["pending"] * 5, ["c6"], None),
            (10, [], ["pending"] * 7, [], ("regular", "10", "7")),
            ("all", [], ["pending"] * 7, [], None),
            (3, [(0, "read"), (1, "ineligible"), (2, "ineligible"), (3, "pending")],
             ["read", "ineligible", "ineligible", "pending", "pending"], ["c6"], None),
        ]
        for quota, before, after, reserve, shortfall in rows:
            with self.subTest(quota=quota, before=before), tempfile.TemporaryDirectory() as tmp:
                paths, ordered = one_key_venue(tmp, quota, before)
                status, text = run(sample.cmd_draw, Path(tmp), VENUE_ID)
                self.assertEqual(status, 0, text)
                articles = core.load_yaml(paths.sample_list)["articles"]
                self.assertEqual([a["doi"] for a in articles], ordered[:len(after)])
                self.assertEqual([a["status"] for a in articles], after)
                lines = [line.split("\t") for line in text.splitlines()]
                names = {doi: f"c{i + 1}" for i, doi in enumerate(ordered)}
                self.assertEqual([names[l[1]] for l in lines if l[0] == "reserve"], reserve)
                self.assertEqual([names[l[1]] for l in lines if l[0] == "pending"],
                                 [f"c{i + 1}" for i, s in enumerate(after) if s == "pending"])
                self.assertEqual([tuple(l[1:4]) for l in lines if l[0] == "shortfall"],
                                 [shortfall] if shortfall else [])
                about_the_draw = [p for p in check.problems(Path(tmp), VENUE_ID)
                                  if "passed over" in p or "quota" in p or "frame" in p]
                self.assertEqual(about_the_draw, [])

    def test_a_download_line_names_the_article_and_the_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            _paths, ordered = one_key_venue(tmp, 1)
            _status, text = run(sample.cmd_draw, Path(tmp), VENUE_ID)
            first = text.splitlines()[0].split("\t")
            self.assertEqual(first[:2], ["pending", ordered[0]])
            self.assertIn(ordered[0].rsplit("/", 1)[1] + ".pdf", first)
            self.assertIn(f"A test for examples {ordered[0][-3:]}", first)

    def test_a_draw_never_changes_an_existing_entry(self):
        with tempfile.TemporaryDirectory() as tmp:
            paths, _ordered = one_key_venue(tmp, 3, [(0, "read"), (1, "not-obtained")])
            listed = core.load_yaml(paths.sample_list)
            listed["articles"][0].update({"read_at": "2026-12-16", "file_sha256": "a" * 64, "note": "kept"})
            core.write_yaml(paths.sample_list, listed)
            before = core.load_yaml(paths.sample_list)["articles"]
            run(sample.cmd_draw, Path(tmp), VENUE_ID)
            run(sample.cmd_draw, Path(tmp), VENUE_ID)
            after = core.load_yaml(paths.sample_list)["articles"]
            self.assertEqual(after[:2], before)
            self.assertEqual([a["status"] for a in after], ["read", "not-obtained", "pending", "pending"])

    def test_quota_keys_by_method(self):
        # spec-example: venue-flow / quota keys by method
        rows = [
            ("listing", {"regular": 20, "miscellanea": 10, "synthesis": "all"}, None),
            ("listing", {"regular": 20, "unassigned": 5}, "unassigned"),
            ("after-reading", {"any": 30}, None),
            ("after-reading", {"regular": 20}, "any"),
            ("after-reading", {"any": "all"}, "integer"),
            ("none", {"any": 30}, None),
        ]
        for method, quotas, expected in rows:
            with self.subTest(method=method, quotas=quotas):
                found = core.quota_problems(method, quotas)
                if expected is None:
                    self.assertEqual(found, [])
                else:
                    self.assertTrue(found and expected in found[0], found)

    def test_a_read_article_left_unassigned_under_after_reading(self):
        with tempfile.TemporaryDirectory() as tmp:
            paths, ordered = one_key_venue(tmp, 2, [(0, "read"), (1, "pending")], method="after-reading")
            found = check.problems(Path(tmp), VENUE_ID)
            self.assertTrue(any(ordered[0] in line and "still `unassigned`" in line for line in found), found)
            self.assertFalse(any(ordered[1] in line and "unassigned" in line for line in found), found)

    def test_the_types_of_articles_by_method(self):
        for method, expected in (("after-reading", "unassigned"), ("none", "any")):
            with self.subTest(method=method), tempfile.TemporaryDirectory() as tmp:
                paths, _ordered = one_key_venue(tmp, 2, method=method)
                status, _text = run(sample.cmd_draw, Path(tmp), VENUE_ID)
                self.assertEqual(status, 0)
                articles = core.load_yaml(paths.sample_list)["articles"]
                self.assertEqual([a["type"] for a in articles], [expected, expected])

    def test_listing_with_an_untyped_row_adds_nothing(self):
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            build_frame(tmp)
            types = dict(TEST_TYPES)
            types["10.1234/example.2025.004"] = ""
            write_types(tmp, types)
            status, text = run(sample.cmd_draw, Path(tmp), VENUE_ID)
            self.assertEqual(status, 1)
            self.assertIn("10.1234/example.2025.004", text)
            self.assertEqual(core.load_yaml(core.paths(Path(tmp), VENUE_ID).sample_list)["articles"], [])

    def test_unassigned_rows_are_not_candidates(self):
        with tempfile.TemporaryDirectory() as tmp:
            make_root(tmp)
            build_frame(tmp)
            types = dict(TEST_TYPES)
            types["10.1234/example.2025.004"] = "unassigned"
            write_types(tmp, types)
            status, _text = run(sample.cmd_draw, Path(tmp), VENUE_ID)
            self.assertEqual(status, 0)
            articles = core.load_yaml(core.paths(Path(tmp), VENUE_ID).sample_list)["articles"]
            self.assertNotIn("10.1234/example.2025.004", [a["doi"] for a in articles])

    def test_the_checker_reports_an_article_that_was_passed_over(self):
        with tempfile.TemporaryDirectory() as tmp:
            paths, ordered = one_key_venue(tmp, 3, [(0, "read"), (1, "read"), (3, "read")])
            found = check.problems(Path(tmp), VENUE_ID)
            self.assertTrue(any(ordered[2] in line and "passed over" in line for line in found), found)

    def test_the_complete_check_reports_a_draw_that_stopped_before_its_quota(self):
        with tempfile.TemporaryDirectory() as tmp:
            one_key_venue(tmp, 5, [(0, "read"), (1, "read"), (2, "read")])
            plain = check.problems(Path(tmp), VENUE_ID)
            self.assertFalse(any("draw" in line for line in plain), plain)
            complete = check.problems(Path(tmp), VENUE_ID, complete=True)
            self.assertTrue(any("draw of regular has not ended" in line for line in complete), complete)
        with tempfile.TemporaryDirectory() as tmp:
            # no candidate left: three read, four not obtained
            one_key_venue(tmp, 5, [(0, "read"), (1, "read"), (2, "read"), (3, "not-obtained"),
                                   (4, "not-obtained"), (5, "ineligible"), (6, "not-obtained")])
            complete = check.problems(Path(tmp), VENUE_ID, complete=True)
            self.assertFalse(any("draw" in line for line in complete), complete)


class Match(unittest.TestCase):
    """Requirement: Downloaded files are matched by name."""

    def _venue(self, tmp):
        make_root(tmp)
        paths = core.paths(Path(tmp), VENUE_ID)
        paths.readings.mkdir(parents=True)
        dois = ["10.1234/example.2025.001", "10.1234/other.2025.001"]
        rows = [{"order": str(i + 1), "doi": doi, "published": "2025-03-14", "volume": "12", "issue": "1",
                 "title": "A test for examples", "type": "regular", "excluded": ""}
                for i, doi in enumerate(core.ranked(7, dois))]
        core.write_frame(paths.frame, rows)
        scheme = yaml.safe_load((Path(tmp) / "schema" / "ursatz-scheme.yaml").read_text(encoding="utf-8"))
        core.write_yaml(paths.sample_list, {
            "schema_version": 1, "venue": VENUE_ID, "sampled_at": "2026-12-15",
            "window": {"from": "2023-12-15", "until": "2026-12-15"}, "seed": 7,
            "frame": {"source": "crossref", "issn": "1234-5678", "retrieved_at": "2026-12-15", "works": 2,
                      "excluded": {}, "without_issue": 0},
            "type_assignment": {"method": "listing", "source": "issue listing of the test venue"},
            "quotas": {"regular": 2}, "threshold": 0.8, "scheme": scheme,
            "articles": [{"doi": row["doi"], "type": "regular", "status": "pending"} for row in rows],
            "patterns": []})

    def test_matching_of_files(self):
        # spec-example: venue-flow / matching of files
        rows = [
            ("example.2025.001.pdf", ("matched", "10.1234/example.2025.001")),
            ("10.1234_example.2025.001.pdf", ("matched", "10.1234/example.2025.001")),
            ("EXAMPLE.2025.001.PDF", ("matched", "10.1234/example.2025.001")),
            ("example.2025.001 (1).pdf", ("unmatched",)),
            ("notes.txt", None),
        ]
        for name, expected in rows:
            with self.subTest(file=name), tempfile.TemporaryDirectory() as tmp, \
                    tempfile.TemporaryDirectory() as texts:
                self._venue(tmp)
                (Path(texts) / name).write_bytes(b"%PDF-1.4 invented\n")
                status, text = run(sample.cmd_match, Path(tmp), VENUE_ID, Path(texts))
                self.assertEqual(status, 0)
                lines = [line.split("\t") for line in text.splitlines()]
                about_file = [l for l in lines if name in l]
                if expected is None:
                    self.assertEqual(about_file, [])
                elif expected[0] == "matched":
                    digest = hashlib.sha256(b"%PDF-1.4 invented\n").hexdigest()
                    self.assertEqual(about_file, [["matched", expected[1], name, digest]])
                else:
                    self.assertEqual(about_file, [["unmatched", name]])
                # the pending article no file matches is reported as missing
                self.assertIn(["missing", "10.1234/other.2025.001"], lines)
                self.assertNotIn(texts, text)
                self.assertEqual(sorted(p.name for p in Path(texts).iterdir()), [name])

    def test_two_files_for_one_article_are_ambiguous(self):
        # spec-example: venue-flow / matching of files
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as texts:
            self._venue(tmp)
            (Path(texts) / "example.2025.001.pdf").write_bytes(b"one")
            (Path(texts) / "10.1234_example.2025.001.pdf").write_bytes(b"another")
            status, text = run(sample.cmd_match, Path(tmp), VENUE_ID, Path(texts))
            self.assertEqual(status, 0)
            lines = text.splitlines()
            self.assertIn("ambiguous\texample.2025.001.pdf", lines)
            self.assertIn("ambiguous\t10.1234_example.2025.001.pdf", lines)
            self.assertIn("missing\t10.1234/example.2025.001", lines)
            self.assertFalse([l for l in lines if l.startswith("matched")])

    def test_a_file_that_matches_two_rows_is_ambiguous(self):
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as texts:
            self._venue(tmp)
            paths = core.paths(Path(tmp), VENUE_ID)
            rows = core.read_frame(paths.frame)
            rows.append(dict(rows[0], doi="10.5678/example.2025.001", order="3"))
            core.write_frame(paths.frame, rows)
            (Path(texts) / "example.2025.001.pdf").write_bytes(b"x")
            _status, text = run(sample.cmd_match, Path(tmp), VENUE_ID, Path(texts))
            self.assertIn("ambiguous\texample.2025.001.pdf", text.splitlines())

    def test_a_full_text_directory_inside_the_root_is_refused(self):
        with tempfile.TemporaryDirectory() as tmp:
            self._venue(tmp)
            inside = Path(tmp) / "venues" / "fulltexts"
            inside.mkdir()
            (inside / "example.2025.001.pdf").write_bytes(b"x")
            status, text = run(sample.cmd_match, Path(tmp), VENUE_ID, inside)
            self.assertEqual((status, text), (2, ""))
            status, text = run(sample.cmd_match, Path(tmp), VENUE_ID, Path(tmp) / "absent")
            self.assertEqual((status, text), (2, ""))

    def test_a_full_text_directory_elsewhere_in_the_repository_is_refused(self):
        with tempfile.TemporaryDirectory() as repository:
            (Path(repository) / ".git").mkdir()
            root = Path(repository) / "plugins" / "research-submission"
            root.mkdir(parents=True)
            self._venue(root)
            elsewhere = Path(repository) / "downloads"
            elsewhere.mkdir()
            (elsewhere / "example.2025.001.pdf").write_bytes(b"x")
            status, text = run(sample.cmd_match, root, VENUE_ID, elsewhere)
            self.assertEqual((status, text), (2, ""))

    def test_match_through_the_command_line(self):
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as texts:
            self._venue(tmp)
            (Path(texts) / "example.2025.001.pdf").write_bytes(b"%PDF-1.4 invented\n")
            status, text = run(sample.main, ["ursatz_sample.py", "match", VENUE_ID, "--fulltext-dir", texts,
                                             "--root", tmp])
            self.assertEqual(status, 0)
            lines = [line.split("\t") for line in text.splitlines()]
            self.assertEqual([l[:3] for l in lines if l[0] == "matched"],
                             [["matched", "10.1234/example.2025.001", "example.2025.001.pdf"]])
            self.assertIn(["missing", "10.1234/other.2025.001"], lines)
            status, text = run(sample.main, ["ursatz_sample.py", "draw", VENUE_ID, "--root", tmp])
            self.assertEqual(status, 0)
            self.assertTrue(all(line.split("\t")[0] == "pending" for line in text.splitlines()))



class TestVenueRun(unittest.TestCase):
    """Requirement: A run on the test venue ends in a complete Ursatz."""

    def test_the_test_venue(self):
        # spec-example: venue-flow / the test venue
        # build_complete_venue runs frame, draw and match, puts the invented readings in place and
        # places the output of render in the document: the order the skill gives. Then the complete check.
        render = load_script("ursatz_render")
        with tempfile.TemporaryDirectory() as one, tempfile.TemporaryDirectory() as two:
            built = [build_complete_venue(tmp) for tmp in (one, two)]
            for tmp in (one, two):
                status, text = run(check.main, ["ursatz_check.py", "check", "--complete", VENUE_ID, "--root", tmp])
                self.assertEqual((status, text), (0, ""))
            (a, names), (b, _names) = built
            self.assertEqual(a.frame.read_bytes(), b.frame.read_bytes())
            self.assertEqual(a.sample_list.read_bytes(), b.sample_list.read_bytes())
            self.assertEqual(render.render(Path(one), VENUE_ID), render.render(Path(two), VENUE_ID))
            self.assertEqual(a.document.read_bytes(), b.document.read_bytes())

            rows = core.read_frame(a.frame)
            listed = core.load_yaml(a.sample_list)
            self.assertEqual(len(rows), 12)
            self.assertEqual(sorted(r["excluded"] for r in rows if r["excluded"]), ["correction", "no-issue"])
            self.assertEqual(listed["type_assignment"]["method"], "listing")
            self.assertEqual(listed["quotas"], {"regular": 5, "short": "all"})
            by_type = {}
            for article in listed["articles"]:
                by_type.setdefault(article["type"], []).append(article["status"])
            self.assertEqual(by_type, {"regular": ["read"] * 5, "short": ["read", "read", "not-obtained"]})
            seconds = sorted(p.name for p in a.readings.iterdir() if p.name.endswith(".second.yaml"))
            expected = sorted(f"{core.key_of(names[n])}.second.yaml" for n in ("r4", "r5", "s1", "s2"))
            self.assertEqual(seconds, expected)
            self.assertEqual(sorted((p["type"], p["level"]) for p in listed["patterns"]),
                             [("regular", "idea"), ("regular", "role"), ("regular", "section"), ("short", "section")])

            # the record validator on the same root validates the venue record of the test venue only
            validate = load_script("validate")
            validate.ROOT = Path(one)
            status, text = run(validate.main, ["validate.py"])
            self.assertEqual(status, 0)
            self.assertIn("1 個檔案", text)
            self.assertNotIn("ursatz", text)


if __name__ == "__main__":
    unittest.main()
